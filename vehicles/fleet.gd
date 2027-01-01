extends Node3D
## Every vehicle on the map: who sits where, what happens to the wrecks, and keeping everyone's copies in step.
##
## It hangs from the arena under the same name on every machine, and the vehicles on it are numbered in the order the
## map lists them, so nothing about them has to be sent but where they are and who is in them.

const Vehicle = preload("res://vehicles/vehicle.gd")
const GunFx = preload("res://player/gun_fx.gd")
const Sound = preload("res://player/sound.gd")
const KINDS := {"mastiff": preload("res://vehicles/mastiff.gd"),"wisp": preload("res://vehicles/wisp.gd")}
const STRIDE := 18
const WRECK_TIME := 6.0
const RESPAWN := 30.0
## One left somewhere with nobody near goes back to its pad after this long.
const ABANDONED := 40.0
const BLAST := 6.0
## What one round does to a hull. People are another matter: see Player.fire_round().
const DENT := {"br": 7.0,"pistol": 9.0,"smg": 4.0,"shotgun": 6.0,"sniper": 70.0,"repeater": 9.0,"crystal": 9.0,"turret": 9.0,"plasma": 14.0,
	"rocket": 420.0,"frag_grenade": 150.0,"sticky_grenade": 260.0}

var list: Array[Vehicle] = []
var actors: Node3D
## Machines that have the vehicles and want to hear about them.
var peers := {}
var net_clock := 0.0
var beat := 0
# The newest input the host has from each driver, and how long ago it came.
var stamps := {}
# This machine's own drive, tick by tick, to compare with what the host says about the same moment.
var history := {}
var tick := 0
var debt := Vector3.ZERO
var paid := Vector3.ZERO

## `spots` holds a kind, a place on the ground and a heading for each.
func setup(spots: Array, roster: Node3D) -> void:
	actors = roster
	process_physics_priority = -20
	for spot: Array in spots:
		var vehicle: Vehicle = KINDS[spot[0]].new()
		vehicle.index = list.size()
		vehicle.name = "Vehicle%d" % list.size()
		vehicle.fleet = self
		vehicle.home = Transform3D(Basis(Vector3.UP,spot[2]),spot[1]+Vector3.UP*vehicle.RIDE)
		list.append(vehicle)
		add_child(vehicle)

func _ready() -> void:
	if multiplayer.is_server(): multiplayer.peer_disconnected.connect(func(id: int): peers.erase(id))
	else: _hello.call_deferred()

func _hello() -> void:
	if is_inside_tree() and multiplayer.has_multiplayer_peer(): _listen.rpc_id(1)

@rpc("any_peer","call_remote","reliable")
func _listen() -> void:
	if not multiplayer.is_server(): return
	var id := multiplayer.get_remote_sender_id()
	peers[id] = true
	for v in list:
		if v.fate != 0: _fate.rpc_id(id,v.index,v.fate)
		for seat in v.riders.size():
			var who := v.rider(seat)
			if who: _seat.rpc_id(id,who.peer_id,v.index,seat,Vector3.ZERO,0.0,Vector3.ZERO,who.travel_revision)

## Runs something here and on every machine that is listening.
func tell(event: Callable, arguments: Array) -> void:
	event.callv(arguments)
	for id in peers: event.rpc_id.callv([id]+arguments)

func pilot(id: int) -> Node3D:
	return actors.get_node_or_null(str(id)) if id != 0 else null

func by_id(id: int) -> Vehicle:
	var at := Vehicle.FIRST_ID-id
	return list[at] if at >= 0 and at < list.size() else null

## Whether the person at this machine is driving it.
func driving(v: Vehicle) -> bool:
	return v.riders[0] != 0 and v.riders[0] == multiplayer.get_unique_id()

# ---- Getting in and out ----------------------------------------------------------------

## What the interact key would do here: a vehicle, a seat in it (or -1 to turn it over), and the words for it.
func offer(p) -> Array:
	if p.ride: return []
	var best := 1.3
	var found: Vehicle
	var middle: Vector3 = p.global_position+Vector3.UP*.8
	for v in list:
		if v.fate != 0: continue
		var gap := v.distance_to(middle)
		if gap < best and not v.hostile(p):
			best = gap
			found = v
	if not found: return []
	if found.overturned(): return [found,-1,"TURN OVER "+found.title]
	var seat := _open_seat(found,p,func(n: int): return found.seat_pose(n).origin.distance_to(p.global_position))
	return [found,seat,found.seats[seat].verb] if seat >= 0 else []

func _open_seat(v: Vehicle, p, rank: Callable) -> int:
	var seat := -1
	var best := INF
	for n in v.seats.size():
		if v.riders[n] != 0 or (burdened(p) and not v.seats[n].free): continue
		if rank.call(n) < best:
			best = rank.call(n)
			seat = n
	return seat

## Whoever carries a flag or the skull can only ride along.
func burdened(p) -> bool:
	var objectives = get_parent().get_node_or_null("Objectives")
	return objectives != null and "holders" in objectives and p.peer_id in objectives.holders

func board(p) -> bool:
	var choice := offer(p)
	if choice.is_empty(): return false
	var v: Vehicle = choice[0]
	if choice[1] < 0:
		v.righting = 1.1
		v.wake()
		return true
	return sit(p,v,choice[1])

func sit(p, v: Vehicle, seat: int) -> bool:
	if v.fate != 0 or v.riders[seat] != 0: return false
	p.travel_revision += 1
	v.unused = 0.0
	tell(_seat,[p.peer_id,v.index,seat,Vector3.ZERO,0.0,Vector3.ZERO,p.travel_revision])
	return true

## On to the next free seat.
func shift(p) -> void:
	var v: Vehicle = p.ride
	var seat := _open_seat(v,p,func(n: int): return posmod(n-p.seat,v.seats.size()))
	if seat >= 0: sit(p,v,seat)

func leave(p) -> void:
	var v: Vehicle = p.ride
	if not v: return
	var at: Vector3 = _way_out(v,p) if p.alive else p.global_position
	if p.alive: p.travel_revision += 1
	tell(_seat,[p.peer_id,-1,-1,at,p.rotation.y,v.linear_velocity*.7,p.travel_revision])

## A clear spot beside the seat, on the side it is nearest, or failing that on top.
func _way_out(v: Vehicle, p) -> Vector3:
	var seat := v.seat_pose(p.seat)
	var local: Vector3 = v.global_transform.affine_inverse()*seat.origin
	var side := 1.0 if local.x > .05 else -1.0
	var space := get_world_3d().direct_space_state
	var shape := CapsuleShape3D.new()
	shape.radius = .36
	shape.height = 1.9
	var flat := Basis(Vector3.UP,atan2(v.global_basis.z.x,v.global_basis.z.z))
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.collision_mask = 1|4|Vehicle.LAYER
	var wide := v.hull.end.x+.55
	for way: Vector3 in [Vector3(side*wide,0,local.z),Vector3(-side*wide,0,local.z),Vector3(0,0,v.hull.end.z+.6),Vector3(0,0,v.hull.position.z-.6),
			Vector3(side*wide*1.6,0,local.z),Vector3(-side*wide*1.6,0,local.z)]:
		var over := v.global_position+flat*way
		for lift: float in [.15,.7,1.4]:
			var feet := over+Vector3.UP*(lift+v.hull.position.y)
			var ground := space.intersect_ray(PhysicsRayQueryParameters3D.create(feet+Vector3.UP*1.0,feet+Vector3.DOWN*1.5,1))
			if not ground.is_empty(): feet.y = maxf(ground.position.y+.06,feet.y-.6)
			query.transform = Transform3D(Basis.IDENTITY,feet+Vector3.UP*.97)
			if not space.intersect_shape(query,1).is_empty(): continue
			var wall := PhysicsRayQueryParameters3D.create(seat.origin+Vector3.UP*1.0,feet+Vector3.UP*1.0,1|4)
			if space.intersect_ray(wall).is_empty(): return feet
	return v.global_position+Vector3.UP*(v.hull.size.length()*.5+.2)

## Puts someone in a seat, or out of one when `number` is -1.
@rpc("authority","call_remote","reliable")
func _seat(id: int, number: int, seat: int, at: Vector3, yaw: float, speed: Vector3, revision: int) -> void:
	for v in list:
		for n in v.riders.size():
			if v.riders[n] == id: v.riders[n] = 0
	var p = pilot(id)
	if number >= 0:
		list[number].riders[seat] = id
		if p: p.get_in(list[number],seat,revision)
	elif p: p.get_out(at,yaw,speed,revision)
	_hand_over()

## Only the host and the driver run the physics. Everyone else's copy is moved by hand.
func _hand_over() -> void:
	history.clear()
	debt = Vector3.ZERO
	for v in list:
		if multiplayer.is_server(): v.wake()
		elif v.freeze == driving(v):
			v.freeze = not driving(v)
			if not v.freeze:
				v.linear_velocity = v.net_speed
				v.angular_velocity = v.net_spin

# ---- Each tick -----------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	tick += 1
	var host := multiplayer.is_server()
	for v in list:
		if host: _host_tick(v,delta)
		elif driving(v): _own_tick(v,delta)
		else: _follow(v,delta)
	for id in stamps: stamps[id].y += 1
	net_clock += delta
	if net_clock < .05: return
	net_clock = fmod(net_clock,.05)
	if host: _report()
	else:
		for v in list:
			if driving(v): _stamp.rpc_id(1,tick)

func _steer(v: Vehicle, delta: float) -> void:
	var who := v.rider(0)
	if who and v.fate == 0: v.drive(delta,true,-who.wish.y,who.wish.x,who.rotation.y,who.pitch,who.flags)
	else: v.drive(delta,false,0,0,0,0,0)

func _host_tick(v: Vehicle, delta: float) -> void:
	v.fate_time += delta
	if v.fate != 0:
		if v.fate == 1 and v.fate_time > WRECK_TIME: tell(_fate,[v.index,2])
		elif v.fate == 2 and v.fate_time > RESPAWN-WRECK_TIME: _bring_home(v)
		elif v.fate == 1 and not v.freeze: _steer(v,delta)
		return
	if v.global_position.y < -15 or not v.global_position.is_finite():
		wreck(v,v.last_attacker)
		return
	var vacant := v.empty()
	if v.freeze:
		# Parked. Anything driving close by may bump it.
		for other in list:
			if other != v and not other.freeze and other.linear_velocity.length() > 1.0 and other.global_position.distance_to(v.global_position) < 9: v.wake()
	if not v.freeze:
		_steer(v,delta)
		_right(v,delta)
		_run_over(v,delta)
		v.still = v.still+delta if vacant and v.righting <= 0 and v.linear_velocity.length() < .12 and v.angular_velocity.length() < .12 else 0.0
		if v.still > 1.0: v.freeze = true
	v.arm(delta)
	if vacant and v.global_position.distance_to(v.home.origin) > 6.0 and not _company(v,14.0):
		v.unused += delta
		if v.unused > ABANDONED: _bring_home(v)
	else: v.unused = 0.0

func _company(v: Vehicle, reach: float) -> bool:
	for p in actors.get_children():
		if p.is_in_group("arena_players") and p.alive and p.global_position.distance_to(v.global_position) < reach: return true
	return false

## Everyone falls out of a vehicle that stays on its back, and the interact key rolls it over again.
func _right(v: Vehicle, delta: float) -> void:
	v.upset = v.upset+delta if v.overturned() and v.linear_velocity.length() < 4 else 0.0
	if v.upset > 1.4 and not v.empty():
		for seat in v.riders.size():
			if v.rider(seat): leave(v.rider(seat))
	if v.righting <= 0: return
	v.righting = 0.0 if v.global_basis.y.y > .93 else v.righting-delta
	var axis := v.global_basis.y.cross(Vector3.UP)
	# Flat on its back there is no nearest way round, so it rolls sideways.
	if axis.length() < .12: axis = v.global_basis.z
	v.angular_velocity = axis.normalized()*4.2
	v.linear_velocity.y = maxf(v.linear_velocity.y,2.6 if v.righting > .55 else -1.0)

func _run_over(v: Vehicle, delta: float) -> void:
	for id in v.struck.keys():
		v.struck[id] -= delta
		if v.struck[id] <= 0: v.struck.erase(id)
	var pace := v.linear_velocity.length()
	if pace < 2.5: return
	var at_wheel := v.rider(0)
	var inverse := v.global_transform.affine_inverse()
	var reach := v.hull.grow(.34)
	for p in actors.get_children():
		if not p.is_in_group("arena_players") or not p.alive or p.ride or v.struck.has(p.peer_id): continue
		var middle: Vector3 = p.global_position+Vector3.UP*p.body_shape.position.y
		if middle.distance_to(v.global_position) > 6.0: continue
		var local: Vector3 = inverse*middle
		var closing: Vector3 = v.speed_at(middle)-p.velocity
		# Where they will be next tick, so that nobody is skipped over at full speed.
		var ahead: Vector3 = local-inverse.basis*closing*delta
		if not reach.has_point(local) and not reach.has_point(ahead): continue
		var toward := middle-v.global_position
		if closing.dot(toward.normalized()) < 2.0 or local.y > v.hull.end.y+.75: continue
		v.struck[p.peer_id] = .6
		var friendly: bool = at_wheel != null and at_wheel != p and not at_wheel.enemy(p)
		var away := (closing.normalized()+Vector3(toward.x,0,toward.z).normalized()*.6).normalized()
		p.apply_impulse(away*minf(closing.length()*.75,12.0)+Vector3.UP*minf(closing.length()*.28,4.5))
		tell(_thump,[middle])
		var speed := closing.length()
		if speed <= Vehicle.SAFE_SPEED or friendly: continue
		var culprit: int = at_wheel.peer_id if at_wheel else (v.last_attacker if v.last_attacker != 0 else p.peer_id)
		p.hurt((speed-Vehicle.SAFE_SPEED)*24.0,culprit,"splatter",v.global_position)
		if at_wheel: at_wheel.feedback(not p.alive)

@rpc("authority","call_remote","unreliable")
func _thump(at: Vector3) -> void:
	Sound.play(self,at,"smack")

# ---- Damage, wrecks and coming back --------------------------------------------------------

## A blast of any kind. Returns whether it hurt something with an enemy in it.
func blast(point: Vector3, attacker: int, cause: String, host: Node3D = null) -> bool:
	var told := false
	for v in list:
		if v.fate == 2: continue
		var gap := v.distance_to(point) if v != host else 0.0
		if gap > BLAST: continue
		var force := 1.0-gap/BLAST
		force *= force
		var push := (v.global_position-point).normalized()+Vector3.UP*.6
		v.shove(push.normalized()*force*(5.0 if cause == "rocket" else 3.2),point)
		if v.hurt(DENT[cause]*force*(1.5 if v == host else 1.0),attacker,cause,point): told = true
	return told

func wreck(v: Vehicle, attacker: int) -> void:
	if v.fate != 0: return
	var at := v.global_position
	var by = pilot(attacker)
	tell(_fate,[v.index,1])
	for seat in v.riders.size():
		var who := v.rider(seat)
		if who: who.hurt(500,attacker if by else who.peer_id,"wreck",at)
	for p in actors.get_children():
		if not p.is_in_group("arena_players") or not p.alive or p.ride: continue
		if by and by != p and not by.enemy(p): continue
		var gap: float = p.global_position.distance_to(at)
		if gap < BLAST: p.hurt(110*(1.0-gap/BLAST),attacker if by else p.peer_id,"wreck",at)
	v.wake()
	v.linear_velocity += Vector3.UP*5.5
	v.angular_velocity += Vector3(randf_range(-2.5,2.5),randf_range(-1,1),randf_range(-2.5,2.5))

func _bring_home(v: Vehicle) -> void:
	v.linear_velocity = Vector3.ZERO
	v.angular_velocity = Vector3.ZERO
	v.unused = 0.0
	v.last_attacker = 0
	tell(_fate,[v.index,0])

@rpc("authority","call_remote","reliable")
func _fate(number: int, next: int) -> void:
	var v := list[number]
	v.show_fate(next)
	if next == 0:
		v.global_transform = v.home
		v.net_pose = v.home
		v.net_speed = Vector3.ZERO
		v.steer = 0.0
		v.aim = Vector2.ZERO
		v.net_aim = Vector2.ZERO
		v.last_speed = Vector3.ZERO
		v.reset_physics_interpolation()
		if multiplayer.is_server(): v.freeze = true
	elif next == 2: v.freeze = true
	elif DisplayServer.get_name() != "headless":
		var fx := GunFx.of(actors)
		fx.explosion(v.global_position,Vector3.UP,true)
		Sound.play(self,v.global_position,"rocket_blast")
		for i in 16:
			fx.chunk(v.global_position+Vector3.UP*.4,GunFx.scatter(7,0,7)+Vector3.UP*randf_range(4,11),Vector3(randf_range(.06,.3),randf_range(.03,.08),randf_range(.06,.35)),Color(.12,.12,.11),randf_range(2,4))
		for p in actors.get_children():
			if p.is_in_group("arena_players") and p.local_player(): p.feel.shake(clampf(1.2-p.eye().distance_to(v.global_position)/30.0,0,1))

## A new round: everything back where it started.
func reset() -> void:
	for v in list:
		for seat in v.riders.size():
			if v.rider(seat): leave(v.rider(seat))
		_bring_home(v)

@rpc("authority","call_remote","unreliable")
func shot(number: int, id: String, barrel: int, ends: PackedVector3Array, normals: PackedVector3Array, kinds: PackedByteArray) -> void:
	if DisplayServer.get_name() != "headless": list[number].show_shot(id,barrel,ends,normals,kinds)

# ---- Keeping in step -----------------------------------------------------------------

func _report() -> void:
	beat += 1
	if peers.is_empty(): return
	var news := PackedFloat32Array()
	for v in list:
		# One that is parked only needs a mention now and then.
		if v.fate == 2 or (v.freeze and beat%12 != v.index%12): continue
		var at := v.global_position
		var turn := v.global_basis.get_rotation_quaternion()
		news.append_array([v.index,at.x,at.y,at.z,turn.x,turn.y,turn.z,turn.w,v.linear_velocity.x,v.linear_velocity.y,v.linear_velocity.z,
			v.angular_velocity.x,v.angular_velocity.y,v.angular_velocity.z,v.hp,v.steer,v.aim.x,v.aim.y])
	if news.is_empty(): return
	for id in peers:
		var stamp: Vector2i = stamps.get(id,Vector2i(-1,0))
		_news.rpc_id(id,news,stamp.x+stamp.y)

## A driver's machine marks its inputs, so that what the host says can be matched to the same moment there.
@rpc("any_peer","call_remote","unreliable_ordered",1)
func _stamp(number: int) -> void:
	if multiplayer.is_server(): stamps[multiplayer.get_remote_sender_id()] = Vector2i(number,0)

@rpc("authority","call_remote","unreliable_ordered",2)
func _news(news: PackedFloat32Array, moment: int) -> void:
	for i in range(0,news.size()-STRIDE+1,STRIDE):
		var number := int(news[i])
		if number < 0 or number >= list.size(): continue
		var v := list[number]
		var turn := Quaternion(news[i+4],news[i+5],news[i+6],news[i+7]).normalized()
		v.net_pose = Transform3D(Basis(turn),Vector3(news[i+1],news[i+2],news[i+3]))
		v.net_speed = Vector3(news[i+8],news[i+9],news[i+10])
		v.net_spin = Vector3(news[i+11],news[i+12],news[i+13])
		v.hp = news[i+14]
		v.net_aim = Vector2(news[i+16],news[i+17])
		v.net_age = 0.0
		if not v.heard:
			v.heard = true
			v.global_transform = v.net_pose
			v.aim = v.net_aim
			v.reset_physics_interpolation()
		if driving(v): _reconcile(v,moment)
		else: v.steer = news[i+15]

## Compares where the host had this vehicle with where it was here at that same moment, and closes the gap gently.
func _reconcile(v: Vehicle, moment: int) -> void:
	# With hardly any lag the host can be a tick ahead. Waiting for a match would then never correct anything.
	moment = mini(moment,tick)
	if not history.has(moment): return
	var then: Dictionary = history[moment]
	for old in history.keys():
		if old < moment: history.erase(old)
	var gap: Vector3 = v.net_pose.origin-(then.at+(paid-then.paid))
	if gap.length() > 5.0:
		v.global_transform = v.net_pose
		v.linear_velocity = v.net_speed
		v.angular_velocity = v.net_spin
		debt = Vector3.ZERO
		history.clear()
		v.reset_physics_interpolation()
		return
	debt = gap
	v.linear_velocity += (v.net_speed-then.speed)*.22
	v.angular_velocity += (v.net_spin-then.spin)*.18
	var twist: Quaternion = v.net_pose.basis.get_rotation_quaternion()*(then.turn as Quaternion).inverse()
	v.global_basis = Basis(Quaternion.IDENTITY.slerp(twist.normalized(),.22)*v.global_basis.get_rotation_quaternion())

func _own_tick(v: Vehicle, delta: float) -> void:
	_steer(v,delta)
	var share := debt*minf(1.0,delta*8.0)
	debt -= share
	paid += share
	if share.length_squared() > .0000001: v.global_position += share
	v.aim = v.net_aim
	history[tick] = {"at": v.global_position,"turn": v.global_basis.get_rotation_quaternion(),"speed": v.linear_velocity,"spin": v.angular_velocity,"paid": paid}
	history.erase(tick-180)

func _follow(v: Vehicle, delta: float) -> void:
	if not v.heard or v.fate == 2: return
	v.net_age += delta
	var age := minf(v.net_age,.15)
	var goal := v.net_pose.origin+v.net_speed*age
	var turn := v.net_pose.basis.get_rotation_quaternion()
	if v.net_spin.length() > .01: turn = Quaternion(v.net_spin.normalized(),v.net_spin.length()*age)*turn
	var near := 1.0-exp(-delta*20.0)
	var at := v.global_position.lerp(goal,near) if v.global_position.distance_to(goal) < 8 else goal
	v.global_transform = Transform3D(Basis(v.global_basis.get_rotation_quaternion().slerp(turn,near)),at)
	v.linear_velocity = v.net_speed
	v.angular_velocity = v.net_spin
	v.aim = Vector2(lerp_angle(v.aim.x,v.net_aim.x,near),lerpf(v.aim.y,v.net_aim.y,near))
