extends SceneTree
## godot --headless --fixed-fps 60 --path . --script res://tests/four_shrines.gd

const Temple = preload("res://four_shrines.gd")
const Pilot = preload("res://player.gd")
const STEP := 1.0/60.0
var arena := Temple.new()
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

func ray(a: Vector3, b: Vector3, mask := 1) -> Dictionary:
	return arena.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a,b,mask))

func check_lift(q: int) -> void:
	var pad: Vector3 = arena.lifts[q]
	await place(pad+Vector3.UP*.04,Vector3.FORWARD)
	arena.transit_locks.clear()
	arena.transit_tick([pilot],0)
	pilot.wish = Vector2.ZERO
	for tick in 130:
		await physics_frame
		pilot.simulate(STEP)
	expect(absf(pilot.position.y-arena.L1) < .1,"Lift %d ended at %s" % [q,pilot.position])

func check_gate(q: int) -> void:
	await place(arena.gates[q]+Vector3.UP*.05,Vector3.FORWARD)
	arena.transit_locks.clear()
	arena.transit_tick([pilot],1000)
	var partner := arena.gates[(q+2)%4]
	var out := partner-partner.normalized()*1.9
	expect(pilot.position.distance_to(out) < .08,"Wrong gate exit")
	arena.transit_tick([pilot],2500)
	expect(pilot.position.distance_to(out) < .08,"The gate pulled its user straight back")
	pilot.position = partner
	arena.transit_locks[pilot.peer_id] = 3000
	arena.transit_tick([pilot],2600)
	expect(pilot.position.distance_to(partner) < .1,"Gate allowed immediate re-entry")
	arena.transit_tick([pilot],3010)
	expect(pilot.position.distance_to(arena.gates[q]) < 2.0,"Gate stayed locked")

func check_occupied_gate() -> void:
	var occupant := Pilot.new()
	occupant.peer_id = -2
	root.add_child(occupant)
	occupant.set_physics_process(false)
	var gate := arena.gates[2]
	occupant._spawn(gate-gate.normalized()*1.9,0)
	await place(arena.gates[0]+Vector3.UP*.05,Vector3.FORWARD)
	arena.transit_locks.clear()
	arena.transit_tick([pilot,occupant],1000)
	expect(not occupant.alive and occupant.death_cause == "gate","Occupied exit failed to telefrag")
	occupant.free()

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
	# The heavy rifle's terrace and the Deck may not look onto more than a few spawns.
	for perch: Vector3 in [Vector3(-31.6,7.7,-31.6),Vector3(-20,7.7,-20),Vector3(7,7.7,-6),Vector3(-7,7.7,6)]:
		var seen := []
		for i in arena.spawns.size():
			if ray(perch,arena.spawns[i].origin+Vector3.UP*1.5).is_empty(): seen.append(i)
		expect(seen.size() <= 2,"Spawns %s visible from the perch at %s" % [seen,perch])
	# Teams start on opposite sides, and nobody comes back next to an enemy.
	pilot.alive = false
	for i in 16:
		for team in 2:
			var at: Vector3 = arena.spawn_transform(team,i).origin
			expect(at.distance_to(arena.flag_homes[team]) < at.distance_to(arena.flag_homes[1-team]),"Team %d started on the wrong side" % team)
	pilot.alive = true
	pilot.team = -1
	for i in arena.spawns.size():
		pilot.position = arena.spawns[i].origin
		var start: Transform3D = arena.spawn_transform(-1,i)
		expect(start.origin.distance_to(pilot.position) > 22,"Spawned %.1f m from an enemy" % start.origin.distance_to(pilot.position))
		expect(not ray(pilot.position+Vector3.UP*1.6,start.origin+Vector3.UP*1.3).is_empty(),"Spawned in sight of an enemy")

func check_bounds() -> void:
	for level in [1.0,8.4,13.0,18.5,30.0,60.0]:
		for i in 144:
			var out := Vector3(sin(TAU*i/144),0,cos(TAU*i/144))
			expect(not ray(Vector3(0,level,0)+out*13.5,Vector3(0,level,0)+out*95,5).is_empty(),"Gap in the boundary at height %.1f, bearing %d" % [level,i*5/2])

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

## Every box must have a twin a quarter turn away, or one side would have an advantage.
func check_symmetry() -> void:
	var solids: Array[AABB] = []
	for collider: CollisionShape3D in arena.get_node("TempleStone").get_children():
		if not collider.shape is BoxShape3D: continue
		var pos := collider.position
		# The passage through the spire is the one exception.
		if Vector2(pos.x,pos.z).length() < 2.0 and pos.y > 6: continue
		var local_size: Vector3 = collider.shape.size
		var size := collider.basis.x.abs()*local_size.x+collider.basis.y.abs()*local_size.y+collider.basis.z.abs()*local_size.z
		solids.append(AABB(pos,size))
	for solid in solids:
		var at := arena.turn(solid.position,1)
		var size := Vector3(solid.size.z,solid.size.y,solid.size.x)
		expect(solids.any(func(other: AABB): return other.position.distance_to(at) < .03 and other.size.distance_to(size) < .05),"Asymmetric solid at %s" % solid.position)

## Nobody may guard both flags from one place: anywhere that sees both must be far from at least one.
func check_flags() -> void:
	for xi in range(-47,48):
		for zi in range(-47,48):
			for level: float in [0.0,6.0]:
				var eye := Vector3(xi,level+1.7,zi)
				if maxf(eye.distance_to(arena.flag_homes[0]),eye.distance_to(arena.flag_homes[1])) > 40.0: continue
				if ray(eye,eye-Vector3.UP*2.2).is_empty(): continue
				var seen := 0
				for home in arena.flag_homes:
					if ray(eye,home+Vector3.UP*1.4).is_empty(): seen += 1
				expect(seen < 2,"Both flags visible from %s" % eye)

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
	var goals := arena.patrol_points.duplicate()
	goals.append_array(arena.flag_homes)
	goals.append(arena.skull_home)
	for goal in goals:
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
	expect(arena.spawns.size() == 24 and arena.pickup_nodes.size() == 43,"Wrong spawn or item count")
	expect(get_nodes_in_group("shrine_turrets").is_empty(),"A turret survived")
	var routes := {
		"Causeway ramp": [Vector3(26,0,17.5),Vector3(23.5,0,14.6),Vector3(23.5,6,1.0),Vector3(14,6,.6),Vector3(8,6,1.5)],
		"Cloister ramp": [Vector3(25.4,0,-9),Vector3(28,0,-9),Vector3(41.6,6,-9)],
		"Causeway": [Vector3(44,6,1),Vector3(12,6,1),Vector3(4,6,3.6)],
		"Footbridge": [Vector3(43.6,6,-26.5),Vector3(33,6,-26.5),Vector3(32,6,-21.6),Vector3(21,6,-21.6)],
		"Through the shrine": [Vector3(16,0,-26.5),Vector3(21,0,-26.5),Vector3(26.5,0,-26.5),Vector3(31.8,0,-28),Vector3(35,0,-30),Vector3(36.8,0,-34),Vector3(44,0,-34.4)],
		"Second door": [Vector3(26.5,0,-16),Vector3(26.5,0,-24),Vector3(28.4,0,-31.8),Vector3(30,0,-36.6)],
		"Lower Cloister": [Vector3(44,0,-44),Vector3(45.4,0,-30),Vector3(45,0,-18),Vector3(41.6,0,-9.6),Vector3(44,0,-4),Vector3(43.4,0,18),Vector3(43.4,0,24),Vector3(45.4,0,34),Vector3(45,0,44)],
		"Upper Cloister": [Vector3(44,6,-44),Vector3(43.4,6,-28),Vector3(43.2,6,-14),Vector3(42.4,6,-5),Vector3(45.6,6,8),Vector3(43,6,20),Vector3(42.8,6,34),Vector3(44,6,44)],
		"Under the Deck": [Vector3(16,0,3),Vector3(4.6,0,1.6),Vector3(3.4,0,-3.4),Vector3(-1.6,0,-4.6)],
		"Lane": [Vector3(36.8,0,-14),Vector3(36.8,0,-34)],
	}
	for q in 4:
		for title: String in routes: await walk("%s, quarter %d" % [title,q],routes[title].map(func(p: Vector3): return arena.turn(p,q)))
		await check_lift(q)
		await check_gate(q)
	await walk("Through the spire",[Vector3(0,6,5),Vector3(0,6,-5)])
	for link in arena.travel_links:
		if link.kind == "jump": await leap(link.from,link.to)
	await check_occupied_gate()
	check_spawns()
	check_bounds()
	check_items()
	check_symmetry()
	check_flags()
	await check_bot_routes()
	for failure in failures: printerr(failure)
	print("Four Shrines traversal and fairness: ",failures.size()," failures")
	quit(int(not failures.is_empty()))
