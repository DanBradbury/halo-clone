extends "res://vehicles/vehicle.gd"
## The Mastiff: a light armoured truck for three. The driver steers by looking, the passenger fires their own guns, and
## the gunner stands in the bed behind a pair of heavy machine guns that turn all the way round.

## How high the middle of the hull sits over level ground.
const RIDE := .65
## How fast sideways keys swing the driver's view, and with it the truck.
const VIEW_TURN := 1.6
const TOP := 20.0
const REVERSE := 8.5
const PULL := 7.6
const BRAKES := 17.0
const WHEEL := .50
## Wheels hang from here, and this much of the spring is left when it is parked.
const AXLES := [Vector3(-1.02,.02,-1.52),Vector3(1.02,.02,-1.52),Vector3(-1.02,.02,1.50),Vector3(1.02,.02,1.50)]
const REST := .44
const SPRING := 44.0
const DAMP := 5.2
const LOCK := .56

# The guns.
const MOUNT := Vector3(0,1.20,1.34)
const STAND := .74
const RATE := .095
const DAMAGE := 8.0
const SPREAD := .011
const RANGE := 180.0
const SWING := 5.5
const TILT := Vector2(-.42,.80)

const PAINT := Color("#6f7247")
const PAINT_2 := Color("#565a3a")
const DARK := Color("#26292a")
const STEEL := Color("#5b6062")
const RUBBER := Color("#17191a")
const LAMP := Color(1.0,.86,.62,.85)
const TAIL := Color(1.0,.10,.05,.85)

var wheels: Array[Node3D] = []
var drops := [.16,.16,.16,.16]
var touching := 0
var turret: Node3D
var guns: Node3D
var column: Node3D
var muzzles: Array[Node3D] = []
var barrel := 0
var recoil := 0.0
var rolled := 0.0
var heat := 0.0

func _init() -> void:
	title = "MASTIFF"
	full_hp = 600.0
	hull = AABB(Vector3(-1.18,-.45,-2.62),Vector3(2.36,.80,5.10))
	seats = [
		{"name": "DRIVER","verb": "DRIVE MASTIFF","at": Transform3D(Basis.IDENTITY,Vector3(-.50,-.44,-.16)),"pose": "drive","low": 1.0,"free": false,"pivot": Vector3(0,1.75,0),"back": 6.4,"pitch": -.16},
		{"name": "PASSENGER","verb": "RIDE IN MASTIFF","at": Transform3D(Basis.IDENTITY,Vector3(.50,-.44,-.16)),"pose": "ride","low": 1.0,"free": true},
		{"name": "GUNNER","verb": "MAN THE GUN","at": Transform3D(Basis.IDENTITY,Vector3(0,.06,2.0)),"pose": "gun","low": 0.0,"free": false,"pivot": MOUNT+Vector3(0,.95,0),"back": 3.1,"pitch": -.08}]

func _engine_sound() -> AudioStream: return Sound.looped("mastiff")

# ---- Driving -------------------------------------------------------------------------

func _build() -> void:
	mass = 1800
	gravity_scale = 1.25
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0,-.42,.06)
	linear_damp = .02
	angular_damp = .9
	box(Vector3(0,-.13,.05),Vector3(2.1,.58,4.5))
	box(Vector3(0,-.02,-2.05),Vector3(1.7,.62,1.0),Vector3(.10,0,0))
	# The bars over the seats keep the hull off the ground when it rolls.
	box(Vector3(0,.98,.42),Vector3(1.66,.40,.14))
	if DisplayServer.get_name() != "headless": _dress()
	else:
		turret = part(body,"Turret",MOUNT)
		guns = part(turret,"Guns")

func drive(delta: float, manned: bool, throttle: float, _slide: float, yaw: float, _pitch: float, buttons: int) -> void:
	var up := global_basis.y
	var forward := -global_basis.z
	var speed := linear_velocity.dot(forward)
	var goal := 0.0
	if manned:
		var off := angle_difference(atan2(-forward.x,-forward.z),yaw)
		# Backing up, the wheels turn the other way to bring the nose round to the same place.
		if speed < -.8 or (throttle < 0 and speed < .8): off = -off
		var lock := lerpf(LOCK,.13,smoothstep(3.0,TOP,absf(speed)))
		goal = clampf(off*1.5,-lock,lock)
	steer = move_toward(steer,goal,delta*3.2)
	var brake := manned and (buttons & BOOST) != 0
	effort = clampf(absf(speed)/TOP*.75+absf(throttle)*.25,0,1)
	touching = 0
	var space := get_world_3d().direct_space_state
	var share := mass*.25
	var mine: Array[RID] = [get_rid()]
	for i in 4:
		var top := global_transform*(AXLES[i] as Vector3)
		var reach := REST+WHEEL
		var query := PhysicsRayQueryParameters3D.create(top+up*.25,top-up*reach,1|LAYER,mine)
		var hit := space.intersect_ray(query)
		if hit.is_empty() or hit.normal.dot(up) < .2:
			drops[i] = move_toward(drops[i],REST,delta*2.0)
			continue
		touching += 1
		var length := clampf(top.distance_to(hit.position)-WHEEL if (top-hit.position).dot(up) > 0 else 0.0,0.0,REST)
		drops[i] = length
		var arm_at: Vector3 = hit.position-global_position
		var moving := speed_at(hit.position)
		var squeeze := REST-length
		var closing := -moving.dot(up)
		var load := share*maxf(0.0,SPRING*squeeze+(DAMP if closing > 0 else DAMP*1.5)*closing)
		# Bottoming out pushes back hard instead of letting the floor through.
		if length < .05: load += share*(.05-length)*600.0
		load = minf(load,share*70.0)
		apply_force(up*load,top-global_position)
		var normal: Vector3 = hit.normal
		var heading := forward.rotated(up,steer) if i < 2 else forward
		heading = (heading-normal*heading.dot(normal)).normalized()
		var across := heading.cross(normal)
		var along := moving.dot(heading)
		var slip := moving.dot(across)
		var grip := load*(1.5 if i < 2 else 1.42)
		var push := 0.0
		if not manned: push = -clampf(along*6.0,-4.0,4.0)*share
		elif brake: push = -clampf(along*8.0,-12.0,12.0)*share
		elif absf(throttle) > .05:
			if along*throttle < -.5: push = signf(throttle)*BRAKES*share
			else: push = throttle*PULL*share*(1.0-smoothstep(.72,1.0,absf(along)/(TOP if throttle > 0 else REVERSE)))*1.35
		# Rolls out, but does not creep down a slope.
		else: push = -clampf(along*(7.0 if absf(along) < .7 else 1.2),-3.0,3.0)*share
		# The back lets go first, which is how to throw it round a corner.
		if brake and i >= 2: grip *= .55
		var hold := -slip*share*.34/delta
		var force := Vector2(hold,push).limit_length(grip)
		# Taken a little above the ground, which keeps it from tipping over in every hard turn.
		apply_force(across*force.x+heading*force.y,arm_at+up*.42)
	if touching == 0:
		# In the air the nose follows the way it is going, so that jumps land on the wheels.
		angular_velocity += up.cross(Vector3.UP)*delta*2.2
	elif touching >= 2 and up.y > .5:
		angular_velocity += up.cross(Vector3.UP)*delta*1.2

# ---- The guns ------------------------------------------------------------------------

func seat_pose(seat: int) -> Transform3D:
	if seat != 2: return super(seat)
	# The gunner walks round with the guns.
	var turned := Basis(Vector3.UP,aim.x)
	return global_transform*Transform3D(turned,Vector3(MOUNT.x,.06,MOUNT.z)+turned.z*STAND)

func grips(seat: int) -> Array:
	if seat == 0: return [Vector3(-.15,.62,-.50),Vector3(.15,.62,-.50)]
	if seat == 2:
		var lean := Basis(Vector3.RIGHT,aim.y)
		var hub := Vector3(0,MOUNT.y-.06,-STAND)
		return [hub+lean*Vector3(-.13,.02,.40),hub+lean*Vector3(.13,.02,.40)]
	return []

func arm(delta: float) -> void:
	cooldown = maxf(0.0,cooldown-delta)
	var gunner := rider(2)
	if not gunner:
		aim.y = move_toward(aim.y,0.0,delta)
		return
	var from := pivot(2,global_transform)
	var way := Basis.from_euler(Vector3(gunner.pitch,gunner.rotation.y,0))*Vector3.FORWARD
	var crew_now := crew()
	var query := PhysicsRayQueryParameters3D.create(from,from+way*RANGE,1|2|LAYER,crew_now)
	var seen := get_world_3d().direct_space_state.intersect_ray(query)
	var mark: Vector3 = seen.get("position",from+way*RANGE)
	var center := global_transform*MOUNT
	# Something right in front of the guns must not swing them sideways.
	if (mark-center).length() < 3.0: mark = center+way*3.0
	var local := global_basis.inverse()*(mark-center).normalized()
	aim.x = wrapf(rotate_toward(aim.x,atan2(-local.x,-local.z),SWING*delta),-PI,PI)
	aim.y = clampf(move_toward(aim.y,asin(clampf(local.y,-1,1)),SWING*delta),TILT.x,TILT.y)
	if (gunner.flags & 8) == 0 or cooldown > 0: return
	cooldown += RATE
	barrel = 1-barrel
	gunner.set_cloak(0)
	var line := global_basis*Basis.from_euler(Vector3(aim.y,aim.x,0))
	var start := center+line*Vector3((barrel*2-1)*.11,0,-.35)
	# Converges on the mark once the guns are on it.
	var to := (mark-start).normalized()
	if to.dot(-line.z) < .995: to = -line.z
	to = (to+line.x*randfn(0,SPREAD)*.6+line.y*randfn(0,SPREAD)*.6).normalized()
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(start,start+to*RANGE,1|2|LAYER,crew_now))
	var kind: int = gunner.surface_of(hit)
	fleet.tell(fleet.shot,[index,"turret",barrel,PackedVector3Array([hit.get("position",start+to*RANGE)]),PackedVector3Array([hit.get("normal",Vector3.ZERO)]),PackedByteArray([kind])])
	if hit.is_empty(): return
	if gunner.enemy(hit.collider):
		hit.collider.hurt(DAMAGE,gunner.peer_id,"turret",start)
		gunner.feedback(not hit.collider.alive)
	elif hit.collider.is_in_group("vehicles") and hit.collider.hurt(fleet.DENT.turret,gunner.peer_id,"turret",start): gunner.feedback()

func show_shot(_id: String, which: int, ends: PackedVector3Array, normals: PackedVector3Array, kinds: PackedByteArray) -> void:
	if not drawn: return
	var at := muzzles[which].global_position
	var fx := GunFx.of(fleet.actors)
	var mine: bool = riders[2] == multiplayer.get_unique_id()
	Sound.play(fleet,at,"turret",mine)
	var way := at.direction_to(ends[0])
	fx.shot("turret",at,way,ends,normals,kinds)
	# Seen from behind the guns the flash lies right on the target, so the gunner gets less of it.
	var bright := .28 if mine else 1.0
	fx.glow(at+way*.16,.30*(.55 if mine else 1.0),.5,.045,GunFx.FIRE,1.8*bright)
	fx.glow(at+way*.38,.19*(.55 if mine else 1.0),.4,.04,Color("#ffd28a"),1.6*bright)
	fx.light(at+way*.3,GunFx.FIRE,7.0,2.4,.06)
	fx.puff(at+way*.2,way*1.6+Vector3.UP*.4,.07,.7,.5,Color(.33,.32,.30),.16)
	fx.casing("br",Transform3D(guns.global_basis,guns.global_transform*Vector3((which*2-1)*.20,0,.05)),linear_velocity)
	recoil = 1.0
	heat = minf(1.0,heat+.05)
	if mine: rider(2).feel.shake(.10)

func draw_reticle(hud: Control, seat: int, center: Vector2, color: Color, halo: Color) -> void:
	if seat != 2:
		super(hud,seat,center,color,halo)
		return
	var r := 19.0+recoil*3.0
	for i in 4:
		var a := PI*.25+i*PI*.5
		hud.draw_arc(center,r,a-.5,a+.5,14,halo,4,true)
		hud.draw_arc(center,r,a-.5,a+.5,14,color,1.6,true)
	hud.draw_circle(center,1.6,color,true,-1,true)

# ---- On screen --------------------------------------------------------------------------

func animate(delta: float) -> void:
	var speed := (linear_velocity if not freeze or multiplayer.is_server() else net_speed).dot(-global_basis.z)
	if freeze and not multiplayer.is_server():
		effort = lerpf(effort,clampf(absf(speed)/TOP*.85+.1,0,1),minf(1.0,delta*6))
		_feel_wheels(delta)
	rolled = fposmod(rolled-speed*delta/WHEEL,TAU)
	for i in 4:
		var at: Vector3 = AXLES[i]
		wheels[i].position = wheels[i].position.lerp(Vector3(at.x,at.y-drops[i],at.z),1.0-exp(-delta*30.0))
		wheels[i].basis = Basis(Vector3.UP,steer if i < 2 else 0.0)*Basis(Vector3.RIGHT,rolled)*Basis(Vector3.UP,PI if i%2 == 0 else 0.0)
	column.rotation.z = steer*2.4
	recoil = move_toward(recoil,0.0,delta*14.0)
	heat = move_toward(heat,0.0,delta*.25)
	turret.rotation.y = lerp_angle(turret.rotation.y,aim.x,1.0-exp(-delta*26.0))
	guns.rotation.x = lerpf(guns.rotation.x,aim.y,1.0-exp(-delta*26.0))
	guns.position.z = recoil*.035

## Copies that are only moved by hand still find the ground for their wheels.
func _feel_wheels(_delta: float) -> void:
	var space := get_world_3d().direct_space_state
	var up := global_basis.y
	for i in 4:
		var top := global_transform*(AXLES[i] as Vector3)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(top+up*.25,top-up*(REST+WHEEL),1))
		drops[i] = REST if hit.is_empty() else clampf((top-hit.position).dot(up)-WHEEL,0.0,REST)

func _dust(fx: Node3D, speed: Vector3) -> void:
	var pace := Vector2(speed.x,speed.z).length()
	if pace < 4.0: return
	var side := absf(speed.dot(global_basis.x))
	for i: int in [2,3]:
		if drops[i] >= REST-.02: continue
		var at := wheels[i].global_position-global_basis.y*WHEEL*.8+global_basis.z*.35
		var much := clampf((pace-4.0)/14.0+side*.10,0,1)
		fx.puff(at,-speed*.10+GunFx.scatter(.6,.3,.6)+Vector3.UP*.7,.25+.25*much,1.9+much,.8+.5*much,DUST,.10+.20*much)
		if randf() < much*.5: fx.chunk(at,-speed*.16+GunFx.scatter(1.2,.6,1.2)+Vector3.UP*2.2,Vector3.ONE*randf_range(.02,.05),DUST.darkened(.3),.9)

static var _meshes := {}

func _dress() -> void:
	_piece(body,"hull",_hull)
	for i in 4:
		var wheel := part(body,"Wheel%d" % i,AXLES[i]-Vector3(0,.16,0))
		_piece(wheel,"wheel",_wheel)
		wheels.append(wheel)
	column = part(body,"Column",Vector3(-.50,.20,-.66))
	column.rotation.x = -.45
	var rim := part(column,"Rim")
	_piece(rim,"rim",_rim)
	turret = part(body,"Turret",MOUNT)
	_piece(turret,"turret",_turret)
	guns = part(turret,"Guns")
	_piece(guns,"guns",_guns)
	for side: int in [-1,1]: muzzles.append(part(guns,"Muzzle%d" % side,Vector3(side*.11,.02,-1.36)))
	for side: int in [-1,1]:
		var lamp := SpotLight3D.new()
		lamp.position = Vector3(side*.62,.10,-2.52)
		lamp.rotation.x = -.06
		lamp.light_color = Color(1,.9,.72)
		lamp.light_energy = 2.0
		lamp.spot_range = 20.0
		lamp.spot_angle = 30.0
		body.add_child(lamp)

static func _piece(joint: Node3D, id: String, sculpt: Callable) -> void:
	if not _meshes.has(id):
		var piece := Armor.Piece.new()
		sculpt.call(piece)
		Armor.finish(piece,joint,false)
		_meshes[id] = joint.get_child(joint.get_child_count()-1).mesh
		return
	var mesh := MeshInstance3D.new()
	mesh.mesh = _meshes[id]
	mesh.material_override = Armor.material
	joint.add_child(mesh)

static func _hull(p: Armor.Piece) -> void:
	# Frame and floor.
	p.slab(Vector3(0,-.42,.05),Vector3(1.55,.14,4.5),DARK,Vector3.ZERO,Vector2.ONE,Vector2.ZERO,.03)
	p.slab(Vector3(0,-.30,-1.52),Vector3(1.9,.10,.12),STEEL)
	p.slab(Vector3(0,-.30,1.50),Vector3(1.9,.10,.12),STEEL)
	# The nose: a wedge split down the middle, with a grille between the lamps.
	p.slab(Vector3(0,-.10,-1.78),Vector3(1.42,.58,1.46),PAINT,Vector3.ZERO,Vector2(.90,.84),Vector2(0,.12),.05)
	for s: int in [-1,1]:
		p.slab(Vector3(s*.35,.235,-1.38),Vector3(.60,.13,1.22),PAINT,Vector3(.10,0,0),Vector2(.88,.86),Vector2.ZERO,.03)
		p.slab(Vector3(s*.35,.31,-1.10),Vector3(.34,.05,.42),DARK,Vector3(.10,0,0),Vector2(.9,.9),Vector2.ZERO,.012)
		p.slab(Vector3(s*.62,.06,-2.47),Vector3(.30,.24,.20),PAINT_2,Vector3(-.10,0,0),Vector2(.9,.8),Vector2.ZERO,.03)
		p.slab(Vector3(s*.62,.07,-2.575),Vector3(.20,.11,.03),LAMP,Vector3(-.10,0,0),Vector2.ONE,Vector2.ZERO,.006)
	p.slab(Vector3(0,.262,-1.42),Vector3(.09,.12,1.16),PAINT_2,Vector3(.10,0,0),Vector2(.8,.92),Vector2.ZERO,.02)
	for i in 5: p.slab(Vector3(0,-.14+i*.062,-2.50+i*.018),Vector3(.86,.026,.07),DARK,Vector3(-.16,0,0),Vector2.ONE,Vector2.ZERO,.006)
	# A bumper like a plough, on two arms, with a winch.
	for s: int in [-1,1]:
		p.slab(Vector3(s*.50,-.27,-2.63),Vector3(1.02,.30,.15),STEEL,Vector3(.20,-s*.20,0),Vector2(.96,.7),Vector2.ZERO,.03)
		p.slab(Vector3(s*.52,-.30,-2.30),Vector3(.14,.14,.60),DARK)
		p.slab(Vector3(s*.30,-.16,-2.75),Vector3(.07,.13,.10),PAINT_2)
	lathe(p,Vector3(-.17,-.12,-2.66),[[0,0,DARK],[0,.07,STEEL],[.34,.07,STEEL],[.34,0,DARK]],12)
	# Fenders: three facets over each wheel, hung clear of the hull.
	for s: int in [-1,1]:
		for axle: float in [-1.52,1.50]:
			p.slab(Vector3(s*1.02,.40,axle),Vector3(.56,.07,.72),PAINT,Vector3(0,0,-s*.07),Vector2(.94,.94),Vector2.ZERO,.02)
			p.slab(Vector3(s*1.02,.245,axle-.53),Vector3(.56,.07,.50),PAINT,Vector3(-.68,0,-s*.07),Vector2(.94,.94),Vector2.ZERO,.02)
			p.slab(Vector3(s*1.02,.245,axle+.53),Vector3(.56,.07,.50),PAINT,Vector3(.68,0,-s*.07),Vector2(.94,.94),Vector2.ZERO,.02)
			p.slab(Vector3(s*.80,.16,axle),Vector3(.10,.42,1.10),PAINT_2,Vector3.ZERO,Vector2(1,.72),Vector2.ZERO,.02)
			p.slab(Vector3(s*.76,-.02,axle+.18),Vector3(.09,.44,.09),STEEL,Vector3(.25,0,0))
			p.slab(Vector3(s*.72,-.20,axle),Vector3(.50,.08,.16),DARK,Vector3(0,0,s*.10))
		# Low doors: a sill, a cut-away plate and a step.
		p.slab(Vector3(s*.97,-.22,.02),Vector3(.16,.44,1.62),PAINT,Vector3.ZERO,Vector2(.7,.94),Vector2(-s*.02,0),.03)
		p.slab(Vector3(s*.93,.06,.30),Vector3(.08,.26,.86),PAINT_2,Vector3.ZERO,Vector2(.8,.66),Vector2(0,.08),.02)
		p.slab(Vector3(s*1.07,-.42,.02),Vector3(.20,.05,1.20),STEEL,Vector3.ZERO,Vector2.ONE,Vector2.ZERO,.01)
	# Cabin: firewall, dash, seats.
	p.slab(Vector3(0,.02,-.92),Vector3(1.72,.62,.12),DARK)
	p.slab(Vector3(0,.28,-.84),Vector3(1.70,.16,.30),PAINT_2,Vector3(.16,0,0),Vector2(.96,.7),Vector2(0,-.03),.03)
	p.slab(Vector3(.50,.25,-.70),Vector3(.46,.10,.08),DARK,Vector3(.3,0,0))
	p.slab(Vector3(-.50,.315,-.72),Vector3(.30,.08,.05),Color(.48,.83,.95,.85),Vector3(-.5,0,0),Vector2.ONE,Vector2.ZERO,.006)
	p.slab(Vector3(0,-.22,-.15),Vector3(.24,.34,1.20),DARK,Vector3.ZERO,Vector2(.8,.95),Vector2.ZERO,.02)
	for s: int in [-1,1]:
		p.slab(Vector3(s*.50,-.24,-.06),Vector3(.54,.16,.56),DARK,Vector3(.08,0,0),Vector2(.92,.92),Vector2.ZERO,.04)
		p.slab(Vector3(s*.50,.16,.28),Vector3(.52,.74,.14),DARK,Vector3(.14,0,0),Vector2(.8,.8),Vector2.ZERO,.04)
	# The bed: a deck with low sides, an ammunition locker and a bulkhead behind the seats.
	p.slab(Vector3(0,.00,1.44),Vector3(1.72,.10,1.96),STEEL,Vector3.ZERO,Vector2.ONE,Vector2.ZERO,.015)
	p.slab(Vector3(0,-.18,1.44),Vector3(1.46,.30,1.90),DARK)
	p.slab(Vector3(0,.14,.46),Vector3(1.76,.72,.10),PAINT,Vector3.ZERO,Vector2(.94,1),Vector2.ZERO,.02)
	for s: int in [-1,1]: p.slab(Vector3(s*.84,.17,2.16),Vector3(.08,.26,.50),PAINT,Vector3.ZERO,Vector2(1,.7),Vector2(0,-.06),.015)
	p.slab(Vector3(0,-.16,2.50),Vector3(1.66,.26,.12),PAINT_2,Vector3(-.12,0,0),Vector2(.95,1),Vector2.ZERO,.02)
	for s: int in [-1,1]:
		p.slab(Vector3(s*.66,-.12,2.57),Vector3(.20,.08,.03),TAIL,Vector3.ZERO,Vector2.ONE,Vector2.ZERO,.005)
		p.slab(Vector3(s*.40,-.36,2.52),Vector3(.12,.16,.12),STEEL)
	# A raked frame over the seats.
	for s: int in [-1,1]:
		beam(p,Vector3(s*.80,.30,.46),Vector3(s*.74,1.14,.40),.085,DARK)
		beam(p,Vector3(s*.74,1.14,.40),Vector3(s*.80,.34,-.86),.060,DARK)
		beam(p,Vector3(s*.74,1.10,.42),Vector3(s*.80,.20,1.02),.060,DARK)
		p.slab(Vector3(s*.44,1.225,.36),Vector3(.30,.10,.09),DARK,Vector3.ZERO,Vector2(.9,.8),Vector2.ZERO,.015)
		p.slab(Vector3(s*.44,1.228,.312),Vector3(.24,.062,.02),LAMP,Vector3.ZERO,Vector2.ONE,Vector2.ZERO,.004)
	beam(p,Vector3(-.76,1.14,.40),Vector3(.76,1.14,.40),.085,DARK)
	# Exhaust, aerial and a spare can.
	beam(p,Vector3(.98,-.05,.86),Vector3(.98,.72,.86),.10,STEEL)
	beam(p,Vector3(.98,.72,.86),Vector3(1.03,.86,.98),.085,DARK)
	beam(p,Vector3(-.90,.28,.62),Vector3(-.94,1.95,.90),.016,DARK)
	p.slab(Vector3(-.98,.14,.84),Vector3(.18,.42,.30),PAINT_2,Vector3.ZERO,Vector2(.9,.9),Vector2.ZERO,.02)

static func _wheel(p: Armor.Piece) -> void:
	# The outer face is towards +X.
	lathe(p,Vector3.ZERO,[[-.17,.20,DARK],[-.17,.42,RUBBER],[-.12,WHEEL-.03,RUBBER],[.12,WHEEL-.03,RUBBER],[.17,.42,RUBBER],[.17,.30,RUBBER],
		[.12,.29,STEEL],[.08,.24,STEEL],[.09,.13,PAINT_2],[.17,.11,PAINT_2],[.19,.08,STEEL],[.19,0,STEEL]],24)
	for i in 20:
		var turn := TAU*i/20.0
		for s: int in [-1,1]:
			var angle := turn+(PI/20.0 if s > 0 else 0.0)
			p.slab(Vector3(s*.075,cos(angle)*(WHEEL-.02),sin(angle)*(WHEEL-.02)),Vector3(.15,.045,.085),RUBBER,Vector3(angle,0,s*.10),Vector2(.9,.7),Vector2.ZERO,.006)
	for i in 6:
		var turn := TAU*i/6.0
		p.slab(Vector3(.12,cos(turn)*.20,sin(turn)*.20),Vector3(.05,.17,.06),PAINT_2,Vector3(turn,0,0),Vector2(.8,.7),Vector2.ZERO,.008)

static func _rim(p: Armor.Piece) -> void:
	for i in 10:
		var a := TAU*i/10.0
		var b := TAU*(i+1)/10.0
		beam(p,Vector3(cos(a),sin(a),0)*.17,Vector3(cos(b),sin(b),0)*.17,.030,RUBBER)
	beam(p,Vector3(-.16,0,0),Vector3(.16,0,0),.030,STEEL)
	beam(p,Vector3(0,-.16,0),Vector3(0,0,0),.030,STEEL)
	beam(p,Vector3.ZERO,Vector3(0,0,-.30),.045,DARK)

static func _turret(p: Armor.Piece) -> void:
	var up := Basis(Vector3.BACK,PI*.5)
	# A ring on the deck, a leaning post and a cradle.
	lathe(p,Vector3(0,-1.15,0),[[0,.44,DARK],[.05,.44,STEEL],[.07,.40,STEEL],[.07,.28,DARK],[.16,.20,DARK],[.20,0,DARK]],20,up)
	beam(p,Vector3(0,-1.05,-.05),Vector3(0,-.20,0),.15,PAINT_2)
	beam(p,Vector3(-.20,-1.05,.10),Vector3(-.10,-.45,0),.06,STEEL)
	beam(p,Vector3(.20,-1.05,.10),Vector3(.10,-.45,0),.06,STEEL)
	p.slab(Vector3(0,-.18,0),Vector3(.38,.09,.26),DARK)
	for s: int in [-1,1]: p.slab(Vector3(s*.215,-.05,0),Vector3(.04,.26,.18),PAINT_2,Vector3.ZERO,Vector2(1,.6),Vector2.ZERO,.01)

static func _guns(p: Armor.Piece) -> void:
	p.slab(Vector3(0,.01,.06),Vector3(.34,.20,.56),DARK,Vector3.ZERO,Vector2(.86,.96),Vector2.ZERO,.02)
	p.slab(Vector3(0,.125,.02),Vector3(.22,.05,.40),PAINT_2,Vector3.ZERO,Vector2(.8,.9),Vector2.ZERO,.012)
	for s: int in [-1,1]:
		var line := Basis(Vector3.UP,PI*.5)
		# Each barrel runs in a vented jacket to a brake.
		lathe(p,Vector3(s*.11,.02,-.20),[[0,0,DARK],[0,.058,STEEL],[.62,.058,STEEL],[.64,.030,DARK],[1.02,.028,DARK],[1.02,.046,STEEL],[1.16,.046,STEEL],[1.16,.016,DARK],[1.12,0,DARK]],12,line)
		for i in 5: p.slab(Vector3(s*.11,.078,-.28-i*.11),Vector3(.030,.012,.065),RUBBER,Vector3.ZERO,Vector2.ONE,Vector2.ZERO,.003)
		# Spade grips at the back.
		beam(p,Vector3(s*.13,-.08,.38),Vector3(s*.13,.10,.40),.036,RUBBER)
		beam(p,Vector3(s*.13,.08,.40),Vector3(s*.10,.05,.28),.028,STEEL)
		# Shields either side of a slot to look through.
		p.slab(Vector3(s*.35,.10,-.28),Vector3(.40,.66,.035),PAINT,Vector3(.10,s*.22,0),Vector2(.72,1),Vector2(-s*.02,0),.012)
		p.slab(Vector3(s*.36,-.02,-.305),Vector3(.24,.20,.02),PAINT_2,Vector3(.10,s*.22,0),Vector2(.8,1),Vector2.ZERO,.006)
		# Ammunition drums.
		lathe(p,Vector3(s*.19-(.0 if s > 0 else .15),-.03,.12),[[0,0,DARK],[0,.135,PAINT_2],[.02,.15,PAINT_2],[.13,.15,PAINT_2],[.15,.135,PAINT_2],[.15,0,DARK]],14)
	beam(p,Vector3(0,.14,.14),Vector3(0,.22,.14),.018,STEEL)
	beam(p,Vector3(-.035,.235,.14),Vector3(.035,.235,.14),.014,STEEL)
