extends SceneTree
## godot --headless --fixed-fps 60 --path . --script res://tests/overgrowth.gd

const Ruin = preload("res://overgrowth/overgrowth.gd")
const Pilot = preload("res://player.gd")
const STEP := 1.0/60.0
var arena := Ruin.new()
var pilot := Pilot.new()
var failures: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func expect(condition: bool, message: String) -> void:
	if not condition: failures.append(message)

func place(at: Vector3, facing: Vector3) -> void:
	pilot._spawn(at,atan2(-facing.x,-facing.z))
	for tick in 3:
		await physics_frame
		pilot.simulate(STEP)

## Runs through the points in order with no jumping.
func walk(title: String, points: Array) -> void:
	await place(points[0]+Vector3.UP*.05,points[1]-points[0])
	for i in range(1,points.size()):
		var goal: Vector3 = points[i]
		var arrived := false
		for tick in 600:
			var to := goal-pilot.position
			if Vector2(to.x,to.z).length() < .35:
				arrived = absf(to.y) < .30
				break
			pilot.rotation.y = atan2(-to.x,-to.z)
			pilot.wish = Vector2.UP
			await physics_frame
			pilot.simulate(STEP)
		if not arrived:
			expect(false,"%s: stopped at %s on the way to %s" % [title,pilot.position,goal])
			return

func leap(from: Vector3, to: Vector3) -> void:
	var direction := ((to-from)*Vector3(1,0,1)).normalized()
	await place(from+Vector3.UP*.05,direction)
	var flight := (Pilot.JUMP_SPEED+sqrt(Pilot.JUMP_SPEED*Pilot.JUMP_SPEED-2*Pilot.GRAVITY*(to.y-from.y)))/Pilot.GRAVITY
	var pace := minf(1.0,Vector2(to.x-from.x,to.z-from.z).length()/(flight*Pilot.RUN))
	expect(Vector2(to.x-from.x,to.z-from.z).length() < flight*Pilot.RUN*.92,"Jump %s to %s leaves no margin" % [from,to])
	pilot.velocity = direction*Pilot.RUN*pace
	pilot.wish = Vector2.UP*pace
	pilot.jump_queued = true
	for tick in 130:
		await physics_frame
		pilot.simulate(STEP)
		if tick > 10 and pilot.is_on_floor(): break
	expect(absf(pilot.position.y-to.y) < .12 and Vector2(pilot.position.x-to.x,pilot.position.z-to.z).length() < 1.2,"Jump %s to %s landed at %s" % [from,to,pilot.position])

## One jump at a run, tucking the feet after `tuck` ticks. A negative `tuck` never crouches.
func hop(from: Vector3, to: Vector3, tuck: int) -> void:
	pilot.flags = 0
	await place(from+Vector3.UP*.03,to-from)
	for tick in 12:
		await physics_frame
		pilot.simulate(STEP)
	pilot.velocity = ((to-from)*Vector3(1,0,1)).normalized()*Pilot.RUN
	pilot.wish = Vector2.UP
	pilot.jump_queued = true
	for tick in 200:
		if tick == tuck: pilot.flags = Pilot.S_CROUCH
		await physics_frame
		pilot.simulate(STEP)
		if tick > 5 and pilot.is_on_floor(): break
	pilot.flags = 0
	pilot.wish = Vector2.ZERO

## The west yard's tall block is a skilled way up to the Rootway balcony: every climb but the cap takes a crouch jump.
func check_block_climb() -> void:
	var turned := Basis(Vector3.UP,.3)
	var block := Vector3(-28.6,0,-7.4)
	var ground := block+turned*Vector3(2.6,0,-.6)
	var top := block+turned*Vector3(0,2.8,-.6)
	var cap := block+turned*Vector3(-.3,3.2,1.3)
	var balcony := Vector3(-32.4,6,-2.4)
	for climb: Array in [["block",ground,top],["balcony",cap,balcony]]:
		for tuck in [6,24,42]:
			await hop(climb[1],climb[2],tuck)
			expect(absf(pilot.position.y-climb[2].y) < .1,"Crouch jump at tick %d to the %s ended at %s" % [tuck,climb[0],pilot.position])
		await hop(climb[1],climb[2],-1)
		expect(pilot.position.y < climb[2].y-.5,"A plain jump reaches the %s" % climb[0])
	# The cap itself is an ordinary jump.
	pilot.flags = 0
	await place(top+Vector3.UP*.03,cap-top)
	pilot.jump_queued = true
	pilot.wish = Vector2.UP*.25
	for tick in 100:
		await physics_frame
		pilot.simulate(STEP)
		if tick > 5 and pilot.is_on_floor(): break
	expect(absf(pilot.position.y-cap.y) < .1,"Jump onto the cap ended at %s" % pilot.position)
	pilot.wish = Vector2.ZERO

func ray(a: Vector3, b: Vector3, mask := 1) -> Dictionary:
	return arena.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a,b,mask))

func check_lifts() -> void:
	for jet in arena.jets:
		await place(jet.at+Vector3.UP*.04,Vector3.FORWARD)
		arena.transit_locks.clear()
		arena.transit_tick([pilot],0)
		var peak := 0.0
		pilot.wish = Vector2.ZERO
		for tick in 130:
			await physics_frame
			pilot.simulate(STEP)
			peak = maxf(peak,pilot.position.y-jet.at.y)
		expect(absf(pilot.position.y-jet.at.y-arena.L1) < .1 and peak < 7.6,"Lift at %s ended at %s" % [jet.at,pilot.position])

func check_spawns() -> void:
	var body := CapsuleShape3D.new()
	body.radius = .5
	body.height = 1.9
	for i in arena.spawns.size():
		var spot := arena.spawns[i]
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = body
		query.transform.origin = spot.origin+Vector3.UP*1.02
		query.collision_mask = 5
		expect(arena.get_world_3d().direct_space_state.intersect_shape(query,1).is_empty(),"Spawn %d is cramped at %s" % [i,spot.origin])
		expect(not ray(spot.origin+Vector3.UP,spot.origin-Vector3.UP*.3).is_empty(),"Spawn %d has no floor" % i)
		var eye := spot.origin+Vector3.UP*1.7
		expect(ray(eye,eye-spot.basis.z*3.0).is_empty(),"Spawn %d faces a wall" % i)
		for j in i:
			if spot.origin.distance_to(arena.spawns[j].origin) < 16: expect(not ray(eye,arena.spawns[j].origin+Vector3.UP*1.3).is_empty(),"Neighbouring spawns %d and %d can see each other" % [i,j])
	# From the sniper's gallery hardly any spawn may be exposed.
	for perch: Vector3 in [Vector3(-22,13.7,-20.8),Vector3(-27.5,13.7,-20.8),Vector3(-21.4,13.7,-26.4),Vector3(-38.6,13.7,-15.2)]:
		var seen := []
		for i in arena.spawns.size():
			if ray(perch,arena.spawns[i].origin+Vector3.UP*1.5).is_empty(): seen.append(i)
		expect(seen.size() <= 1,"Spawns %s visible from the perch at %s" % [seen,perch])
	# Teams start on opposite sides, and nobody comes back next to an enemy.
	pilot.alive = false
	for i in 16:
		expect(arena.spawn_transform(0,i).origin.x < 0,"Red started in the east")
		expect(arena.spawn_transform(1,i).origin.x > 0,"Blue started in the west")
	pilot.alive = true
	pilot.team = -1
	for i in arena.spawns.size():
		pilot.position = arena.spawns[i].origin
		var start: Transform3D = arena.spawn_transform(-1,i)
		expect(start.origin.distance_to(pilot.position) > 22,"Spawned %.1f m from an enemy" % start.origin.distance_to(pilot.position))
		expect(not ray(pilot.position+Vector3.UP*1.6,start.origin+Vector3.UP*1.3).is_empty(),"Spawned in sight of an enemy")

func check_bounds() -> void:
	for level in [1.0,8.4,13.6,18.0,30.0,60.0]:
		for i in 144:
			var out := Vector3(sin(TAU*i/144),0,cos(TAU*i/144))
			expect(not ray(Vector3(0,level,0)+out*12,Vector3(0,level,0)+out*95,5).is_empty(),"Gap in the boundary at height %.1f, bearing %d" % [level,i*5/2])

func check_items() -> void:
	for key: String in arena.pickup_nodes:
		var item: Node3D = arena.pickup_nodes[key]
		var floor_hit := ray(item.position,item.position-Vector3.UP*1.4)
		expect(not floor_hit.is_empty(),"%s floats" % key)
		var reachable := false
		for i in 8:
			var stand := item.position+Vector3(sin(TAU*i/8),0,cos(TAU*i/8))*1.1
			if ray(stand+Vector3.UP*.5,item.position).is_empty() and not ray(stand,stand-Vector3.UP*1.4).is_empty(): reachable = true
		expect(reachable,"%s cannot be reached" % key)

func check_bot_routes() -> void:
	var brain := preload("res://bots.gd").new()
	brain.arena = arena
	pilot.add_child(brain)
	brain.set_physics_process(false)
	NavigationServer3D.map_force_update(brain.navigation_map)
	var deadline := Time.get_ticks_msec()+15000
	while not NavigationServer3D.map_get_closest_point_owner(brain.navigation_map,Vector3.ZERO).is_valid():
		if Time.get_ticks_msec() >= deadline:
			expect(false,"Bot navigation mesh did not finish baking")
			return
		await physics_frame
	for goal in arena.patrol_points:
		for i in arena.spawns.size():
			var route := NavigationServer3D.map_get_path(brain.navigation_map,arena.spawns[i].origin,goal,true,3)
			if route.is_empty() or route[-1].distance_to(goal) > 1.1:
				expect(false,"Unreachable bot destination %s from spawn %d" % [goal,i])

func run() -> void:
	root.add_child(arena)
	pilot.peer_id = -1
	root.add_child(pilot)
	pilot.set_physics_process(false)
	await physics_frame
	expect(arena.spawns.size() == 28 and arena.pickup_nodes.size() == 26,"Wrong spawn or item count")
	var routes := {
		"Lower Sunspire ramp": [Vector3(-38.4,0,-10),Vector3(-38.8,0,-17.6),Vector3(-39.7,6,-30.6),Vector3(-30,6,-33.4),Vector3(-16,6,-34.6)],
		"Upper Sunspire ramp": [Vector3(-22,6,-17.9),Vector3(-24,6,-17.9),Vector3(-36.4,12,-17.9),Vector3(-37,12,-22)],
		"Archive ramp": [Vector3(21.8,0,-33),Vector3(26.8,0,-34.6),Vector3(40,6,-34.6),Vector3(40,6,-28.6),Vector3(38.8,6,-21),Vector3(38,6,-10)],
		"Root ramp": [Vector3(-24.6,0,12),Vector3(-24.6,0,16),Vector3(-23,0,18.2),Vector3(-23,6,31),Vector3(-18,6,32.4)],
		"Heart ramp": [Vector3(0,0,26),Vector3(0,0,21.6),Vector3(0,6,8.6)],
		"Obelisk": [Vector3(-23,0,1.3),Vector3(-21.4,0,1.2),Vector3(-9,6,.35)],
		"Sunspire bridge": [Vector3(-21.4,6,-16),Vector3(-6.4,6,-4.8),Vector3(0,6,4.6)],
		"Archive bridge": [Vector3(21.4,6,-16),Vector3(6.4,6,-4.8)],
		"Log bridge": [Vector3(-21.4,6,16),Vector3(-6.4,6,4.8)],
		"Processional below": [Vector3(-23,0,-33),Vector3(-13,0,-31.6),Vector3(-6,0,-31.6),Vector3(5,0,-32),Vector3(8,0,-34.8),Vector3(13,0,-34.8),Vector3(23,0,-33)],
		"Processional above": [Vector3(-22,6,-32),Vector3(-13,6,-34.8),Vector3(-8.3,6,-34.6),Vector3(-6,6,-31.8),Vector3(12,6,-31.8),Vector3(22,6,-32)],
		"Conduit below": [Vector3(38,0,-17),Vector3(36.2,0,-5),Vector3(36.2,0,4),Vector3(38,0,18)],
		"Conduit above": [Vector3(38,6,-17),Vector3(36.4,6,-7),Vector3(39.4,6,3),Vector3(39.6,6,9),Vector3(38,6,18)],
		"Sluice below": [Vector3(23,0,33),Vector3(12,0,31.6),Vector3(5,0,32),Vector3(-6,0,35),Vector3(-12,0,35),Vector3(-23,0,32)],
		"Rootway below": [Vector3(-37.4,0,18),Vector3(-36.4,0,5),Vector3(-36.6,0,-2),Vector3(-39.4,0,-5),Vector3(-38,0,-17)],
		"Rootway above": [Vector3(-38,6,-17),Vector3(-35.8,6,-4),Vector3(-35.8,6,3),Vector3(-38,6,18)],
		"Chamber through": [Vector3(0,0,-14),Vector3(0,0,-3),Vector3(8,0,0),Vector3(13,0,0)],
		"Archive door": [Vector3(16,0,-21.8),Vector3(27,0,-21.8),Vector3(27.6,0,-24.4),Vector3(34.5,0,-24.4),Vector3(34.5,0,-29)],
		"Cistern door": [Vector3(16.6,0,21.4),Vector3(23,0,21.4),Vector3(27.5,0,18.4),Vector3(27.5,0,12)],
		"Cistern gallery": [Vector3(38,6,13),Vector3(38.6,6,18),Vector3(41,6,26),Vector3(38.6,6,33),Vector3(34.4,6,36),Vector3(28,6,36),Vector3(23,6,33),Vector3(17,6,34)],
	}
	for title: String in routes: await walk(title,routes[title])
	for link in arena.travel_links:
		if link.kind == "jump": await leap(link.from,link.to)
	await check_block_climb()
	await check_lifts()
	check_spawns()
	check_bounds()
	check_items()
	await check_bot_routes()
	for failure in failures: printerr(failure)
	print("Overgrowth traversal and spawns: ",failures.size()," failures")
	quit(int(not failures.is_empty()))
