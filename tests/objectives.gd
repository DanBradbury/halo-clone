extends SceneTree
## godot --headless --path . --script res://tests/objectives.gd
## Plays Capture the Flag and Oddball by hand on every map that offers them.

const Game = preload("res://main.gd")
const Matches = preload("res://match_options.gd")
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
	me.position = o.homes[theirs]
	o.tick(.01)
	expect(o.holders[theirs] == 1,map+": flag not taken")
	expect(words.call(me) == ["CAPTURE"] and "STOLEN" in words.call(foe),map+": carrier waypoints")
	expect(game.oddball_hud.headline == "FLAG TAKEN",map+": no taken message")
	o._update_markers()
	expect(not o.markers[theirs].visible,map+": own banner blocks the view")
	# Dropped where the carrier falls, and sent home by a defender's touch.
	me.position = game.arena.spawns[0].origin
	o.release(1)
	expect(o.holders[theirs] == 0 and o.spots[theirs].distance_to(me.position) < 1.0,map+": flag not dropped at the carrier")
	me.position = o.homes[mine]
	foe.position = o.spots[theirs]
	o.tick(.01)
	expect(o.spots[theirs] == o.homes[theirs] and game.oddball_hud.headline == "FLAG RETURNED",map+": flag not returned")
	# No capture while your own flag is away.
	me.position = o.homes[theirs]
	foe.position = o.homes[mine]
	o.tick(.01)
	expect(o.holders[theirs] == 1 and o.holders[mine] == -1,map+": both flags should be out")
	foe.position = Vector3(0,40,0)
	me.position = o.homes[mine]
	o.tick(.01)
	expect(game.team_scores[mine] == 0,map+": captured without a flag at home")
	foe.position = o.homes[mine]
	o.release(-1)
	foe.position = Vector3(0,40,0)
	for i in 3: o.tick(.01)
	expect(game.team_scores[mine] == 1,map+": no capture")
	for score in 2:
		me.position = o.homes[theirs]
		o.tick(.01)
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
	await process_frame
	for failure in failures: printerr(failure)
	print("Objectives: ",failures.size()," failures")
	quit(int(not failures.is_empty()))
