extends SceneTree
## godot --headless --fixed-fps 60 --path . --script res://tests/shotty_sniper.gd
## Everyone starts with a sniper and a shotgun, and the map holds nothing else to fight with.

const Game = preload("res://main.gd")
const Matches = preload("res://match_options.gd")
var failures: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func expect(ok: bool, message: String) -> void:
	if not ok: failures.append(message)

func check(game, map: String) -> void:
	game._host("Loadout test",4,map,Matches.SHOTTY_SNIPER,1)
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
		expect(p.inventory == ["sniper","shotgun"] and p.weapon == "sniper" and p.grenades == 0,map+": wrong start")
	# The fallen leave only their own two guns, and those refill the living.
	foe.position = me.position
	me.reserve.sniper = 0
	me.reserve.shotgun = 0
	me.ammo.sniper = 2
	foe.ammo.shotgun = 3
	foe.reserve.shotgun = 4
	foe.hurt(1000,1)
	expect(game.dropped.values().map(func(gun): return gun.kind) == ["sniper","shotgun"],map+": wrong guns left behind")
	game._physics_process(.016)
	expect(me.reserve.sniper == 12 and me.ammo.sniper == 2,map+": did not replenish sniper reserve only")
	expect(me.reserve.shotgun == 7 and me.weapon == "sniper" and me.inventory == ["sniper","shotgun"],map+": stowed shotgun not replenished")
	expect(game.dropped.size() == 1 and game.dropped.values()[0].rounds == 4,map+": spare sniper rounds not preserved")
	game.respawns.clear()
	foe.inventory = ["shotgun","sniper"]
	foe.respawn_at(me.position,0)
	expect(foe.inventory == ["sniper","shotgun"] and foe.weapon == "sniper" and foe.grenades == 0,map+": wrong respawn")
	# Bots use the right one for the distance.
	foe.cooldown = 0
	brain._pick_gun(5.0)
	expect(foe.weapon == "shotgun",map+": bot kept its sniper up close")
	foe.cooldown = 0
	brain._pick_gun(11.0)
	expect(foe.weapon == "shotgun",map+": bot dithered")
	brain._pick_gun(20.0)
	expect(foe.weapon == "sniper",map+": bot kept its shotgun at range")
	# Twenty-five kills end the round.
	game.scores[1] = 24
	foe.hurt(1000,1)
	expect(game.scores[1] == 25 and game.round_end > 0,map+": round did not end at 25")
	game.set_physics_process(true)
	game._leave()
	await process_frame
	# The next ordinary match is unaffected.
	game._host("Loadout test",4,map,Matches.modes(map)[0])
	expect(game.actors.get_node("1").inventory == ["br","pistol"] and game.actors.get_node("1").grenades == 2,map+": loadout leaked")
	expect(game.arena.pickup_nodes.values().any(func(item): return item.get_meta("weapon") == "sniper"),map+": weapons missing")
	game._leave()
	await process_frame

func run() -> void:
	var game = Game.new()
	root.add_child(game)
	for map: String in Matches.MAPS:
		expect(Matches.SHOTTY_SNIPER in Matches.modes(map),map+": mode missing")
		await check(game,map)
	game.queue_free()
	# Give the audio thread time to release the last round's announcement.
	var mix_until := Time.get_ticks_msec()+200
	while Time.get_ticks_msec() < mix_until: await process_frame
	for failure in failures: printerr(failure)
	print("Shotty/Sniper: ",failures.size()," failures")
	quit(int(not failures.is_empty()))
