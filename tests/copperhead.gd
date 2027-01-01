extends SceneTree
## godot --headless --fixed-fps 60 --path . --script res://tests/copperhead.gd

const Canyon = preload("res://canyon/canyon.gd")
const Ground = preload("res://canyon/terrain.gd")
const Pilot = preload("res://player.gd")
const STEP := 1.0/60.0
var arena := Canyon.new()
var pilot := Pilot.new()
var failures: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func expect(condition: bool, message: String) -> void:
	if not condition: failures.append(message)

func ray(a: Vector3, b: Vector3, mask := 1) -> Dictionary:
	# Just off whole metres, where a line can slip between two triangles of the ground.
	a += Vector3(.013,0,.007)
	b += Vector3(.013,0,.007)
	return arena.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a,b,mask))

## Runs through the points in order with no jumping, in the west or, with `half` 1, in the east.
func walk(title: String, half: int, points: Array) -> void:
	var path := points.map(func(at: Array): return Canyon.turn(Canyon._spot(at),half*2))
	pilot._spawn(path[0]+Vector3.UP*.08,0)
	for i in range(1,path.size()):
		var goal: Vector3 = path[i]
		var arrived := false
		for tick in 900:
			var to := goal-pilot.position
			if Vector2(to.x,to.z).length() < .5:
				arrived = absf(to.y) < .45
				break
			pilot.rotation.y = atan2(-to.x,-to.z)
			pilot.wish = Vector2.UP
			await physics_frame
			pilot.simulate(STEP)
		if not arrived:
			expect(false,"%s, half %d: stopped at %s on the way to %s" % [title,half,pilot.position,goal])
			return

## Both halves of the ground are the same, and the collision matches what the map was laid out on.
func check_ground() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	for i in 400:
		var x := rng.randf_range(-120,120)
		var z := rng.randf_range(-60,60)
		expect(absf(Ground.height(x,z)-Ground.height(-x,-z)) < .01 or Ground.depth(x,z) < 0,"The halves differ at %.1f, %.1f" % [x,z])
		if Ground.depth(x,z) < 1: continue
		var space := arena.get_world_3d().direct_space_state
		var query := PhysicsRayQueryParameters3D.create(Vector3(x,60,z),Vector3(x,-5,z),1)
		var hit := space.intersect_ray(query)
		expect(not hit.is_empty() and hit.position.y > Ground.ground(x,z)-.02,"No ground at %.1f, %.1f" % [x,z])

## The walls are too steep to climb anywhere, and something stops whoever flies over them.
func check_bounds() -> void:
	for i in 720:
		var out := Vector3(sin(TAU*i/720),0,cos(TAU*i/720))
		var steep := 0.0
		var from := 0.0
		var reach := 20.0
		while reach < 200 and Ground.depth(out.x*reach,out.z*reach) > -14:
			if Ground.depth(out.x*reach,out.z*reach) < 3:
				var gone := Ground.ground(out.x*(reach+.5),out.z*(reach+.5))-Ground.ground(out.x*reach,out.z*reach)
				# The longest unbroken steep climb on the way out.
				from = from+gone if gone > .5 else 0.0
				steep = maxf(steep,from)
			reach += .5
		# More than the best crouch jump.
		expect(steep > 3.4,"The wall at bearing %.1f could be climbed: %.1f m" % [i*.5,steep])
	for level in [18.0,24.0,50.0,70.0]:
		for i in 72:
			var out := Vector3(sin(TAU*i/72),0,cos(TAU*i/72))
			expect(not ray(Vector3(0,level,0)+out*12,Vector3(0,level,0)+out*190,5).is_empty(),"Gap in the boundary at height %.0f, bearing %d" % [level,i*5])

func check_spawns() -> void:
	var body := CapsuleShape3D.new()
	body.radius = .5
	body.height = 1.9
	for i in arena.spawns.size():
		var spot := arena.spawns[i]
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = body
		query.transform.origin = spot.origin+Vector3.UP*1.1
		query.collision_mask = 5
		expect(arena.get_world_3d().direct_space_state.intersect_shape(query,1).is_empty(),"Spawn %d is cramped at %s" % [i,spot.origin])
		expect(not ray(spot.origin+Vector3.UP,spot.origin-Vector3.UP*.3).is_empty(),"Spawn %d has no floor" % i)
		var eye := spot.origin+Vector3.UP*1.7
		expect(ray(eye,eye-spot.basis.z*3.0).is_empty(),"Spawn %d faces a wall" % i)
	# Nobody is shot from the other side as they appear.
	for perch: Vector3 in [Canyon.BASE+Vector3(6,6.7,0),Ground.on(-32,-53)+Vector3.UP*1.7]:
		for i in arena.spawns.size():
			if arena.spawns[i].origin.x > 0: expect(not ray(perch,arena.spawns[i].origin+Vector3.UP*1.5).is_empty() or perch.distance_to(arena.spawns[i].origin) > 120,"Spawn %d is in sight of %s" % [i,perch])
	pilot.alive = false
	for i in 16:
		expect(arena.spawn_transform(0,i).origin.x < 0,"Red started in the east")
		expect(arena.spawn_transform(1,i).origin.x > 0,"Blue started in the west")
	pilot.alive = true

func check_items() -> void:
	for key: String in arena.pickup_nodes:
		var item: Node3D = arena.pickup_nodes[key]
		expect(not ray(item.position,item.position-Vector3.UP*1.4).is_empty(),"%s floats" % key)
		var reachable := false
		for i in 8:
			var stand := item.position+Vector3(sin(TAU*i/8),0,cos(TAU*i/8))*1.1
			if ray(stand+Vector3.UP*.5,item.position).is_empty() and not ray(stand+Vector3.UP*.5,stand-Vector3.UP*1.6).is_empty(): reachable = true
		expect(reachable,"%s cannot be reached" % key)
	for home in arena.flag_homes: expect(not ray(home+Vector3.UP,home-Vector3.UP*.1).is_empty(),"A flag floats")

func check_bot_routes() -> void:
	var brain := preload("res://bots.gd").new()
	brain.arena = arena
	var before := Time.get_ticks_msec()
	pilot.add_child(brain)
	print("Navigation baked in %d ms" % (Time.get_ticks_msec()-before))
	print("Polygons: %d" % arena.get_node("BotNavigation").navigation_mesh.get_polygon_count())
	brain.set_physics_process(false)
	NavigationServer3D.map_force_update(brain.navigation_map)
	var deadline := Time.get_ticks_msec()+15000
	while not NavigationServer3D.map_get_closest_point_owner(brain.navigation_map,Vector3.ZERO).is_valid():
		if Time.get_ticks_msec() >= deadline:
			expect(false,"Bot navigation mesh did not finish baking")
			return
		await physics_frame
	var goals: Array = arena.patrol_points.duplicate()
	for hill: Array in arena.hills: goals.append(hill[0])
	for goal: Vector3 in goals+arena.flag_homes:
		for i in arena.spawns.size():
			var route := NavigationServer3D.map_get_path(brain.navigation_map,arena.spawns[i].origin,goal,true,3)
			if route.is_empty() or route[-1].distance_to(goal) > 1.1:
				expect(false,"Unreachable bot destination %s from spawn %d, ends at %s" % [goal,i,route[-1] if not route.is_empty() else "nothing"])
				break

func run() -> void:
	root.add_child(arena)
	pilot.peer_id = -1
	root.add_child(pilot)
	pilot.set_physics_process(false)
	await physics_frame
	await physics_frame
	expect(arena.spawns.size() == 28 and arena.pickup_nodes.size() == 27,"Wrong spawn or item count")
	check_ground()
	check_bounds()
	check_spawns()
	check_items()
	var ledge := func(x: float) -> Array: return [x,Ground.bend(x)-45.0]
	var slot := func(x: float) -> Array: return [x,Ground.bend(x)+41.0]
	for half in 2:
		await walk("Front door to flag",half,[[-78,-6],[-83,-6],[-90,-6,0],[-90,-11,0],[-97,-11,0],[-98,-6,0]])
		await walk("Side door",half,[[-100,8],[-100,3,0],[-99,-4,0]])
		for s: int in [-1,1]: await walk("Roof ramp",half,[[-80,-6+s*11.7],[-98.5,-6+s*11.7,5],[-101.5,-6+s*10.5,5],[-101.5,-6+s*7.5,5],[-95,-6+s*6.5,5]])
		await walk("Ledge",half,[ledge.call(-84.0),ledge.call(-62.0),ledge.call(-40.0),ledge.call(-16.0),ledge.call(8.0)])
		await walk("Slot",half,[slot.call(-72.0),slot.call(-60.0),slot.call(-46.0),slot.call(-30.0),slot.call(-10.0)])
	await walk("Base to base",0,[[-78,-6],[-60,-17],[-30,-22],[0,-7],[0,0],[6,8],[30,22],[60,17],[78,6]])
	await check_bot_routes()
	for failure in failures: printerr(failure)
	print("Copperhead ground, routes and spawns: ",failures.size()," failures")
	quit(int(not failures.is_empty()))
