extends Node3D

signal point_scored(peer_id: int)
signal objective_event(kind: String, actor_id: int, team: int)
const Models = preload("res://player/models.gd")
const Skull = preload("res://shrines/oddball_skull.gd")
const BALL_HOME := Vector3(3,Skull.RADIUS,0)
const BASES := [Vector3(20,2.08,-20),Vector3(-20,2.08,20)]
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
	homes = [BALL_HOME] if rules == "Oddball" else BASES.duplicate()
	for i in homes.size():
		var mark := Skull.new() if rules == "Oddball" else Node3D.new()
		add_child(mark)
		markers.append(mark)
		if rules != "Oddball":
			var tint := Color("#c4553a") if i == 0 else Color("#5a86bd")
			Models.box(mark,Vector3.UP*.78,Vector3(.045,1.56,.045),Color("#c9b580"))
			Models.box(mark,Vector3(.285,1.30,0),Vector3(.56,.38,.035),tint,true)
	reset_state()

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
			mark.position = carrier.position+Vector3(0,1.25,.28) if carrier else spots[i]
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
		if rules == "Oddball": _announce.rpc("ball_dropped",id,-1)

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
				point_scored.emit(p.peer_id)
			continue
		if returns[i] > 0:
			returns[i] -= delta
			if returns[i] <= 0 or spots[i].y < -3:
				_home(i)
				if rules == "Oddball": _announce.rpc("ball_returned",0,-1)
		for p in players.get_children():
			if not p.is_in_group("arena_players"): continue
			if not p.alive or not _can_reach(p,spots[i]): continue
			if rules == "Capture the Flag" and p.team == i:
				if spots[i] != homes[i]:
					_home(i)
				continue
			if rules == "Oddball": _stop_roll()
			holders[i] = p.peer_id
			returns[i] = 0
			possession = 0
			p.set_cloak(0)
			broadcast()
			if rules == "Oddball": _announce.rpc("ball_taken",p.peer_id,-1)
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
	return friend.position if friend else spots[enemy]

func hud_text(game) -> String:
	var states := []
	for i in 2:
		states.append("TAKEN" if holders[i] != 0 else ("HOME" if spots[i] == homes[i] else "DROPPED"))
	return "RED  %d / 3  %s       BLUE  %d / 3  %s" % [game.team_scores[0],states[0],game.team_scores[1],states[1]]
