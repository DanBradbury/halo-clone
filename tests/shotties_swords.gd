extends SceneTree
## godot --headless --fixed-fps 60 --path . --script res://tests/shotties_swords.gd
## Everyone starts with a shotgun, a sword and two frags, and the map holds nothing else to fight with.

const Game = preload("res://main.gd")
const Matches = preload("res://match_options.gd")
var failures: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func expect(ok: bool, message: String) -> void:
	if not ok: failures.append(message)

func check(game, map: String) -> void:
	game._host("Loadout test",4,map,Matches.SHOTTIES_SWORDS,1)
	expect(game.connected,map+": could not host")
	if not game.connected: return
	game.set_physics_process(false)
	var me = game.actors.get_node("1")
	var foe = game.actors.get_node("-1")
	var brain
	for p in [me,foe]:
		p.set_physics_process(false)
		for child in p.get_children():
			if child is Game.BotBrain:
				brain = child
				child.set_physics_process(false)
	for i in 3: await physics_frame
	for item: Node3D in game.arena.pickup_nodes.values():
		expect(item.get_meta("weapon") == "camo",map+": found "+str(item.get_meta("weapon")))
	expect(game.teams.values() == [-1,-1],map+": not a free-for-all")
	for p in [me,foe]:
		expect(p.inventory == ["shotgun","sword"] and p.weapon == "shotgun" and p.grenades == 2,map+": wrong start")
	me.throw_frag()
	expect(me.grenades == 1,map+": could not throw a frag")
	# Bots shoot from further off and draw the sword up close, or once the shells run out.
	var picks := []
	brain.likes_sword = true
	for distance in [12.0,6.0,3.0,6.0,12.0]:
		brain._pick_gun(distance)
		picks.append(foe.weapon)
	expect(picks == ["shotgun","shotgun","sword","sword","shotgun"],map+": bot picked "+str(picks))
	brain.likes_sword = false
	brain._pick_gun(3.0)
	expect(foe.weapon == "shotgun",map+": bot did not stay with its shotgun")
	var shells := [foe.ammo.shotgun,foe.reserve.shotgun]
	foe.ammo.shotgun = 0
	foe.reserve.shotgun = 0
	for i in 2: brain._pick_gun(12.0)
	expect(foe.weapon == "sword",map+": bot kept an empty shotgun")
	foe.ammo.shotgun = shells[0]
	foe.reserve.shotgun = shells[1]
	# The fallen leave a shotgun to refill from, and no sword.
	foe.position = me.position
	me.reserve.shotgun = 0
	foe.hurt(1000,1)
	expect(game.dropped.values().map(func(gun): return gun.kind) == ["shotgun"],map+": wrong guns left behind")
	game._take(1)
	expect(me.reserve.shotgun > 0 and me.inventory == ["shotgun","sword"],map+": no shells from a dropped shotgun")
	game.respawns.clear()
	foe.grenades = 0
	foe.respawn_at(me.position,0)
	expect(foe.inventory == ["shotgun","sword"] and foe.weapon == "shotgun" and foe.grenades == 2,map+": wrong respawn")
	# Left alone with someone standing still, a bot finishes them, with or without shells.
	# Routes come up on another thread, which fixed-FPS runs would outpace, so this waits in real time.
	# Until this map's own are in, bots have nowhere to go and lookups give the world origin.
	var routes_until := Time.get_ticks_msec()+15000
	while NavigationServer3D.map_get_closest_point_owner(brain.navigation_map,Vector3.ZERO) != game.arena.get_node("BotNavigation").get_rid():
		if Time.get_ticks_msec() >= routes_until:
			expect(false,map+": bot routes never came up")
			game._leave()
			await process_frame
			game.set_physics_process(true)
			return
		await physics_frame
	for loaded in [true,false]:
		me.respawn_at(game.arena.spawn_transform(-1,0).origin,0)
		foe.respawn_at(me.position+Vector3(0,0,.01),0)
		foe.position = NavigationServer3D.map_get_closest_point(brain.navigation_map,me.position-me.position.normalized()*9.0)
		if not loaded:
			foe.ammo.shotgun = 0
			foe.reserve.shotgun = 0
		foe.set_physics_process(true)
		brain.set_physics_process(true)
		# There may be a wall between them, so the bot starts out knowing where to look.
		await physics_frame
		brain.last_seen = me.position
		brain.memory = 3.5
		if "transit_locks" in game.arena: game.arena.transit_locks.clear()
		for i in 2400:
			if not me.alive: break
			await physics_frame
			# The match itself is paused here, and with it the lifts.
			if game.arena.has_method("transit_tick"): game.arena.transit_tick([foe],i*17)
		expect(not me.alive,map+": bot never got its kill, loaded: "+str(loaded))
		print(map," bot kill with ",me.death_cause)
		foe.set_physics_process(false)
		brain.set_physics_process(false)
	# Twenty-five kills end the round.
	game.scores[1] = 24
	foe.hurt(1000,1)
	expect(game.scores[1] == 25 and game.round_end > 0,map+": round did not end at 25")
	game._leave()
	await process_frame
	game.set_physics_process(true)

func run() -> void:
	var game = Game.new()
	root.add_child(game)
	for map: String in Matches.MAPS:
		expect(Matches.SHOTTIES_SWORDS in Matches.modes(map),map+": mode missing")
		await check(game,map)
	game.queue_free()
	# Audio playback is released on the mix thread, which fixed-FPS runs would outpace.
	var mix_until := Time.get_ticks_msec()+200
	while Time.get_ticks_msec() < mix_until: await process_frame
	for failure in failures: printerr(failure)
	print("Shotties & Swords: ",failures.size()," failures")
	quit(int(not failures.is_empty()))
