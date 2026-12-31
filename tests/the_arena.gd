extends SceneTree
## godot --headless --fixed-fps 60 --path . --script res://tests/the_arena.gd

const Matches = preload("res://match_options.gd")
const Pilot = preload("res://player.gd")
const STEP := 1.0/60.0
var arena := TestArena.new()
var pilot := Pilot.new()
var failures: Array[String] = []

# The headless renderer cannot read back MultiMesh transforms. Keep the source boxes.
class TestArena extends "res://the_arena.gd":
	var boxes: Dictionary

	func _flush_geometry() -> void:
		boxes = _batches.duplicate()
		super()

## Stands on a spawn point, as far as the choice of the next one is concerned.
class Extra extends Node3D:
	var alive := true
	var team := 0

func _initialize() -> void:
	run.call_deferred()

func expect(ok: bool, message: String) -> void:
	if not ok: failures.append(message)

func ray(a: Vector3, b: Vector3, mask := 1) -> Dictionary:
	return arena.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a,b,mask))

func clear(a: Vector3, b: Vector3) -> bool:
	return ray(a,b).is_empty()

func place(at: Vector3, facing := Vector3.FORWARD) -> void:
	pilot._spawn(at+Vector3.UP*.05,atan2(-facing.x,-facing.z))
	pilot.wish = Vector2.ZERO
	for tick in 4:
		await physics_frame
		pilot.simulate(STEP)

## Runs through the points in order with no jumping.
func walk(title: String, points: Array) -> void:
	await place(points[0])
	for goal: Vector3 in points.slice(1):
		for tick in 600:
			var to := goal-pilot.position
			if Vector2(to.x,to.z).length() < .3: break
			pilot.rotation.y = atan2(-to.x,-to.z)
			pilot.wish = Vector2.UP
			await physics_frame
			pilot.simulate(STEP)
		if pilot.position.distance_to(goal) > .5:
			expect(false,"%s: stopped at %s on the way to %s" % [title,pilot.position,goal])
			return

func leap(from: Vector3, to: Vector3) -> void:
	var flat := (to-from)*Vector3(1,0,1)
	await place(from,flat)
	var flight := (Pilot.JUMP_SPEED+sqrt(Pilot.JUMP_SPEED*Pilot.JUMP_SPEED-2*Pilot.GRAVITY*(to.y-from.y)))/Pilot.GRAVITY
	expect(flat.length() < flight*Pilot.RUN*.92,"Jump %s to %s leaves no margin" % [from,to])
	var pace := minf(1.0,flat.length()/(flight*Pilot.RUN))
	pilot.velocity = flat.normalized()*Pilot.RUN*pace
	pilot.wish = Vector2.UP*pace
	pilot.jump_queued = true
	for tick in 160:
		await physics_frame
		pilot.simulate(STEP)
		if tick > 10 and pilot.is_on_floor(): break
	expect(absf(pilot.position.y-to.y) < .12 and ((pilot.position-to)*Vector3(1,0,1)).length() < 1.2,"Jump %s to %s landed at %s" % [from,to,pilot.position])

func traversal() -> void:
	var routes := {
		"Court to the Core": [Vector3(24,0,2.6),Vector3(14.5,0,0),Vector3(5,3,0),Vector3(0,3,2.6),Vector3(0,3,16.5)],
		"Around the Core": [Vector3(6.6,0,-9.6),Vector3(6.2,0,-5.8),Vector3(14.4,0,-3),Vector3(14.6,0,3),Vector3(9,0,5.6),Vector3(0,0,8.6),Vector3(-9,0,5.6)],
		"Court to the terrace": [Vector3(23,0,9),Vector3(23,0,12),Vector3(13,3,12),Vector3(12,3,15.4),Vector3(2,3,15.4)],
		"Terrace to the base": [Vector3(12,3,16.4),Vector3(19.4,3,17.6),Vector3(28.6,6,16.5),Vector3(29.6,6,5.2)],
		"Upper deck": [Vector3(30,6,10),Vector3(29,6,0),Vector3(29,6,-10.6),Vector3(23.6,6,-11.6),Vector3(23.6,6,-21),Vector3(17,6,-21),Vector3(11,6,-23.4),Vector3(4,6,-24),Vector3(4,6,-17),Vector3(0,6,-14)],
		"Stairs": [Vector3(35,0,-8),Vector3(33.4,0,-12),Vector3(32.4,0,-14.8),Vector3(37.2,0,-14.6),Vector3(37.2,3,-26.6),Vector3(33.6,3,-27.2),Vector3(24,6,-27.2),Vector3(23.6,6,-21)],
		"Lower north": [Vector3(32.4,0,-15.6),Vector3(29.4,0,-19),Vector3(24,0,-19),Vector3(24,0,-26.4),Vector3(17,0,-26.4),Vector3(6,0,-26.2),Vector3(0,0,-24.4),Vector3(-6,0,-26.2)],
		"Hall doors": [Vector3(17.5,0,-20),Vector3(17.5,0,-13),Vector3(8.6,0,-13),Vector3(7.7,0,-19),Vector3(0,0,-18.6)],
		"Under the walk": [Vector3(23.8,0,-5),Vector3(23.8,0,-19)],
		"Base doors": [Vector3(24,0,-5),Vector3(25,0,-8.6),Vector3(30,0,-8.6),Vector3(30.8,0,-5.6),Vector3(35,0,-4.6),Vector3(35,0,4.6),Vector3(30.8,0,5.6),Vector3(24.6,0,6)],
		"Base to the Forge": [Vector3(35,0,8),Vector3(33.6,0,12),Vector3(32.6,0,18),Vector3(30.6,0,22.4),Vector3(26.4,0,25.9),Vector3(19,0,25.9),Vector3(15.4,0,27),Vector3(5,-3,27),Vector3(-5,-3,27),Vector3(-15.4,0,27)],
		"Forge ledge": [Vector3(18.6,0,22),Vector3(12,0,21.8),Vector3(8,0,21.8)],
		"Forge door": [Vector3(0,3,16.5),Vector3(0,3,21.4),Vector3(5.6,3,21.4)],
	}
	for side: int in [-1,1]:
		for title: String in routes: await walk("%s, side %d" % [title,side],routes[title].map(func(p: Vector3): return p*Vector3(side,1,1)))
	expect(arena.jets.size() == 6,"Wrong number of lifts")
	for jet in arena.jets:
		await place(jet.at)
		arena.transit_locks.clear()
		arena.transit_tick([pilot],0)
		for tick in 130:
			await physics_frame
			pilot.simulate(STEP)
		expect(pilot.is_on_floor() and absf(pilot.position.y-jet.at.y-arena.L1) < .1,"Lift from %s ended at %s" % [jet.at,pilot.position])
	for link in arena.travel_links:
		if link.kind == "jump": await leap(link.from,link.to)

## The west has to be the exact mirror of the east.
func mirrored() -> void:
	var points := func(collider: CollisionShape3D) -> Array:
		if collider.shape is ConvexPolygonShape3D: return Array(collider.shape.points)
		var half: Vector3 = collider.shape.size*.5
		return range(8).map(func(i): return half*Vector3(1 if i&1 else -1,1 if i&2 else -1,1 if i&4 else -1))
	var solids := []
	for collider: CollisionShape3D in arena.get_node("Platform").get_children():
		var box := AABB()
		for p: Vector3 in points.call(collider):
			var at: Vector3 = collider.transform*p
			box = AABB(at,Vector3.ZERO) if box == AABB() else box.expand(at)
		solids.append(box)
	for solid: AABB in solids:
		var twin := AABB(Vector3(-solid.end.x,solid.position.y,solid.position.z),solid.size)
		expect(solids.any(func(other: AABB): return other.position.distance_to(twin.position) < .02 and other.size.distance_to(twin.size) < .02),"No twin for the solid at %s" % solid.get_center())
	for spot: Dictionary in arena.armory():
		expect(arena.armory().any(func(other): return other.kind == spot.kind and other.seconds == spot.seconds and other.at.distance_to(spot.at*Vector3(-1,1,1)) < .01),"No twin for %s" % spot.key)

# Only faces looking the same way can fight for pixels. Ignore bevels and narrow joints between adjacent parts.
func wall_faces() -> void:
	var planes := {}
	for batch: String in arena.boxes:
		var paint := batch.trim_suffix("_detail")
		for tr: Transform3D in arena.boxes[batch]:
			var box := tr*AABB(-Vector3.ONE*.5,Vector3.ONE)
			if not is_equal_approx(box.get_volume(),absf(tr.basis.determinant())): continue
			for axis in 3:
				var u := (axis+1)%3
				var v := (axis+2)%3
				var face := Rect2(box.position[u],box.position[v],box.size[u],box.size[v])
				for side: int in [-1,1]:
					# Undersides, the tops of the roofs and what meets a floor slab from below are out of sight.
					var offset := tr.origin[axis]+side*box.size[axis]*.5
					if axis == 1 and (side < 0 or offset > 9.7 or is_equal_approx(offset,5.5)): continue
					var others: Array = planes.get_or_add(Vector3i(axis,side,roundi(offset*1000)),[])
					for other in others:
						if other.paint == paint: continue
						var overlap := face.intersection(other.face)
						expect(minf(overlap.size.x,overlap.size.y) < .15,"Coplanar %s and %s at %s, axis %d" % [paint,other.paint,tr.origin,axis])
					others.append({"paint":paint,"face":face})

func check_bounds() -> void:
	for level: float in [1.0,4.5,8.4,13.0,18.5,30.0,60.0]:
		for i in 144:
			var out := Vector3(sin(TAU*i/144),0,cos(TAU*i/144))
			expect(not ray(Vector3(0,level,0)+out*13.0,Vector3(0,level,0)+out*95,5).is_empty(),"Gap in the boundary at height %.1f, bearing %d" % [level,i*5/2])
	# From above, every place outside the open court, gallery and decks is a roof that is closed off.
	for x in range(-39,40,2):
		for z in range(-29,30,2):
			var top := ray(Vector3(x,17,z),Vector3(x,-4,z))
			if not top.is_empty() and top.position.y > 7.3: expect(not arena.get_world_3d().direct_space_state.intersect_point(_point(top.position+Vector3.UP*1.4)).is_empty(),"Someone could stand on the roof at %d, %d" % [x,z])

func _point(at: Vector3) -> PhysicsPointQueryParameters3D:
	var query := PhysicsPointQueryParameters3D.new()
	query.position = at
	query.collision_mask = 4
	return query

func check_spawns() -> void:
	var body := CapsuleShape3D.new()
	body.radius = .5
	body.height = 1.9
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = body
	query.collision_mask = 5
	for i in arena.spawns.size():
		var spot := arena.spawns[i]
		query.transform.origin = spot.origin+Vector3.UP*1.02
		expect(arena.get_world_3d().direct_space_state.intersect_shape(query,1).is_empty(),"Spawn %d is cramped at %s" % [i,spot.origin])
		expect(not clear(spot.origin+Vector3.UP,spot.origin-Vector3.UP*.3),"Spawn %d has no floor" % i)
		var eye := spot.origin+Vector3.UP*1.6
		expect(clear(eye,eye-spot.basis.z*3.0),"Spawn %d at %s faces a wall" % [i,spot.origin])
	# Whoever holds the best places on the map must not be able to watch the spawns from them.
	for perch: Vector3 in [Vector3(0,7.6,-27),Vector3(0,7.6,-16.4),Vector3(13,7.6,-16.4),Vector3(0,4.6,0),Vector3(5,4.6,0),Vector3(0,4.6,16.5)]:
		var seen := [[],[]]
		for i in arena.spawns.size():
			if clear(perch,arena.spawns[i].origin+Vector3.UP*1.4): seen[int(arena.spawns[i].origin.x > 0)].append(arena.spawns[i].origin.snapped(Vector3.ONE*.1))
		expect(maxi(seen[0].size(),seen[1].size()) <= 1,"Spawns %s are visible from %s" % [seen,perch])
	# With one enemy anywhere, the next spawn is out of sight and a good run away.
	pilot.alive = true
	pilot.team = -1
	var nearest := INF
	for item: Dictionary in arena.armory():
		pilot.position = item.at
		for i in arena.spawns.size():
			var start: Vector3 = arena.spawn_transform(-1,i).origin
			nearest = minf(nearest,start.distance_to(pilot.position))
			expect(not clear(pilot.position+Vector3.UP*1.6,start+Vector3.UP*1.3),"Spawned at %s in sight of an enemy at %s" % [start,item.at])
	print("Nearest spawn to a lone enemy: %.1f m" % nearest)
	expect(nearest > 18,"Spawned %.1f m from a lone enemy" % nearest)
	pilot.alive = false
	# A full lobby opens with everyone on a point of their own, and teams on their own side.
	for teams: bool in [true,false]:
		var crowd: Array[Extra] = []
		for slot in Matches.ROOM[Matches.ORIGINAL]:
			var team := slot%2 if teams else -1
			var start: Transform3D = arena.spawn_transform(team,slot)
			for other in crowd: expect(other.position.distance_to(start.origin) > 4,"Two players open at %s" % start.origin)
			if teams: expect(arena._opening_side(team,start.origin),"Team %d opens at %s" % [team,start.origin])
			var extra := Extra.new()
			extra.team = team
			extra.add_to_group("arena_players")
			root.add_child(extra)
			extra.position = start.origin
			crowd.append(extra)
		for extra in crowd: extra.free()
	pilot.alive = true

func sightlines() -> void:
	# The front edges of the upper decks can duel across the court. Further back there has to be cover from that.
	var open := 0
	var pairs := 0
	for a in range(-12,17,2):
		for b in range(-12,17,2):
			pairs += 1
			if clear(Vector3(-35,7.6,a),Vector3(35,7.2,b)): open += 1
	print("Upper deck to upper deck: %d%% open" % (100*open/pairs))
	expect(open < pairs*.3,"The upper decks look straight at each other")
	for z in range(-12,13,2): expect(not clear(Vector3(-33,1.6,z),Vector3(33,1.6,z)),"Straight line between the lower bases at %d" % z)
	for home: Vector3 in arena.flag_homes:
		for at: Vector3 in [Vector3(0,4.6,0),Vector3(0,7.6,-16.4),Vector3(-signf(home.x)*28,7.6,0)]:
			expect(not clear(at,home+Vector3.UP),"The flag at %s can be watched from %s" % [home,at])
	# The longest open shots, for judging how much the map favours the sniper rifle.
	var longest := 0.0
	var ends := []
	var nodes: Array = arena.patrol_points
	for a: Vector3 in nodes:
		for b: Vector3 in nodes:
			if a.distance_to(b) > longest and clear(a+Vector3.UP*1.6,b+Vector3.UP*1.4):
				longest = a.distance_to(b)
				ends = [a,b]
	print("Longest line between patrol points: %.0f m, %s" % [longest,ends])

func check_items() -> void:
	for key: String in arena.pickup_nodes:
		var item: Node3D = arena.pickup_nodes[key]
		expect(not clear(item.position,item.position-Vector3.UP*1.2),"%s floats" % key)
		var reachable := 0
		for i in 8:
			var stand := item.position+Vector3(sin(TAU*i/8),0,cos(TAU*i/8))*1.1
			if clear(stand+Vector3.UP*.5,item.position) and not clear(stand,stand-Vector3.UP*1.2): reachable += 1
		expect(reachable >= 4,"%s is hemmed in" % key)

func bot_paths() -> void:
	var brain := preload("res://bots.gd").new()
	brain.arena = arena
	pilot.add_child(brain)
	brain.set_physics_process(false)
	var map := brain.navigation_map
	var until := Time.get_ticks_msec()+15000
	while NavigationServer3D.map_get_closest_point_owner(map,Vector3.ZERO) != arena.get_node("BotNavigation").get_rid():
		if Time.get_ticks_msec() >= until:
			expect(false,"Bot routes never came up")
			return
		await physics_frame
	var run := {}
	for i in arena.spawns.size():
		var spawn := arena.spawns[i]
		for goal: Vector3 in arena.patrol_points+arena.flag_homes:
			var path := NavigationServer3D.map_get_path(map,spawn.origin,goal,true,3)
			expect(not path.is_empty() and path[-1].distance_to(goal) < 1.1,"No route from %s to %s" % [spawn.origin,goal])
	# How long the walk from each flag to the prizes takes. Both sides have to match.
	for spot: Dictionary in arena.armory().slice(0,4):
		var times := arena.flag_homes.map(func(home):
			var path := NavigationServer3D.map_get_path(map,home,spot.at,true,3)
			var length := 0.0
			for i in range(1,path.size()): length += path[i].distance_to(path[i-1])
			return length/Pilot.RUN)
		print("%s: %.1f s from the west flag, %.1f s from the east one" % [spot.key,times[0],times[1]])
		expect(absf(times[0]-times[1]) < .6,"%s is nearer to one base" % spot.key)

func run() -> void:
	for size: int in [2,4,6,8,10]:
		for mode: String in Matches.modes(Matches.ORIGINAL): expect(Matches.valid(Matches.ORIGINAL,mode,size),"%s for %d is not offered" % [mode,size])
	root.add_child(arena)
	pilot.peer_id = -1
	root.add_child(pilot)
	pilot.set_physics_process(false)
	await physics_frame
	await physics_frame
	mirrored()
	wall_faces()
	check_bounds()
	check_items()
	sightlines()
	check_spawns()
	await traversal()
	await bot_paths()
	for failure in failures: printerr(failure)
	print("The Arena traversal, fairness and navigation: ",failures.size()," failures")
	quit(int(not failures.is_empty()))
