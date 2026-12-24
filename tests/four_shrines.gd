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
	if not condition:
		failures.append(message)

func place(at: Vector3, facing: Vector3) -> void:
	pilot._spawn(at,atan2(-facing.x,-facing.z))
	for tick in 3:
		await physics_frame
		pilot.simulate(STEP)

func cross(q: int, start: Vector3, finish: Vector3, jump: bool) -> void:
	var goal := arena.turn(finish,q)
	var direction := ((goal-arena.turn(start,q))*Vector3(1,0,1)).normalized()
	await place(arena.turn(start,q),direction)
	pilot.wish = Vector2.UP
	if jump:
		pilot.velocity = direction*Pilot.RUN
		pilot.jump_queued = true
	for frame in 160:
		await physics_frame
		pilot.simulate(STEP)
		var local := arena.turn(pilot.position,-q)
		var arrived := pilot.position.distance_to(goal)<(.95 if jump else .45)
		if jump and finish.y == 3:
			arrived = Vector2(local.x,local.z).length() <= 8.0
		if jump and finish.z > 16.5:
			arrived = local.x>16.5 and local.x<23.5 and local.z>16.5 and local.z<23.5
		if arrived and pilot.is_on_floor() and absf(pilot.position.y-goal.y)<.13:
			if not jump or frame>20: return
		if (goal-pilot.position).dot(direction)<.02:
			pilot.wish = Vector2.ZERO
	expect(false,"Quadrant %d: %s to %s ended at %s" % [q,start,finish,pilot.position])

func check_transit(q: int) -> void:
	await place(arena.lifts[q]+Vector3.UP*.04,Vector3.FORWARD)
	arena.transit_locks.clear()
	arena.transit_tick([pilot],0)
	var peak := pilot.position.y
	for tick in 92:
		await physics_frame
		pilot.simulate(STEP)
		peak = maxf(peak,pilot.position.y)
	expect(absf(pilot.position.y-4.5)<.1 and peak>5.35 and peak<5.8,"Lift %d missed the ledge" % q)
	await place(arena.gates[q]+Vector3.UP*.05,Vector3.FORWARD)
	arena.transit_locks.clear()
	arena.transit_tick([pilot],1000)
	var partner := arena.gates[(q+2)%4]
	expect(pilot.position.distance_to(partner-partner.normalized()*1.5)<.08,"Wrong gate exit")
	pilot.position = partner
	arena.transit_tick([pilot],1600)
	expect(pilot.position.distance_to(partner)<.1,"Gate allowed immediate re-entry")
	arena.transit_tick([pilot],2010)
	expect(pilot.position.distance_to(arena.gates[q])<1.6,"Gate stayed locked")

func check_occupied_gate() -> void:
	var occupant := Pilot.new()
	occupant.peer_id = -2
	root.add_child(occupant)
	occupant.set_physics_process(false)
	var gate := arena.gates[2]
	occupant._spawn(gate-gate.normalized()*1.5,0)
	await place(arena.gates[0]+Vector3.UP*.05,Vector3.FORWARD)
	arena.transit_locks.clear()
	arena.transit_tick([pilot,occupant],1000)
	expect(not occupant.alive and occupant.death_cause == "gate","Occupied exit failed to telefrag")
	occupant.queue_free()

func ray(a: Vector3,b: Vector3) -> Dictionary:
	return arena.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a,b,1))

func check_visibility() -> void:
	for turret in arena.turrets:
		for spawn in arena.spawns:
			for height in [.40,1.05,1.65]:
				expect(not ray(turret.position,spawn.origin+Vector3.UP*height).is_empty(),"Exposed spawn at %s" % spawn.origin)
	# Test the floors, decks, cover and ledges on a half-metre grid.
	for xi in range(-59,60):
		for zi in range(-59,60):
			for layer in [1.5,3.45,6.0,11.2]:
				var upper := Vector3(xi*.5,layer,zi*.5)
				var floor_hit := ray(upper,Vector3(upper.x,-.2,upper.z))
				if floor_hit.is_empty(): continue
				var eye: Vector3 = floor_hit.position+Vector3.UP*1.69
				var probe := PhysicsPointQueryParameters3D.new()
				probe.position = eye
				probe.collision_mask = 1
				if not arena.get_world_3d().direct_space_state.intersect_point(probe,1).is_empty(): continue
				var visible := 0
				for q in 4:
					if ray(eye,arena.turn(Vector3(20,3.25,-20),q)).is_empty():
						visible += 1
				expect(visible<=2,"Three flag stands visible from %s" % eye)

func check_ground_loop() -> void:
	await place(Vector3(2.72,.06,0),Vector3.FORWARD)
	for i in range(1,25):
		var angle := TAU*i/24.0
		var target := Vector3(2.72*cos(angle),0,-2.72*sin(angle))
		var arrived := false
		for tick in 40:
			await physics_frame
			var delta := target-pilot.position
			if Vector2(delta.x,delta.z).length()<.20:
				arrived = true
				break
			pilot.rotation.y = atan2(-delta.x,-delta.z)
			pilot.wish = Vector2.UP
			pilot.simulate(STEP)
		expect(arrived and absf(pilot.position.y)<.1,"Ground circuit blocked")

func solid_key(pos: Vector3,size: Vector3) -> String:
	return "%s/%s" % [Vector3i((pos*100).round()),Vector3i((size*100).round())]

func check_symmetry() -> void:
	var solids := {}
	var expected: Array[String] = []
	for collider: CollisionShape3D in arena.get_node("TempleStone").get_children():
		if not collider.shape is BoxShape3D: continue
		var pos := collider.position
		if Vector2(pos.x,pos.z).length()<1.6 and absf(pos.y-4.14)<.02: continue
		var local_size: Vector3 = collider.shape.size
		var size := collider.basis.x.abs()*local_size.x + collider.basis.y.abs()*local_size.y + collider.basis.z.abs()*local_size.z
		solids[solid_key(pos,size)] = true
		expected.append(solid_key(arena.turn(pos,1),Vector3(size.z,size.y,size.x)))
	for key in expected: expect(solids.has(key),"Asymmetric solid "+key)

func check_bot_routes() -> void:
	var brain := preload("res://bots.gd").new()
	brain.arena = arena
	pilot.add_child(brain)
	brain.set_physics_process(false)
	NavigationServer3D.map_force_update(brain.navigation_map)
	var deadline := Time.get_ticks_msec()+10000
	while not NavigationServer3D.map_get_closest_point_owner(brain.navigation_map,Vector3.ZERO).is_valid():
		if Time.get_ticks_msec() >= deadline:
			expect(false,"Bot navigation mesh did not finish baking")
			return
		await physics_frame
	var goals := arena.patrol_points.duplicate()
	goals.append(Vector3(3,0,0))
	for spawn in arena.spawns:
		for goal in goals:
			var route := NavigationServer3D.map_get_path(brain.navigation_map,spawn.origin,goal,true,3)
			expect(not route.is_empty() and route[-1].distance_to(goal)<1.1,"Unreachable bot destination %s from %s" % [goal,spawn.origin])

func run() -> void:
	root.add_child(arena)
	pilot.peer_id = -1
	root.add_child(pilot)
	pilot.set_physics_process(false)
	await physics_frame
	expect(arena.spawns.size()==16 and arena.pickup_nodes.size()==29,"Wrong spawn or item count")
	for q in 4:
		await cross(q,Vector3(17,.04,-9.36),Vector3(17,2,-2.9),false)
		await cross(q,Vector3(13.52,.04,-13.52),Vector3(17.86,2,-17.86),false)
		await cross(q,Vector3(11.25,2.05,0),Vector3(7,3,0),true)
		await cross(q,Vector3(20,2.05,1.35),Vector3(20,2,9.75),true)
		await cross(q,Vector3(20,2.05,13.12),Vector3(21.55,2,18.86),true)
		await cross(q,Vector3(28,.05,-24),Vector3(28,0,-14),false)
		await check_transit(q)
	await check_occupied_gate()
	await check_ground_loop()
	check_visibility()
	check_symmetry()
	await check_bot_routes()
	for failure in failures: printerr(failure)
	print("Four Shrines traversal and visibility: ",failures.size()," failures")
	quit(int(not failures.is_empty()))
