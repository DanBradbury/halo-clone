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

## Stands on a spawn point, as far as the choice of the next one is concerned.
class Extra extends Node3D:
	var alive := true
	var team := 0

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
		for tick in 600:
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
		var gallery := [Vector3(51,6,6),Vector3(49,6,-6.5),Vector3(33,6,-6.5),
			Vector3(24,6,-12.3),Vector3(18,6,-6.6),Vector3(12.5,6,-6.6),
			Vector3(10,6,-12),Vector3(2.3,6,-12),Vector3(2.3,6,-7),Vector3(2,6,0),Vector3(0,6,5.3*s)]
		await walk(gallery.map(func(p): return p*mirror))
		await walk([Vector3(12,6,8.25)*mirror,Vector3(48,12,8.25)*mirror])
		await walk([Vector3(51,6,8.25)*mirror,Vector3(11,0,8.25)*mirror,Vector3(11,0,-4)*mirror])
	# The long loops climb from Service in the south and Intake in the north.
	await walk([Vector3(-51,6,15),Vector3(-51,0,60),Vector3(-37,0,60),
		Vector3(-31,0,53),Vector3(-22,0,55.5),Vector3(-21,0,60),Vector3(-12,0,60),Vector3(-8.25,0,52),Vector3(-8.25,6,12)])
	await walk([Vector3(9,0,57),Vector3(9,0,10),Vector3(0,0,10),Vector3(0,0,17)])
	await walk([Vector3(-10,0,5),Vector3(-10,0,-17)])
	await walk([Vector3(2.8,6,-14),Vector3(0,6,-14),Vector3(0,6,-40),Vector3(16,6,-40),
		Vector3(20,6,-47),Vector3(28,6,-48.5),Vector3(34.5,6,-39),Vector3(34.5,12,0),Vector3(47,12,0)])
	await walk([Vector3(34.5,12,0),Vector3(34.5,6,-41),Vector3(46,6,-41),
		Vector3(52,6,-36),Vector3(64,6,-32),Vector3(64,6,-18)])
	# Relay: Tower 01's hall, through the switch room to Intake, up to the overlook and down to the bay.
	await walk([Vector3(-64,6,-26),Vector3(-66,6,-41.5),Vector3(-55,6,-42.5),Vector3(-54,6,-50.8),
		Vector3(-33,6,-50.5),Vector3(-33,6,-42.8),Vector3(-21,6,-42.8),Vector3(-21,6,-47.4),Vector3(-6,6,-44)])
	await walk([Vector3(-38,6,-50.5),Vector3(-38,12,-25),Vector3(-48,12,-22)])
	await walk([Vector3(-50,6,-26),Vector3(-50,6,-33),Vector3(-33.5,6,-34),Vector3(-31,6,-32),Vector3(-12,0,-32),
		Vector3(-12,0,-18),Vector3(-12,0,-12)])
	# Dynamo: Tower 02's hall, down to the floor by both ramps, then to Service and the crossing.
	await walk([Vector3(50,6,26),Vector3(50,6,35),Vector3(20,0,35),Vector3(9,0,35)])
	await walk([Vector3(64,6,26),Vector3(64,6,41),Vector3(62,6,50),Vector3(62,6,62),Vector3(37,0,62),Vector3(27,0,55),
		Vector3(22,0,51.5),Vector3(12,0,55)])
	expect(arena.jets.size() == 5,"Missing lift")
	for jet in arena.jets:
		await place(jet.at)
		arena.transit_locks.clear()
		arena.transit_tick([pilot],0)
		for tick in 120:
			await physics_frame
			pilot.simulate(STEP)
		expect(pilot.is_on_floor() and absf(pilot.position.y-jet.at.y-6) < .1,
			"Lift from %s ended at %s" % [jet.at,pilot.position])
	# Step off the open side of the yard.
	await place(Vector3(13.8,6,0))
	pilot.wish = Vector2.RIGHT
	for tick in 230:
		await physics_frame
		pilot.simulate(STEP)
	pilot._physics_process(STEP)
	expect(not pilot.alive and pilot.death_cause == "fall","Stepping off the yard did not kill the pilot")

var flown := 0.0

## Rides a cannon facing the way it throws, with `keys` held from one time to another.
func fly(cannon: Dictionary, keys: Vector2, from := 0.0, to := 99.0) -> void:
	await place(cannon.at)
	arena.transit_locks.clear()
	arena.transit_tick([pilot],0)
	expect(pilot.cannon_flight,"Cannon at %s did not fire" % cannon.at)
	pilot.rotation.y = atan2(-cannon.launch.x,-cannon.launch.z)
	pilot.jump_queued = true
	flown = 0
	while pilot.cannon_flight and flown < 6:
		pilot.wish = keys if flown >= from and flown < to else Vector2.ZERO
		await physics_frame
		pilot.simulate(STEP)
		flown += STEP
	pilot.wish = Vector2.ZERO

## Every cannon has to put its rider down on the mark, answer to steering and take grenades along.
func man_cannons() -> void:
	expect(arena.cannons.size() == 4,"Missing man cannon")
	for cannon in arena.cannons:
		var heading: Vector3 = (cannon.launch*Vector3(1,0,1)).normalized()
		await fly(cannon,Vector2.ZERO)
		expect(pilot.is_on_floor() and pilot.position.distance_to(cannon.to) < .8 and absf(flown-cannon.seconds) < .1,
			"Cannon at %s landed at %s after %.2f s" % [cannon.at,pilot.position,flown])
		expect(pilot.velocity.length() <= pilot.RUN+.01,"Landed from %s still at flight speed" % cannon.at)
		# Most people never let go of forward.
		await fly(cannon,Vector2.UP)
		# They may come down against some cover first.
		for tick in 40:
			await physics_frame
			pilot.simulate(STEP)
		expect(pilot.is_on_floor() and absf(pilot.position.y-cannon.to.y) < .1 and pilot.position.distance_to(cannon.to) < 8,
			"Holding forward from %s ended at %s" % [cannon.at,pilot.position])
		# Swerving straight away must not catch the walls beside the cannon.
		for keys in [Vector2.LEFT,Vector2.RIGHT]:
			await fly(cannon,keys,0.0,.8)
			expect(flown > 2.5,"Swerving %s out of the cannon at %s ended at %s" % [keys,cannon.at,pilot.position])
		# Half a second of steering just before the landing moves it by a few steps, any way but forward.
		for keys in [Vector2.LEFT,Vector2.RIGHT,Vector2.DOWN]:
			await fly(cannon,keys,cannon.seconds-.6,cannon.seconds-.1)
			var off: Vector3 = (pilot.position-cannon.to)*Vector3(1,0,1)
			var way := Basis.looking_at(heading)*Vector3(keys.x,0,keys.y)
			expect(off.dot(way) > .8 and off.length() > 1.8 and off.length() < 7,"Steering %s at the end from %s moved the landing by %s" % [keys,cannon.at,off])
		for sticky: bool in [false,true]:
			pilot.position = cannon.at+Vector3(0,0,30)
			var frag = pilot.get_or_create_frag(1,sticky)
			frag.synchronize(cannon.at+Vector3.UP*.6,Vector3.DOWN,1.0,false)
			await physics_frame
			arena.transit_tick([pilot],0)
			expect(frag.ferried,"A grenade in the cannon at %s stayed there" % cannon.at)
			for tick in 400:
				if frag.bounces > 0 or frag.resting: break
				await physics_frame
				frag.advance(STEP)
			expect(frag.fuse > .3 and frag.global_position.distance_to(cannon.to) < 1.5,
				"A grenade from %s came down at %s" % [cannon.at,frag.global_position])
			pilot.active_grenades.clear()
			frag.free()
	# A blast in mid-flight throws the rider off the mark.
	var way: Dictionary = arena.cannons[0]
	await place(way.at)
	arena.transit_locks.clear()
	arena.transit_tick([pilot],0)
	for tick in 60:
		await physics_frame
		pilot.simulate(STEP)
	pilot.replicate_impulse(Vector3(0,2,8))
	for tick in 240:
		await physics_frame
		pilot.simulate(STEP)
		if not pilot.cannon_flight or pilot.position.y < -15: break
	expect(pilot.position.distance_to(way.to) > 5,"A blast did not push the rider off course")
	pilot.cannon_flight = false

## A bot with somewhere to be on the far side takes the cannon there.
func bot_rides(brain: Node) -> void:
	for cannon in arena.cannons:
		await place(cannon.at-(cannon.launch*Vector3(1,0,1)).normalized()*3.2)
		arena.transit_locks.clear()
		brain.route = NavigationServer3D.map_get_path(brain.navigation_map,pilot.position,cannon.to,true,3)
		brain.waypoint = 1
		brain.link_time = 0
		brain.waiting_for_spawn = false
		brain.patrol_goal = cannon.to
		brain.patrol_left = 30
		var ticks := 0
		while ticks < 420 and pilot.position.distance_to(cannon.to) > 1.5:
			await physics_frame
			brain._physics_process(STEP)
			pilot.simulate(STEP)
			arena.transit_tick([pilot],ticks*17)
			ticks += 1
		expect(ticks < 420,"The bot at %s never took the cannon, and got to %s" % [cannon.at,pilot.position])
	pilot.wish = Vector2.ZERO

## A full lobby must open with everyone on a point of their own, and both teams of eight on their own side.
func full_lobby() -> void:
	for teams: bool in [true,false]:
		var crowd: Array[Extra] = []
		for slot in 16:
			var team := slot%2 if teams else -1
			var start: Transform3D = arena.spawn_transform(team,slot)
			for other in crowd:
				expect(other.position.distance_to(start.origin) > 4,"Two players open at %s" % start.origin)
			if teams: expect(arena._opening_side(team,start.origin),"Team %d opens at %s" % [team,start.origin])
			var extra := Extra.new()
			extra.team = team
			extra.add_to_group("arena_players")
			root.add_child(extra)
			extra.position = start.origin
			crowd.append(extra)
		for extra in crowd: extra.free()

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

## No daylight between walls: solid blocks either touch or leave room to walk through, and none meet only at a corner.
func wall_gaps() -> void:
	var blocks: Array[AABB] = []
	for batch: String in arena.boxes:
		if batch.ends_with("_detail"): continue
		for tr: Transform3D in arena.boxes[batch]:
			var box := tr*AABB(-Vector3.ONE*.5,Vector3.ONE)
			if is_equal_approx(box.get_volume(),absf(tr.basis.determinant())): blocks.append(box)
	var filled := func(p: Vector3) -> bool: return blocks.any(func(box: AABB) -> bool: return box.grow(.002).has_point(p))
	for i in blocks.size():
		for j in range(i+1,blocks.size()):
			var a := blocks[i]
			var b := blocks[j]
			var near := a.position.max(b.position)
			var far := a.end.min(b.end)
			# How far apart the two are along each axis. Negative where they overlap.
			var apart := near-far
			var middle := (near+far)*.5
			for axis in 3:
				var u := (axis+1)%3
				var v := (axis+2)%3
				if apart[axis] > .004 and apart[axis] < .95 and maxf(apart[u],apart[v]) < -.25:
					expect(filled.call(middle),"A gap of %.2f m at %s" % [apart[axis],middle])
				if absf(apart[axis]) < .004 and absf(apart[u]) < .004 and apart[v] < -.25:
					var way := Vector3.ZERO
					way[axis] = signf(a.get_center()[axis]-b.get_center()[axis])*.03
					way[u] = -signf(a.get_center()[u]-b.get_center()[u])*.03
					expect(filled.call(middle+way) or filled.call(middle-way),"Walls only touch at a corner at %s" % middle)

func sightlines() -> void:
	var west := Vector3(-43.5,13.7,-8.25)
	var east := Vector3(43.5,13.7,8.25)
	expect(clear(west,east),"The towers cannot contest each other")
	for perch: Vector3 in [west,east,Vector3(-28.5,13.7,-22.5),Vector3(34.5,13.7,0),
			Vector3(-57,13.7,-28.5),Vector3(57,13.7,28.5)]:
		for kind in ["sniper_0","rocket_0","sword_0","shotgun_0","shotgun_1"]:
			var pos: Vector3 = arena.pickup_nodes[kind].position
			expect(not clear(perch,pos+Vector3.UP*.85),"%s exposed to %s" % [kind,perch])
		for spawn in arena.spawns:
			expect(not clear(perch,spawn.origin+Vector3.UP*1.4),"Spawn %s exposed to %s" % [spawn.origin,perch])
		for s: int in [-1,1]:
			for x in [20,28,38]:
				var approach := Vector3(x*s,7.6,-9.5*s)
				expect(not clear(perch,approach),"Gallery %s exposed to %s" % [approach,perch])
	for s: int in [-1,1]:
		expect(not clear(Vector3(39*s,7.6,-7*s),Vector3(13*s,7.6,-7*s)),"Straight sightline down gallery")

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
		expect(arena.spawn_transform(0,i).origin.x < -42 and arena.spawn_transform(1,i).origin.x > 42,"Wrong opening side")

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
	await bot_rides(brain)

func run() -> void:
	for size in Matches.SIZES:
		expect(Matches.valid(Matches.SLIPSTREAM,"Death Match",size) == true,"Wrong lobby size")
	root.add_child(arena)
	await physics_frame
	full_lobby()
	pilot.peer_id = -1
	root.add_child(pilot)
	pilot.set_physics_process(false)
	await physics_frame
	wall_faces()
	wall_gaps()
	await traversal()
	await man_cannons()
	sightlines()
	await bot_paths()
	for failure in failures: printerr(failure)
	print("Slipstream traversal, sightlines and navigation: ",failures.size()," failures")
	quit(int(not failures.is_empty()))
