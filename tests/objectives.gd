extends SceneTree
## godot --headless --path . --script res://tests/objectives.gd
## Plays Capture the Flag and Oddball by hand on every map that offers them.

const Game = preload("res://main.gd")
const Matches = preload("res://match_options.gd")
const Armory = preload("res://menu/armory.gd")
var failures: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func expect(ok: bool, message: String) -> void:
	if not ok: failures.append(message)

func still(game) -> void:
	for p in game.actors.get_children():
		p.set_physics_process(false)
		for child in p.get_children():
			if child is Game.BotBrain: child.set_physics_process(false)

func flags(game, map: String) -> void:
	var o = game.objectives
	var me = game.actors.get_node("1")
	var foe = game.actors.get_node("-1")
	var mine: int = me.team
	var theirs := 1-mine
	expect(foe.team == theirs,map+": teams are uneven")
	for slot in 40:
		for team in 2:
			var at: Vector3 = game.arena.spawn_transform(team,slot).origin
			expect(at.distance_to(o.homes[team]) < at.distance_to(o.homes[1-team]),map+": spawned on the enemy side")
	var words := func(who) -> Array: return o.waypoints(who).map(func(w): return w[1])
	expect(words.call(me) == ["TAKE","DEFEND"],map+": opening waypoints")
	# Walking over it is not enough: it takes the interact key, and then fills the hands.
	me.position = o.homes[theirs]
	me.ammo.br = 11
	o.tick(.01)
	expect(o.holders[theirs] == 0 and o.flag_near(me) == theirs and o.flag_near(foe) == -1,map+": flag taken without the key")
	me.position = o.homes[theirs]+Vector3(3.2,0,0)
	expect(o.flag_near(me) == -1,map+": flag within reach from too far away")
	me.position = o.homes[theirs]
	game._take(1)
	expect(o.holders[theirs] == 1 and me.weapon == "flag" and me.inventory == ["br","pistol"],map+": flag not in hand")
	for action in ["fire","reload","swap_weapon"]: me.perform_action(action)
	me.flags = me.S_SHOOT
	me.cooldown = 0
	var wanted: float = me.melee_wanted
	me.weapons_tick(.01)
	me.flags = 0
	expect(wanted > 0 and me.weapon == "flag" and me.ammo.flag == 0 and me.ammo.br == 11,map+": a flag acted like a gun")
	# The same key puts it down and brings the gun back.
	game._take(1)
	o.tick(.01)
	expect(o.holders[theirs] == 0 and me.weapon == "br" and me.ammo.br == 11,map+": gun not back after dropping the flag")
	expect(game.dropped.is_empty(),map+": dropping the flag dropped a gun")
	expect(o.flag_near(me) == -1,map+": a double tap would catch the flag again at once")
	var land := func():
		for i in 400:
			if o.flights[theirs] == Vector3.ZERO: return
			o.tick(1.0/60)
	var flat := func(a: Vector3, b: Vector3) -> float: return Vector2(a.x-b.x,a.z-b.z).length()
	# Thrown forward: a few steps when standing, much further from the top of a running jump.
	var ways := []
	for s: Transform3D in game.arena.spawns:
		for turn in 8:
			var way := Vector3(sin(TAU*turn/8),0,cos(TAU*turn/8))
			var chest: Vector3 = s.origin+Vector3.UP
			var space: PhysicsDirectSpaceState3D = o.get_world_3d().direct_space_state
			if not space.intersect_ray(PhysicsRayQueryParameters3D.create(chest,chest+way*18,5)).is_empty(): continue
			# Room overhead for a throw from the top of a jump.
			if not space.intersect_ray(PhysicsRayQueryParameters3D.create(chest,chest+Vector3.UP*5,5)).is_empty(): continue
			if not range(1,17).all(func(m): return space.intersect_ray(PhysicsRayQueryParameters3D.create(chest+way*m,chest+way*m+Vector3.DOWN*1.4,1)).get("position",Vector3.INF).distance_to(s.origin+way*m) < .6): continue
			if ways.is_empty(): ways = [s.origin,way]
	expect(not ways.is_empty(),map+": found no open ground to throw on")
	if not ways.is_empty():
		var reach := []
		for jump in [false,true]:
			me.position = ways[0]+(Vector3.UP*2.2 if jump else Vector3.ZERO)
			me.rotation.y = atan2(-ways[1].x,-ways[1].z)
			me.velocity = ways[1]*5.6 if jump else Vector3.ZERO
			me.pitch = 0
			o._pick_up(me,theirs)
			game._take(1)
			land.call()
			reach.append(flat.call(o.spots[theirs],ways[0]))
			expect(absf(o.spots[theirs].y-ways[0].y) < .7,map+": thrown flag did not land on the floor")
			expect((o.spots[theirs]-ways[0]).normalized().dot(ways[1]) > .9,map+": thrown the wrong way")
		print(map," toss: standing %.1f m, running jump %.1f m" % reach)
		expect(reach[0] > 3 and reach[0] < 7 and reach[1] > 9 and reach[1] < 16,map+": odd throwing distance")
		# Someone else on the team can catch it in the air.
		o._pick_up(me,theirs)
		game._take(1)
		for i in 25: o.tick(1.0/60)
		expect(o.flights[theirs] != Vector3.ZERO,map+": landed too soon to catch")
		me.position = o.spots[theirs]-Vector3.UP
		game._take(1)
		expect(o.holders[theirs] == 1 and o.flights[theirs] == Vector3.ZERO,map+": could not catch the flag")
	# However hard it is thrown, it never leaves the map.
	var bounds: Vector2 = Armory.PLANS[map][0].max(Vector2(49.2,49.2))
	for i in 32:
		var s: Transform3D = game.arena.spawns[i%game.arena.spawns.size()]
		me.position = s.origin+Vector3.UP*2.2
		me.rotation.y = TAU*i/32
		me.pitch = .6
		me.velocity = -me.global_basis.z*5.6
		o._pick_up(me,theirs)
		game._take(1)
		land.call()
		var at: Vector3 = o.spots[theirs]
		expect(at == o.homes[theirs] or (absf(at.x) < bounds.x and absf(at.z) < bounds.y and at.y > -1.5 and o.flights[theirs] == Vector3.ZERO),map+": flag ended up at %s" % at)
	me.velocity = Vector3.ZERO
	me.pitch = 0
	me.equip("br")
	o._home(theirs)
	me.position = o.homes[theirs]
	o.throw_rest = 0
	me.equip("pistol")
	game._take(1)
	expect(o.holders[theirs] == 1 and me.stowed == "pistol",map+": flag not taken again")
	expect(words.call(me) == ["CAPTURE"] and "STOLEN" in words.call(foe),map+": carrier waypoints")
	expect(game.oddball_hud.headline == "FLAG TAKEN",map+": no taken message")
	o._update_markers()
	expect(not o.markers[theirs].visible,map+": own banner blocks the view")
	# Dropped where the carrier falls, and sent home by a defender's touch.
	me.position = game.arena.spawns[0].origin
	o.release(1)
	expect(o.holders[theirs] == 0 and o.spots[theirs].distance_to(me.position) < 1.0,map+": flag not dropped at the carrier")
	expect(me.weapon == "pistol",map+": wrong gun after losing the flag")
	me.position = o.homes[mine]
	foe.position = o.spots[theirs]
	o.tick(.01)
	expect(o.spots[theirs] == o.homes[theirs] and game.oddball_hud.headline == "FLAG RETURNED",map+": flag not returned")
	# No capture while your own flag is away.
	me.position = o.homes[theirs]
	foe.position = o.homes[mine]
	game._take(1)
	o.tick(.01)
	expect(foe.weapon == "flag",map+": bot has no flag in hand")
	expect(o.holders[theirs] == 1 and o.holders[mine] == -1,map+": both flags should be out")
	foe.position = Vector3(0,40,0)
	me.position = o.homes[mine]
	o.tick(.01)
	expect(game.team_scores[mine] == 0,map+": captured without a flag at home")
	foe.position = o.homes[mine]
	o.release(-1)
	foe.position = Vector3(0,40,0)
	for i in 3: o.tick(.01)
	expect(game.team_scores[mine] == 1 and me.weapon == "pistol",map+": no capture")
	for score in 2:
		me.position = o.homes[theirs]
		game._take(1)
		me.position = o.homes[mine]
		o.tick(.01)
		o.tick(.01)
	expect(game.team_scores[mine] == 3 and game.round_end > 0,map+": three captures did not win")

func skull(game, map: String) -> void:
	var o = game.objectives
	var me = game.actors.get_node("1")
	expect(o.waypoints(me)[0][1] == "SKULL",map+": no skull waypoint")
	me.position = game.arena.skull_home+Vector3(.9,0,0)
	o.tick(.01)
	expect(o.holders[0] == 1 and o.waypoints(me).is_empty(),map+": skull not taken from beside it")
	o.tick(1.0)
	expect(game.scores[1] == 1,map+": holding does not score")
	expect(o.waypoints(game.actors.get_node("-1"))[0][1] == "CARRIER",map+": opponents cannot find the carrier")
	if map == Matches.SLIPSTREAM:
		# A skull dropped off the side of the yard must return before the normal timer.
		me.position = Vector3(14.3,6,0)
		o.release(1)
		o.loose_skull.linear_velocity = Vector3(5,0,0)
		me.position = game.arena.spawns[0].origin
		var fell := false
		for frame in 150:
			await physics_frame
			o.tick(1.0/60)
			if o.spots[0].y < 0: fell = true
			if not o.loose_skull: break
		expect(fell and o.spots[0] == o.homes[0] and not o.rolling,"Skull failed to fall and return from %s" % o.spots[0])
		return
	# Thrown hard at every wall, it must stay inside the map.
	for i in 6:
		var a := TAU*i/6
		me.position = Vector3(sin(a)*30,6.6,cos(a)*28)
		me.velocity = Vector3.ZERO
		o.holders[0] = 1
		o.release(1)
		o.loose_skull.linear_velocity = Vector3(sin(a)*24,5,cos(a)*24)
		me.position = Vector3(0,60,0)
		for frame in 60: await physics_frame
		expect(absf(o.spots[0].x) < 49.2 and absf(o.spots[0].z) < 49.2 and o.spots[0].y > -1,map+": skull escaped to %s" % o.spots[0])
		o._stop_roll()

func run() -> void:
	var game := Game.new()
	root.add_child(game)
	for map: String in Matches.MAPS:
		for mode: String in Matches.modes(map):
			if mode not in ["Oddball","Capture the Flag"]: continue
			game._host("Objective test",2,map,mode,1)
			expect(game.connected and game.objectives != null,"Could not host "+mode)
			if not game.connected: continue
			still(game)
			game.set_physics_process(false)
			await physics_frame
			await physics_frame
			if mode == "Oddball": await skull(game,map)
			else: flags(game,map)
			game.set_physics_process(true)
			game._leave()
			await process_frame
	game.queue_free()
	# Give the audio thread time to release the last round's announcement.
	var mix_until := Time.get_ticks_msec()+200
	while Time.get_ticks_msec() < mix_until: await process_frame
	for failure in failures: printerr(failure)
	print("Objectives: ",failures.size()," failures")
	quit(int(not failures.is_empty()))
