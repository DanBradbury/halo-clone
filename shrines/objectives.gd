extends Node3D

signal point_scored(peer_id: int)
signal objective_event(kind: String, actor_id: int, team: int)
const Models = preload("res://player/models.gd")
const Skull = preload("res://shrines/oddball_skull.gd")
const Look = preload("res://look/look.gd")
const CLOTH = preload("res://shrines/standard.gdshader")
const TEAM := [Color("#d0452c"),Color("#3f7fd0")]
var rules := ""
var homes: Array = []
var holders: Array = []
var spots: Array = []
var returns: Array = []
var markers: Array[Node3D] = []
var possession := 0.0
var players: Node3D
var local_arm: Node3D
var loose_skull: RigidBody3D
var skull_basis := Basis.IDENTITY
var skull_speed := Vector3.ZERO
var rolling := false
var revision := 0
var motion_age := 0.0

func configure(mode: String, roster: Node3D) -> void:
	rules = mode
	players = roster
	# Each map knows where its flags stand and where the skull waits.
	var arena = get_parent()
	arena.bases_held = rules == "Capture the Flag"
	homes = [arena.skull_home+Vector3.UP*Skull.RADIUS] if rules == "Oddball" else arena.flag_homes.map(func(at: Vector3): return at+Vector3.UP*.08)
	for i in homes.size():
		var mark := Skull.new() if rules == "Oddball" else Node3D.new()
		add_child(mark)
		markers.append(mark)
		if rules != "Oddball":
			_banner(mark,i)
			_stand(homes[i],i)
	reset_state()

## A war standard: cloth hung from a crossbar, so it reads from every side and trails behind whoever carries it.
func _banner(mark: Node3D, team: int) -> void:
	var brass := Color("#c9b580")
	Models.box(mark,Vector3.UP*1.22,Vector3(.055,2.44,.055),Color("#3b3630"))
	Models.box(mark,Vector3(0,2.22,0),Vector3(1.02,.055,.055),brass)
	for s: int in [-1,1]: Models.box(mark,Vector3(s*.53,2.22,0),Vector3(.07,.12,.09),brass)
	for band: float in [.12,.90,1.02]: Models.box(mark,Vector3.UP*band,Vector3(.08,.05,.08),brass)
	var tip := PrismMesh.new()
	tip.size = Vector3(.16,.32,.05)
	Models.part(mark,tip,Vector3.UP*2.58,TEAM[team],true)
	var cloth := QuadMesh.new()
	cloth.size = Vector2(.92,1.36)
	cloth.subdivide_width = 8
	cloth.subdivide_depth = 10
	var weave := ShaderMaterial.new()
	weave.shader = CLOTH
	weave.set_shader_parameter("dye",TEAM[team]*1.5)
	weave.set_shader_parameter("element",team*2)
	var sail := MeshInstance3D.new()
	sail.mesh = cloth
	sail.material_override = weave
	sail.position = Vector3(0,1.53,-.05)
	mark.add_child(sail)

## The stand stays lit in team colour whether its flag is home or not. Everything on it is flush with the floor.
func _stand(at: Vector3, team: int) -> void:
	if DisplayServer.get_name() == "headless": return
	for ring: Array in [[1.55,.030,false],[1.42,.040,true],[1.30,.046,false],[.34,.09,false]]:
		var disc := MeshInstance3D.new()
		disc.mesh = Look.prism_mesh(ring[0],ring[1],16,.008)
		disc.material_override = Look.glow(TEAM[team],1.7) if ring[2] else Look.surface(Color("#3a4146"),0,{"metal": .8,"rough": .42,"moss_amount": 0.0,"boxed": false})
		disc.position = at+Vector3.UP*(ring[1]*.5-.08)
		disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(disc)
	Look.glow_pool(self,at-Vector3.UP*.02,2.6,TEAM[team],.34,.6)
	Look.beam(self,at,1.2,3.6,TEAM[team],.13)
	var lamp := OmniLight3D.new()
	lamp.position = at+Vector3.UP*2.4
	lamp.light_color = TEAM[team].lerp(Color.WHITE,.25)
	lamp.light_energy = 2.2
	lamp.omni_range = 8.0
	add_child(lamp)

func reset_state() -> void:
	_stop_roll()
	spots = homes.duplicate()
	holders.resize(homes.size())
	holders.fill(0)
	returns.resize(homes.size())
	returns.fill(0.0)
	possession = 0
	_update_markers()

func _update_markers(delta := 0.0) -> void:
	if local_arm: local_arm.hide()
	for i in holders.size():
		var carrier = players.get_node_or_null(str(holders[i])) if holders[i] != 0 else null
		var mark := markers[i]
		mark.visible = true
		if rules != "Oddball":
			# Slung on the carrier's back, smaller and high enough that the cloth never hides them.
			mark.transform = carrier.global_transform*Transform3D(Basis(Vector3.RIGHT,.16).scaled(Vector3.ONE*.72),Vector3(.12,1.06,.24)) if carrier else Transform3D(Basis.IDENTITY,spots[i])
			mark.visible = not (carrier and carrier.local_player())
		elif carrier:
			if carrier.local_player():
				if carrier.aiming:
					mark.hide()
					continue
				if not local_arm:
					local_arm = Node3D.new()
					add_child(local_arm)
					Models.gauntlet(local_arm,Vector3(-.035,-.106,0),Vector3(-.15,-.30,.22),carrier.suit_color)
					Models.set_cast_mode(local_arm,GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
				# Keep the skull and forearm inside the lower left at every regular FOV.
				var framing := tan(deg_to_rad(carrier.camera.fov)*.5)/tan(deg_to_rad(100.)*.5)
				var grip := Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*framing),Vector3(-.24*framing,-.156*framing,-.63))
				local_arm.global_transform = carrier.camera.global_transform * grip
				local_arm.show()
				if carrier.support_hand: carrier.support_hand.hide()
				mark.global_transform = local_arm.global_transform * Transform3D(Basis(Vector3.UP,PI+.12).scaled(Vector3.ONE*.41),Vector3.ZERO)
			else:
				mark.transform = carrier.transform * Transform3D(Basis(Vector3.UP,-.50),Vector3(-.37,1.02,-.20))
		elif rolling and loose_skull:
			mark.transform = loose_skull.transform
		elif rolling and delta > 0:
			motion_age += delta
			var pose := Transform3D(skull_basis,spots[i] + skull_speed*minf(motion_age,.10))
			mark.transform = mark.transform.interpolate_with(pose,1-exp(-26*delta))
		else:
			mark.transform = Transform3D(skull_basis,spots[i])

func _process(delta: float) -> void:
	_update_markers(delta)

func sync_peer(id: int) -> void:
	_state.rpc_id(id,holders,spots,revision,skull_basis,rolling,skull_speed)

@rpc("authority","call_remote","reliable")
func _state(owners: Array,locations: Array,version: int,orientation: Basis,moving: bool,speed: Vector3) -> void:
	holders = owners.duplicate()
	spots = locations.duplicate()
	revision = version
	skull_basis = orientation
	skull_speed = speed
	rolling = moving
	motion_age = 0
	_update_markers()

func broadcast() -> void:
	revision += 1
	_state.rpc(holders,spots,revision,skull_basis,rolling,skull_speed)

@rpc("authority","call_local","reliable")
func _announce(kind: String, actor_id: int, team: int) -> void:
	objective_event.emit(kind,actor_id,team)

@rpc("authority","call_remote","unreliable_ordered")
func _skull_motion(version: int,pose: Transform3D,speed: Vector3) -> void:
	if version == revision and rolling:
		spots[0] = pose.origin
		skull_basis = pose.basis
		skull_speed = speed
		motion_age = 0

func _drop_skull(p) -> void:
	loose_skull = Skull.drop_body()
	var forward: Vector3 = -p.basis.z
	loose_skull.transform = Transform3D(p.basis,p.position+Vector3.UP*.84)
	loose_skull.linear_velocity = (p.velocity*.65 + forward*2.5 + Vector3.UP*1.3).limit_length(12)
	loose_skull.angular_velocity = Vector3.UP.cross(forward)*6 + Vector3.UP*.9
	add_child(loose_skull)
	spots[0] = loose_skull.position
	skull_basis = loose_skull.basis
	skull_speed = loose_skull.linear_velocity
	rolling = true
	motion_age = 0

func _stop_roll() -> void:
	if loose_skull:
		loose_skull.queue_free()
		loose_skull = null
	rolling = false
	skull_speed = Vector3.ZERO
	skull_basis = Basis.IDENTITY
	motion_age = 0

func _track_skull(delta: float) -> void:
	spots[0] = loose_skull.position
	skull_basis = loose_skull.basis
	skull_speed = loose_skull.linear_velocity
	if loose_skull.sleeping:
		# Send a reliable final pose even when the last moving packet was lost.
		loose_skull.queue_free()
		loose_skull = null
		rolling = false
		skull_speed = Vector3.ZERO
		broadcast()
	else:
		motion_age += delta
		if motion_age >= .075:
			motion_age = 0
			_skull_motion.rpc(revision,loose_skull.transform,skull_speed)

func release(id: int) -> void:
	for i in holders.size():
		if holders[i] != id: continue
		var p = players.get_node_or_null(str(id))
		if rules == "Oddball" and p:
			_drop_skull(p)
		else:
			var point: Vector3 = p.position if p else homes[i]
			var ray := PhysicsRayQueryParameters3D.create(point+Vector3.UP*.35,point+Vector3.DOWN*20,1)
			var hit := get_world_3d().direct_space_state.intersect_ray(ray)
			spots[i] = hit.position+Vector3.UP*.08 if hit else homes[i]
		holders[i] = 0
		returns[i] = 18.0
		possession = 0.0
		broadcast()
		_announce.rpc("ball_dropped" if rules == "Oddball" else "flag_dropped",id,i)

func tick(delta: float) -> void:
	if loose_skull:
		_track_skull(delta)
	for i in holders.size():
		if holders[i] != 0:
			var p = players.get_node_or_null(str(holders[i]))
			if not p or not p.alive:
				release(holders[i])
				continue
			if rules == "Oddball":
				possession += delta
				if possession >= 1:
					possession -= 1
					point_scored.emit(p.peer_id)
			elif p.position.distance_to(homes[p.team]) < 1.55 and holders[p.team] == 0 and spots[p.team] == homes[p.team]:
				_home(i)
				_announce.rpc("flag_captured",p.peer_id,i)
				point_scored.emit(p.peer_id)
			continue
		if returns[i] > 0:
			returns[i] -= delta
			if returns[i] <= 0 or spots[i].y < -3:
				_home(i)
				_announce.rpc("ball_returned" if rules == "Oddball" else "flag_returned",0,i)
		for p in players.get_children():
			if not p.is_in_group("arena_players"): continue
			if not p.alive or not _can_reach(p,spots[i]): continue
			if rules == "Capture the Flag" and p.team == i:
				if spots[i] != homes[i]:
					_home(i)
					_announce.rpc("flag_returned",p.peer_id,i)
				continue
			if rules == "Oddball": _stop_roll()
			holders[i] = p.peer_id
			returns[i] = 0
			possession = 0
			p.set_cloak(0)
			broadcast()
			_announce.rpc("ball_taken" if rules == "Oddball" else "flag_taken",p.peer_id,i)
			break

func _can_reach(p, item: Vector3) -> bool:
	if rules != "Oddball": return p.position.distance_to(item) <= 1.12
	var reach: Vector3 = p.position
	reach.y = clampf(item.y,reach.y,reach.y+p.body_shape.position.y*2)
	if reach.distance_to(item) > 1.12: return false
	var hand: Vector3 = p.position + Vector3.UP*p.body_shape.position.y
	var ray := PhysicsRayQueryParameters3D.create(hand,item,1)
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

func _home(i: int) -> void:
	if rules == "Oddball": _stop_roll()
	holders[i] = 0
	spots[i] = homes[i]
	returns[i] = 0
	broadcast()

func bot_goal(p) -> Vector3:
	if rules == "Oddball":
		if holders[0] == p.peer_id: return Vector3.INF
		var carrier = players.get_node_or_null(str(holders[0]))
		return carrier.position if carrier else spots[0]
	var enemy: int = 1-p.team
	if holders[enemy] == p.peer_id:
		if holders[p.team] == 0 and spots[p.team] != homes[p.team]: return spots[p.team]
		return homes[p.team] if holders[p.team] == 0 else players.get_node(str(holders[p.team])).position
	if holders[p.team] != 0:
		var thief = players.get_node_or_null(str(holders[p.team]))
		if thief: return thief.position
	if spots[p.team] != homes[p.team]: return spots[p.team]
	var friend = players.get_node_or_null(str(holders[enemy]))
	# One in three stays back and walks a slow circle around the flag.
	if absi(p.peer_id)%3 == 0 and players.get_child_count() > 3:
		var bearing: float = floorf(Time.get_ticks_msec()/7000.0)*2.4+p.peer_id
		return homes[p.team]+Vector3(sin(bearing),0,cos(bearing))*6.5
	return friend.position if friend else spots[enemy]

## Bots stop to fight unless they are carrying, chasing a carrier, or nearly there.
func bot_hurries(p, goal: Vector3) -> bool:
	if p.position.distance_to(goal) < 9.0 or p.peer_id in holders: return true
	return holders[0 if rules == "Oddball" else p.team] != 0

## What the local player should see marked on screen: [position, label, colour, is a skull].
func waypoints(me) -> Array:
	if rules == "Oddball":
		if holders[0] == me.peer_id: return []
		var carrier = players.get_node_or_null(str(holders[0])) if holders[0] != 0 else null
		if carrier: return [] if carrier.cloak_left > 0 else [[carrier.global_position+Vector3.UP*2.5,"CARRIER",Color("#ffac87"),true]]
		return [[markers[0].global_position+Vector3.UP*.9,"SKULL",Color("#f4d79a"),true]]
	if me.team < 0: return []
	var out := []
	var enemy: int = 1-me.team
	var home: Vector3 = homes[me.team]+Vector3.UP*3.1
	if holders[enemy] == me.peer_id:
		if holders[me.team] == 0 and spots[me.team] == homes[me.team]: return [[home,"CAPTURE",TEAM[me.team],false]]
	else:
		var friend = players.get_node_or_null(str(holders[enemy])) if holders[enemy] != 0 else null
		out.append([friend.global_position+Vector3.UP*3.5,"ESCORT",TEAM[enemy],false] if friend else [spots[enemy]+Vector3.UP*3.1,"TAKE",TEAM[enemy],false])
	if holders[me.team] != 0: out.append([home,"STOLEN",TEAM[me.team],false])
	elif spots[me.team] != homes[me.team]: out.append([spots[me.team]+Vector3.UP*3.1,"RETURN",TEAM[me.team],false])
	else: out.append([home,"DEFEND",TEAM[me.team],false])
	return out

func hud_text(game) -> String:
	var states := []
	for i in 2:
		states.append("TAKEN" if holders[i] != 0 else ("HOME" if spots[i] == homes[i] else "DROPPED"))
	return "RED  %d / 3  %s       BLUE  %d / 3  %s" % [game.team_scores[0],states[0],game.team_scores[1],states[1]]
