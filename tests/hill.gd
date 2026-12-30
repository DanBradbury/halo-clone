extends SceneTree
## godot --headless --fixed-fps 60 --path . --script res://tests/hill.gd
## Plays King of the Hill by hand on every map, and checks that every hill can be stood on and walked to.

const Game = preload("res://main.gd")
const Matches = preload("res://match_options.gd")
const STEP := .1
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

func pass_time(hill, seconds: float) -> void:
	for i in roundi(seconds/STEP): hill.tick(STEP)

func rules(game, map: String) -> void:
	var hill = game.objectives
	var me = game.actors.get_node("1")
	var foe = game.actors.get_node("-1")
	var away := Vector3(0,80,0)
	var mine: int = me.team
	var theirs := 1-mine
	expect(mine >= 0 and foe.team == theirs,map+": teams are uneven")
	var words := func(who) -> Array: return hill.waypoints(who).map(func(w): return w[1])
	var middle: Vector3 = hill.hills[0][0]
	foe.position = away
	me.position = middle
	# Marked for everyone from the start, but worth nothing yet.
	hill.tick(STEP)
	expect(game.oddball_hud.headline.begins_with("HILL OPENS"),map+": the first hill was not called")
	expect(words.call(me) == ["HILL"] and hill.waypoints(me)[0][4].seconds == 10,map+": the first hill is not marked")
	pass_time(hill,hill.OPENING-.3)
	expect(hill.current == -1 and game.team_scores == [0,0],map+": scored before the hill opened")
	pass_time(hill,.3)
	expect(hill.current == 0 and hill.next == -1,map+": the first hill did not open")
	pass_time(hill,5)
	expect(game.team_scores[mine] == 5 and game.scores[1] == 5 and game.team_scores[theirs] == 0,map+": %s after 5 seconds alone" % [game.team_scores])
	expect(hill.waypoints(me).is_empty() and words.call(foe) == ["CAPTURE"],map+": markers of a held hill")
	expect(game.oddball_hud.headline == "HILL CONTROLLED",map+": taking the hill was not called")
	# A jump keeps it, and the edge is the edge.
	me.position = middle+Vector3.UP*2.4
	pass_time(hill,2)
	expect(game.team_scores[mine] == 7,map+": jumping gave the hill away")
	var radius: float = hill.hills[0][1]
	expect(hill.within(middle+Vector3(radius-.1,0,0),0) and not hill.within(middle+Vector3(radius+.1,0,0),0),map+": the ring is not where it is drawn")
	# Both sides in it: nobody scores.
	me.position = middle
	foe.position = middle+Vector3(1,0,1)
	pass_time(hill,4)
	expect(hill.contested and game.team_scores == ([7,0] if mine == 0 else [0,7]),map+": scored while contested")
	# The dead do not hold anything.
	me.alive = false
	pass_time(hill,3.1)
	me.alive = true
	expect(not hill.contested and hill.owner_team == theirs and game.team_scores[theirs] == 3,map+": the other side did not take it: %s" % [game.team_scores])
	expect(game.oddball_hud.headline == "HILL TAKEN",map+": losing the hill was not called")
	foe.position = away
	me.position = away
	pass_time(hill,3)
	expect(hill.owner_team == -1 and game.team_scores[theirs] == 3 and words.call(me) == ["CAPTURE"],map+": an empty hill scored")
	# A kill is not a point here.
	game._died(-1,1)
	expect(game.team_scores[mine] == 7 and game.stats[1].x == 1,map+": a kill changed the score")
	# The next one is marked before this one closes, and takes over on the minute.
	var seen := [0]
	while hill.next < 0 and hill.clock > 0: hill.tick(STEP)
	expect(absf(hill.clock-hill.NOTICE) < STEP*1.5 and hill.current == 0,map+": the next hill was marked with %.1f s left" % hill.clock)
	expect(words.call(me) == ["CAPTURE","NEXT HILL"],map+": the next hill has no marker of its own")
	me.position = hill.hills[hill.next][0]
	pass_time(hill,2)
	expect(game.team_scores[mine] == 7,map+": scored on a hill that was only marked")
	for i in hill.hills.size():
		var following: int = hill.next
		expect(following != hill.current,map+": a hill followed itself")
		pass_time(hill,hill.clock+STEP)
		expect(hill.current == following and hill.next == -1,map+": the marked hill did not open")
		if i < hill.hills.size()-1:
			expect(following not in seen,map+": hill %d came back before all had a turn" % following)
			seen.append(following)
		me.position = away
		pass_time(hill,hill.LASTS-hill.NOTICE+STEP)
		expect(hill.next >= 0,map+": no next hill")
	# The first side to 150 wins.
	me.position = hill.hills[hill.current][0]
	game.team_scores[mine] = 139
	pass_time(hill,1.1)
	expect(game.oddball_hud.headline == "10 POINTS TO WIN",map+": no call at 140")
	game.team_scores[mine] = 148
	pass_time(hill,1)
	expect(game.round_end == 0,map+": over before 150")
	pass_time(hill,1)
	expect(game.round_end > 0 and game.team_scores[mine] == 150,map+": not over at 150")
	hill.reset_state()
	expect(hill.current == -1 and hill.next == 0 and hill.clock == hill.OPENING,map+": a new round does not start over")

## Where the ring lies, and whether bots can get there.
func ground(game, map: String) -> void:
	var hill = game.objectives
	var arena = game.arena
	var space: PhysicsDirectSpaceState3D = arena.get_world_3d().direct_space_state
	var nav: RID = arena.get_world_3d().navigation_map
	var until := Time.get_ticks_msec()+15000
	while Time.get_ticks_msec() < until and NavigationServer3D.map_get_path(nav,hill.hills[1][0],hill.hills[2][0],true).size() < 2: await physics_frame
	var from: Array = [arena.spawn_transform(0,0).origin,arena.spawn_transform(1,1).origin]
	expect(hill.hills.size() >= 5,map+": too few hills")
	for spot: Array in hill.hills:
		var at: Vector3 = spot[0]
		var level := 0
		var tried := 0
		for ring in 6:
			for i in 24:
				var on: Vector3 = at+Vector3(sin(TAU*i/24),0,cos(TAU*i/24))*spot[1]*(ring+.9)/6.0
				tried += 1
				var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(on+Vector3.UP*2.0,on+Vector3.DOWN,1))
				if not hit.is_empty() and absf(hit.position.y-at.y) < .1: level += 1
		expect(float(level)/tried > .84,"%s: only %d%% of %s is level floor" % [map,100*level/tried,spot[2]])
		for start: Vector3 in from:
			var way := NavigationServer3D.map_get_path(nav,start,at,true,3)
			expect(way.size() > 1 and way[-1].distance_to(at) < spot[1]*.75,"%s: no way to %s from %s" % [map,spot[2],start])

func run() -> void:
	var game := Game.new()
	root.add_child(game)
	for map: String in Matches.MAPS:
		expect(Matches.valid(map,Matches.HILL,4),map+" does not offer it")
		game._host("Hill test",2,map,Matches.HILL,1)
		expect(game.connected and game.objectives != null,"Could not host "+map)
		if not game.connected: continue
		still(game)
		game.set_physics_process(false)
		await physics_frame
		await physics_frame
		rules(game,map)
		await ground(game,map)
		game.set_physics_process(true)
		game._leave()
		await process_frame
	game.queue_free()
	# Give the audio thread time to release the last round's announcement.
	var mix_until := Time.get_ticks_msec()+200
	while Time.get_ticks_msec() < mix_until: await process_frame
	for failure in failures: printerr(failure)
	print("King of the Hill: ",failures.size()," failures")
	quit(int(not failures.is_empty()))
