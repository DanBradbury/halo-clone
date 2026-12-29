extends SceneTree
## godot --headless --fixed-fps 60 --path . --script res://tests/slipstream.gd

const Matches = preload("res://match_options.gd")
const STEP := 1.0/60.0
var arena := TestStation.new()
var pilot := preload("res://player.gd").new()
var failures: Array[String] = []

# The headless renderer cannot read back MultiMesh transforms. Keep the source boxes.
class TestStation extends "res://slipstream.gd":
	var boxes: Dictionary

	func _flush_geometry() -> void:
		boxes = _batches.duplicate()
		super()

func _initialize() -> void:
	run.call_deferred()

func expect(ok: bool, message: String) -> void:
	if not ok: failures.append(message)

func clear(a: Vector3, b: Vector3) -> bool:
	var space := arena.get_world_3d().direct_space_state
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(a,b,1)).is_empty()

func place(at: Vector3) -> void:
	pilot._spawn(at+Vector3.UP*.05,0)
	pilot.wish = Vector2.ZERO
	for tick in 4:
		await physics_frame
		pilot.simulate(STEP)

func walk(path: Array) -> void:
	await place(path[0])
	for goal: Vector3 in path.slice(1):
		for tick in 360:
			var to := goal-pilot.position
			if Vector2(to.x,to.z).length() < .3: break
			pilot.rotation.y = atan2(-to.x,-to.z)
			pilot.wish = Vector2.UP
			await physics_frame
			pilot.simulate(STEP)
		if pilot.position.distance_to(goal) > .5:
			expect(false,"Stopped at %s on the way to %s" % [pilot.position,goal])
			return

func traversal() -> void:
	# Walk from each spawn hall to the rockets via the roofed gallery.
	for s: int in [-1,1]:
		var mirror := Vector3(s,1,s)
		var gallery := [Vector3(35,6,5),Vector3(34,6,-4.3),Vector3(21,6,-4.3),
			Vector3(15,6,-7.7),Vector3(12,6,-4.4),Vector3(8,6,-4.4),
			Vector3(7,6,-8),Vector3(3,6,-8),Vector3(3,6,-5.7),
			Vector3(1.9,6,0),Vector3(0,6,3.5*s)]
		await walk(gallery.map(func(p): return p*mirror))
		await walk([Vector3(8,6,5.5)*mirror,Vector3(32,12,5.5)*mirror])
		await walk([Vector3(34,6,5.5)*mirror,Vector3(7,0,5.5)*mirror,
			Vector3(7,0,-6)*mirror])
	# The long loops climb from Service in the south and Intake in the north.
	await walk([Vector3(-34,6,10),Vector3(-34,0,41),Vector3(-22,0,41),
		Vector3(-20,0,35),Vector3(-5.5,0,35),Vector3(-5.5,6,8)])
	await walk([Vector3(6,0,38),Vector3(6,0,6),Vector3(0,0,6),Vector3(0,0,12)])
	await walk([Vector3(-6.5,0,6),Vector3(-6.5,0,-12)])
	await walk([Vector3(0,6,-9),Vector3(0,6,-27),Vector3(11,6,-27),
		Vector3(12,6,-33),Vector3(23,6,-33),Vector3(23,6,-26),Vector3(23,12,0),Vector3(31,12,0)])
	await walk([Vector3(23,12,0),Vector3(23,6,-27),Vector3(32,6,-27),
		Vector3(32,6,-21),Vector3(44,6,-21),Vector3(44,6,-12)])
	expect(arena.jets.size() == 4,"Missing lift")
	for jet in arena.jets:
		await place(jet.at)
		arena.transit_locks.clear()
		arena.transit_tick([pilot],0)
		for tick in 120:
			await physics_frame
			pilot.simulate(STEP)
		expect(pilot.is_on_floor() and absf(pilot.position.y-jet.at.y-6) < .1,
			"Lift from %s ended at %s" % [jet.at,pilot.position])
	# Step off the open end of the sniper bridge.
	await place(Vector3(0,6,-11.5))
	pilot.wish = Vector2.RIGHT
	for tick in 190:
		await physics_frame
		pilot.simulate(STEP)
	pilot._physics_process(STEP)
	expect(not pilot.alive and pilot.death_cause == "fall","Stepping off the bridge did not kill the pilot")

# Check vertical faces of axis-aligned boxes. Only faces looking the same way
# can fight for pixels. Ignore bevels and narrow joints between adjacent parts.
func wall_faces() -> void:
	var planes := {}
	for batch: String in arena.boxes:
		var paint := batch.trim_suffix("_detail")
		for tr: Transform3D in arena.boxes[batch]:
			var box := tr * AABB(-Vector3.ONE*.5,Vector3.ONE)
			if not is_equal_approx(box.get_volume(),absf(tr.basis.determinant())): continue
			for axis: int in [0,2]:
				var across := 2-axis
				var face := Rect2(box.position[across],box.position.y,box.size[across],box.size.y)
				for side: int in [-1,1]:
					var offset := tr.origin[axis]+side*box.size[axis]*.5
					var key := Vector3i(axis,side,roundi(offset*1000))
					var others: Array = planes.get_or_add(key,[])
					for other in others:
						if other.paint == paint: continue
						var overlap := face.intersection(other.face)
						expect(minf(overlap.size.x,overlap.size.y) < .15,
							"Coplanar %s and %s walls at %s" % [paint,other.paint,tr.origin])
					others.append({"paint":paint,"face":face})

func sightlines() -> void:
	var west := Vector3(-29,13.7,-5.5)
	var east := Vector3(29,13.7,5.5)
	expect(clear(west,east),"The towers cannot contest each other")
	for perch: Vector3 in [west,east,Vector3(-19,13.7,-15),Vector3(23,13.7,0)]:
		for kind in ["sniper_0","rocket_0","shotgun_0"]:
			var pos: Vector3 = arena.pickup_nodes[kind].position
			expect(not clear(perch,pos+Vector3.UP*.85),"%s exposed to %s" % [kind,perch])
		for spawn in arena.spawns:
			expect(not clear(perch,spawn.origin+Vector3.UP*1.4),"Spawn %s exposed to %s" % [spawn.origin,perch])
		for s: int in [-1,1]:
			for x in [13,19,25]:
				var approach := Vector3(x*s,7.6,-6*s)
				expect(not clear(perch,approach),"Gallery %s exposed to %s" % [approach,perch])
	for s: int in [-1,1]:
		expect(not clear(Vector3(26*s,7.6,-6*s),Vector3(9*s,7.6,-6*s)),"Straight sightline down gallery")

	for item: Node3D in arena.pickup_nodes.values():
		expect(not clear(item.position,item.position-Vector3.UP),item.name+" has no floor")
	var capsule := CapsuleShape3D.new()
	capsule.height = 1.9
	capsule.radius = .5
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = capsule
	query.collision_mask = 1
	var space := arena.get_world_3d().direct_space_state
	for i in arena.spawns.size():
		var spawn := arena.spawns[i]
		query.transform.origin = spawn.origin+Vector3.UP
		expect(space.intersect_shape(query,1).is_empty(),"Spawn %d is cramped" % i)
		expect(not clear(spawn.origin+Vector3.UP,spawn.origin-Vector3.UP*.2),"No floor at spawn %d" % i)
		var eye := spawn.origin+Vector3.UP*1.6
		expect(clear(eye,eye-spawn.basis.z*3),"Spawn %d faces a wall" % i)
		expect(arena.spawn_transform(0,i).origin.x < -28 and arena.spawn_transform(1,i).origin.x > 28,"Wrong opening side")

func bot_paths() -> void:
	var brain := preload("res://bots.gd").new()
	brain.arena = arena
	pilot.add_child(brain)
	brain.set_physics_process(false)
	var map := brain.navigation_map
	# Routes come up on another thread, which fixed-FPS runs would outpace, so this waits in real time.
	# Until this map's own are in, bots have nowhere to go and lookups give the world origin.
	var routes_until := Time.get_ticks_msec()+15000
	while NavigationServer3D.map_get_closest_point_owner(map,Vector3.ZERO) != arena.get_node("BotNavigation").get_rid():
		if Time.get_ticks_msec() >= routes_until:
			expect(false,"bot routes never came up")
			return
		await physics_frame
	for spawn in arena.spawns:
		for goal in arena.patrol_points:
			var path := NavigationServer3D.map_get_path(map,spawn.origin,goal,true,3)
			expect(not path.is_empty() and path[0].distance_to(spawn.origin) < 1 and path[-1].distance_to(goal) < 1,
				"No route from %s to %s" % [spawn.origin,goal])

func run() -> void:
	for size in Matches.SIZES:
		expect(Matches.valid(Matches.SLIPSTREAM,"Death Match",size) == (size <= 8),"Wrong lobby size")
	root.add_child(arena)
	pilot.peer_id = -1
	root.add_child(pilot)
	pilot.set_physics_process(false)
	await physics_frame
	wall_faces()
	await traversal()
	sightlines()
	await bot_paths()
	for failure in failures: printerr(failure)
	print("Slipstream traversal, sightlines and navigation: ",failures.size()," failures")
	quit(int(not failures.is_empty()))
