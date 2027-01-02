extends Node

# Runs only on the host. The parent Player handles collision, weapon timing, damage,
# presentation and replication exactly as it does for a connected client.
const Player = preload("res://player.gd")
const Roads = preload("res://vehicles/roads.gd")
const BotRider = preload("res://vehicles/bot_rider.gd")
const DIFFICULTIES: Array = preload("res://match_options.gd").BOT_DIFFICULTIES
# Insane is the original tuning. Lower levels react later, track a strafing target
# with a lag (so movement beats their aim), wobble more, turn slower and pause between bursts.
#   reaction: seconds before firing on a newly spotted target
#   lag: seconds the aim point trails the target
#   wobble: multiplier on aim sway; extra fast jitter is added above 1
#   turn: yaw and pitch turn rates, radians per second
#   pause: extra seconds held off the trigger after each shot
const PROFILES := {
	"Easy":   {"reaction": Vector2(0.80, 1.30), "lag": 0.10, "wobble": 2.0, "turn": Vector2(2.2, 1.7), "pause": Vector2(0.20, 0.50)},
	"Normal": {"reaction": Vector2(0.55, 0.95), "lag": 0.065, "wobble": 1.6, "turn": Vector2(2.7, 2.1), "pause": Vector2(0.05, 0.25)},
	"Heroic": {"reaction": Vector2(0.42, 0.75), "lag": 0.035, "wobble": 1.3, "turn": Vector2(3.2, 2.4), "pause": Vector2(0.00, 0.10)},
	"Insane": {"reaction": Vector2(0.32, 0.62), "lag": 0.00, "wobble": 1.0, "turn": Vector2(3.6, 2.7), "pause": Vector2(0.00, 0.00)},
}

var arena: Node3D
var actor: Player
var target: Player
var navigation_map: RID
var rng := RandomNumberGenerator.new()
var route := PackedVector3Array()
var waypoint := 0
var scan_in := 0.0
var replan_in := 0.0
var reaction := 0.0
var memory := 0.0
var last_seen := Vector3.ZERO
var patrol_goal := Vector3.ZERO
var patrol_left := 0.0
var strafe_side := 1
var progress_check := 0.0
var progress_origin := Vector3.ZERO
var sway := 0.0
var waiting_for_spawn := true
var link_goal := Vector3.INF
var link_entry := Vector3.INF
var link_kind := ""
var link_time := 0.0
var difficulty := "Insane"
var profile: Dictionary = PROFILES.Insane
var aim_point := Vector3.INF
var hold_fire := 0.0
var last_ammo := -1
# Chosen anew each life: whether a bot with both draws its sword up close, or only when the shotgun is empty.
var likes_sword := true
var grenade_in := 0.0
## On maps with vehicles: getting in, driving and manning the guns.
var rider: BotRider

func _ready() -> void:
	actor = get_parent()
	set_difficulty(difficulty)
	process_physics_priority = -5
	rng.seed = absi(actor.peer_id) * 1439 + 7171
	sway = rng.randf_range(0, TAU)
	navigation_map = arena.get_world_3d().navigation_map
	if not arena.has_node("BotNavigation"):
		_bake_routes()
	add_to_group("bot_brains")
	if arena.has_node("Vehicles"): rider = BotRider.new(self)

func _bake_routes() -> void:
	var mesh := NavigationMesh.new()
	mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	mesh.geometry_collision_mask = 1
	mesh.agent_height = 2.0
	mesh.cell_height = .125
	mesh.cell_size = arena.nav_cell
	mesh.agent_max_climb = .375
	mesh.edge_max_error = .6
	mesh.agent_radius = .375
	mesh.filter_walkable_low_height_spans = true
	arena.tune_bake(mesh)
	var source := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(mesh, source, arena)
	NavigationServer3D.bake_from_source_geometry_data(mesh, source)
	var region := NavigationRegion3D.new()
	region.name = "BotNavigation"
	region.navigation_mesh = mesh
	arena.add_child(region)
	if not arena.vehicle_spots.is_empty(): Roads.bake(arena,source)

func _physics_process(delta: float) -> void:
	actor.flags = 0
	actor.wish = Vector2.ZERO
	if not actor.alive or not actor.controls_enabled:
		waiting_for_spawn = true
		if rider:
			rider.forget()
			rider.rest = 0.0
		return
	if waiting_for_spawn:
		waiting_for_spawn = false
		likes_sword = rng.randf() < 0.5
		grenade_in = rng.randf_range(1.0, 4.0)
		target = null
		memory = 0.0
		scan_in = 0.0
		replan_in = 0.0
		patrol_left = 0.0
		progress_check = 0.7
		progress_origin = actor.global_position
		route.clear()
		link_time = 0
		aim_point = Vector3.INF
		hold_fire = 0.0
		last_ammo = -1

	sway += delta
	scan_in -= delta
	memory -= delta
	replan_in -= delta
	patrol_left -= delta
	if not is_instance_valid(target) or not target.alive:
		target = null
	if scan_in <= 0.0:
		scan_in = rng.randf_range(0.14, 0.23)
		_scan()
	reaction = maxf(0, reaction - delta)
	hold_fire = maxf(0, hold_fire - delta)
	grenade_in = maxf(0, grenade_in - delta)
	link_time = maxf(0,link_time-delta)
	if actor.ride:
		_ride(delta)
		actor.input_age = 0.0
		return
	if rider: rider.walk(delta)
	if actor.ride: return
	if replan_in <= 0.0 and link_time <= 0 and NavigationServer3D.map_get_iteration_id(navigation_map) > 0:
		_plan()
	var move_direction := _follow_route()
	var look_direction := move_direction
	_track(delta)
	if is_instance_valid(target):
		look_direction = (aim_point - actor.eye()).normalized()
	if look_direction.length_squared() > 0.001:
		_look(look_direction, delta)
	if is_instance_valid(target) and reaction <= 0:
		_attack()
	if move_direction.length_squared() > 0.001:
		progress_check -= delta
		if progress_check <= 0.0:
			# A shallow ramp lip or another pilot can impede a valid route.
			if actor.is_on_floor() and actor.global_position.distance_squared_to(progress_origin) < 0.12:
				actor.perform_action("jump")
			progress_check = 0.7
			progress_origin = actor.global_position
		var relative: Vector3 = actor.global_basis.inverse() * move_direction
		actor.wish = Vector2(relative.x, relative.z)
	actor.input_age = 0.0

func _track(delta: float) -> void:
	if not is_instance_valid(target):
		aim_point = Vector3.INF
		return
	var aim_position: Vector3 = target.chest()
	var lag: float = profile.lag
	if lag <= 0.0 or not aim_point.is_finite():
		aim_point = aim_position
	else:
		# The aim trails a moving target, so strafing pulls the shots off.
		aim_point = aim_point.lerp(aim_position, 1.0 - exp(-delta / lag))

func _ride(delta: float) -> void:
	route.clear()
	replan_in = 0.0
	_track(delta)
	if rider: rider.ride(delta)

func _scan() -> void:
	var selected: Player
	# From behind mounted guns they look over the vehicle and a good way further.
	var mounted: bool = actor.ride != null and not actor.hands_free()
	var from: Vector3 = actor.ride.pivot(actor.seat,actor.ride.global_transform) if mounted else actor.eye()
	var best_distance := BotRider.SIGHT if mounted else 64.0
	for other in get_tree().get_nodes_in_group("arena_players"):
		if not actor.enemy(other) or other.cloak_left > 0:
			continue
		var center: Vector3 = other.chest()
		var distance: float = from.distance_to(center)
		if other == target:
			distance *= 0.80
		if distance >= best_distance:
			continue
		# Someone behind the plates of a vehicle is there to be shot at all the same.
		var seen = actor.ray(from, center, actor.own_bodies()).get("collider")
		if seen == other or (seen != null and seen == other.ride):
			best_distance = distance
			selected = other
	if selected != target:
		reaction = rng.randf_range(profile.reaction.x, profile.reaction.y)
		replan_in = 0
	target = selected
	if is_instance_valid(target):
		last_seen = target.global_position
		memory = 3.5

func _plan() -> void:
	replan_in = rng.randf_range(0.8, 1.4)
	var position: Vector3 = actor.global_position
	var goal: Vector3
	var objective_goal := Vector3.INF
	var objective = arena.get_node_or_null("Objectives")
	if objective:
		objective_goal = objective.bot_goal(actor)
		if is_instance_valid(target) and objective_goal.is_finite() and position.distance_to(target.position) < 16.0 and not objective.bot_hurries(actor,objective_goal):
			objective_goal = Vector3.INF
	var game = arena.get_parent()
	if game.has_method("_take"): game._take(actor.peer_id)
	if objective_goal.is_finite():
		goal = objective_goal
	elif is_instance_valid(target):
		var toward := last_seen - position
		toward.y = 0
		var distance := toward.length()
		var direction := toward.normalized()
		if actor.weapon == "sword" or actor.inventory.all(func(id): return actor.rounds_left(id) == 0):
			goal = last_seen
		elif _brawler():
			goal = last_seen - direction * 3.0
		elif actor.weapon == "shotgun" and distance > 8.0:
			goal = last_seen - direction * 5.0
		elif distance > (Player.Repeater.REACH-2.0 if actor.weapon=="repeater" else 15.0):
			goal = last_seen - direction * 8.0
		else:
			if rng.randf() < 0.55:
				strafe_side *= -1
			var sideways := direction.cross(Vector3.UP) * strafe_side
			goal = position + sideways * 3.0
			if distance < 5.0:
				goal -= direction * 2.5
	elif memory > 0.0 and position.distance_squared_to(last_seen) > 2.0:
		goal = last_seen
	else:
		if patrol_left <= 0.0 or position.distance_squared_to(patrol_goal) < 3.0:
			var patrol: Array = arena.patrol_points
			patrol_goal = patrol[rng.randi_range(0, patrol.size() - 1)]
			patrol_left = rng.randf_range(15.0, 27.0)
		goal = patrol_goal
	if rider and not (is_instance_valid(target) and position.distance_to(target.position) < 26.0):
		var seat: Vector3 = rider.hail(objective_goal if objective_goal.is_finite() else patrol_goal if goal == patrol_goal else goal)
		if seat.is_finite(): goal = seat
	elif rider: rider.forget()
	route = NavigationServer3D.map_get_path(navigation_map, position, goal, true, 3)
	waypoint = 1

func _follow_route() -> Vector3:
	if actor.cannon_flight:
		# Hold the arc, and only steer when something has pushed the landing off its mark.
		if link_time <= 0 or link_kind != "cannon": return Vector3.ZERO
		var left := link_goal-actor.position
		var miss := left-actor.velocity*_landing_time(actor.velocity.y,left.y)
		miss.y = 0
		return miss.limit_length(1.0) if miss.length() > .5 else Vector3.ZERO
	if link_time > 0:
		var to_exit := link_goal-actor.position
		var flat := Vector3(to_exit.x,0,to_exit.z)
		if link_kind == "jump" and not actor.is_on_floor():
			# Aim to reach the landing pad on descent, including the narrow stepping stones.
			var flight := _landing_time(actor.velocity.y,to_exit.y)
			return (flat/(maxf(flight,.1)*Player.RUN)).limit_length(1.0)
		if flat.length() > .35 or absf(to_exit.y) > .45:
			var steering := to_exit
			if (link_kind == "gate" and to_exit.length() > 5) or (link_kind == "lift" and actor.jet_time <= 0 and actor.position.y < link_goal.y-.5) \
					or (link_kind == "cannon" and flat.length() > 12):
				steering = link_entry-actor.position
			return Vector3(steering.x,0,steering.z).normalized()
		link_time = 0
		replan_in = 0
		return Vector3.ZERO
	while waypoint < route.size():
		for link in arena.travel_links:
			if actor.position.distance_to(link.from) > .83: continue
			if link.kind == "jump" and not actor.is_on_floor(): continue
			var next := mini(waypoint+1,route.size()-1)
			if route[waypoint].distance_to(link.to) > .85 and route[next].distance_to(link.to) > .85: continue
			link_goal = link.to
			link_kind = link.kind
			link_entry = link.from
			link_time = 1.75 if link.kind == "lift" else 1.35
			if link.kind == "cannon": link_time = link.seconds+1.0
			if link.kind == "jump":
				link_time = _landing_time(Player.JUMP_SPEED,link_goal.y-actor.position.y) + .30
				actor.perform_action("jump")
			var toward: Vector3 = link.to-actor.position
			if link.kind in ["gate","lift","cannon"]: toward = link.from-actor.position
			return Vector3(toward.x,0,toward.z).normalized()
		var to_waypoint: Vector3 = route[waypoint] - actor.global_position
		to_waypoint.y = 0
		if to_waypoint.length_squared() > 0.16:
			return to_waypoint.normalized()
		waypoint += 1
	return Vector3.ZERO

func _landing_time(rise_speed: float, height_change: float) -> float:
	return (rise_speed + sqrt(maxf(0.0,rise_speed*rise_speed-2.0*Player.GRAVITY*height_change))) / Player.GRAVITY

func _look(direction: Vector3, delta: float) -> void:
	var yaw := atan2(-direction.x, -direction.z)
	var pitch := asin(clampf(direction.y, -1, 1))
	if is_instance_valid(target):
		# Each opponent tracks with a small, continuous error. A moving target
		# can dodge a burst and long range shots don't get perfect accuracy.
		var wobble: float = profile.wobble
		var jitter := wobble - 1.0
		yaw += wobble * 0.017 * sin(sway * 2.1) + jitter * 0.009 * sin(sway * 6.3 + 1.7)
		pitch += wobble * 0.012 * cos(sway * 1.8) + jitter * 0.007 * sin(sway * 5.1 + 0.4)
	actor.rotation.y = rotate_toward(actor.rotation.y, yaw, profile.turn.x * delta)
	actor.pitch = move_toward(actor.pitch, pitch, profile.turn.y * delta)

func set_difficulty(level: String) -> void:
	difficulty = level if PROFILES.has(level) else "Insane"
	profile = PROFILES[difficulty]

## A shotgun and a sword are both for close quarters, so whoever has the two closes in.
func _brawler() -> bool:
	return actor.inventory.has("shotgun") and actor.inventory.has("sword")

## With a sniper and a shotgun to choose from, the distance decides. The gap between the two limits stops dithering.
func _pick_gun(distance: float) -> void:
	if _brawler():
		var near: bool = distance < 5.0 and (likes_sword or actor.ammo.shotgun == 0)
		var pick := "sword" if near or actor.rounds_left("shotgun") == 0 else ("shotgun" if distance > 8.0 else actor.weapon)
		if actor.weapon != pick: actor.perform_action("swap_weapon")
		return
	if actor.inventory.has("rocket") and actor.inventory.has("sword"):
		# A rocket at arm's length hurts its owner too.
		var choice := "sword" if distance < 4.0 or actor.rounds_left("rocket") == 0 else ("rocket" if distance > 7.0 else actor.weapon)
		if actor.weapon != choice: actor.perform_action("swap_weapon")
		return
	if not (actor.inventory.has("sniper") and actor.inventory.has("shotgun")): return
	var wanted := "shotgun" if distance < 9.0 else ("sniper" if distance > 13.0 else actor.weapon)
	if actor.weapon in ["sniper","shotgun"] and actor.weapon != wanted and actor.rounds_left(wanted) > 0:
		actor.perform_action("swap_weapon")

## Where everyone spawns with stickies, bots throw their grenades too. At these distances a throw straight
## at someone lands on or near them.
func _lob(distance: float) -> void:
	if actor.loadout.stickies == 0 or grenade_in > 0 or distance < 6.0 or distance > 17.0: return
	grenade_in = rng.randf_range(2.5, 6.0)
	if rng.randf() < 0.5: actor.perform_action("switch_grenade")
	actor.perform_action("grenade")

func _attack() -> void:
	_pick_gun(actor.global_position.distance_to(target.global_position))
	# Lower difficulties let go of the trigger for a moment after each shot.
	var rounds: int = actor.ammo[actor.weapon]
	if last_ammo >= 0 and rounds < last_ammo and actor.burst_left == 0:
		var pause: Vector2 = profile.pause
		# Automatic weapons are fired in short bursts rather than paused every round.
		var automatic: bool = actor.weapon in ["smg", "repeater"]
		if pause.y > 0.0 and (not automatic or rng.randf() < 0.15):
			hold_fire = rng.randf_range(pause.x, pause.y)
	last_ammo = rounds
	var center: Vector3 = target.chest()
	var toward: Vector3 = center - actor.eye()
	var forward := -Basis.from_euler(Vector3(actor.pitch, actor.rotation.y, 0)).z
	if toward.normalized().dot(forward) < 0.996:
		return
	_lob(toward.length())
	if actor.weapon=="repeater" and toward.length() > Player.Repeater.REACH:
		return
	# Past this a blast barely scratches, so the shells are saved for closer in.
	if actor.weapon=="shotgun" and actor.ammo.shotgun > 0 and toward.length() > 12.0:
		return
	if actor.weapon=="sword" and toward.length() > 9.0:
		return
	if actor.weapon != "sword" and toward.length_squared() < 8.4 and actor.melee_rest <= 0 and hold_fire <= 0.0:
		actor.perform_action("melee")
		hold_fire = rng.randf_range(profile.pause.x, profile.pause.y)
	elif actor.weapon == "flag":
		return
	elif not _brawler() and actor.ammo[actor.weapon] == 0 and actor.reserve[actor.weapon] == 0:
		var other: String = actor.inventory[1] if actor.weapon == actor.inventory[0] else actor.inventory[0]
		if other == "sword" or actor.rounds_left(other) > 0:
			actor.perform_action("swap_weapon")
	elif hold_fire <= 0.0:
		if actor.weapon in Player.LOADS_SINGLY and (actor.reload_left > 0 or actor.lower_left > 0):
			# One press to stop loading once there is a round to fire, and another to fire it.
			actor.perform_action("fire")
		elif actor.weapon in Player.SEMI_AUTO:
			# Pressed again for every shot, once the gun is ready. It goes off this tick, after the view has turned.
			if actor.cooldown <= 0.000001 and actor.reload_left <= 0: actor.fire_queued = true
		else:
			actor.flags |= actor.S_SHOOT
