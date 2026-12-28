extends SceneTree
## godot --headless --path . --script res://tests/pickups.gd
## Dropped guns keep their rounds and stay until spent; grenades are picked up by running over them.

const Game = preload("res://main.gd")
const Matches = preload("res://match_options.gd")
var failures: Array[String] = []
var game

func _initialize() -> void:
	run.call_deferred()

func expect(ok: bool, message: String) -> void:
	if not ok: failures.append(message)

func only() -> Dictionary:
	return game.dropped.values()[0] if game.dropped.size() == 1 else {}

func revive(p, at: Vector3) -> void:
	game.respawns.erase(p.peer_id)
	p.respawn_at(at,0)

func check(map: String) -> void:
	game._host("Pickup test",4,map,Matches.modes(map)[0],1)
	game.set_physics_process(false)
	var me = game.actors.get_node("1")
	var foe = game.actors.get_node("-1")
	for p in [me,foe]:
		p.set_physics_process(false)
		for child in p.get_children():
			if child is Game.BotBrain: child.set_physics_process(false)
	for i in 3: await physics_frame
	var spot: Vector3 = game.arena.spawns[0].origin if "spawns" in game.arena else game.arena.spawn_transform(0,0).origin
	var far: Vector3 = game.arena.spawns[9].origin if "spawns" in game.arena else game.arena.spawn_transform(1,0).origin
	foe.position = far
	# Starting weapons are not left behind.
	revive(me,spot)
	me.hurt(1000,-1)
	expect(game.dropped.is_empty(),map+": dropped a starting weapon")
	# A special gun is, with what was left in it.
	revive(me,spot)
	me.give_weapon("shotgun")
	me.ammo.shotgun = 3
	me.reserve.shotgun = 2
	me.hurt(1000,-1)
	expect(only().get("kind") == "shotgun" and only().get("rounds") == 5,map+": shotgun not dropped with 5 rounds")
	var key: String = game.dropped.keys()[0]
	var node: Node3D = game.arena.pickup_nodes[key]
	expect(node.position.distance_to(spot) < .6,map+": gun landed at %s" % node.position)
	game.arena._process(.1)
	# It outlasts any pad timer.
	for tick in 5: game._physics_process(.016)
	expect(game.dropped.has(key) and node.visible,map+": gun did not stay")
	# Someone else takes it, rounds and all.
	foe.position = spot
	game._gather_supplies()
	expect(foe.weapon == "br" and game.dropped.has(key),map+": automatically swapped for a new gun")
	game._take(-1)
	expect(foe.weapon == "shotgun" and foe.ammo.shotgun == 5 and foe.reserve.shotgun == 0,map+": wrong rounds after pickup")
	expect(foe.inventory == ["br","shotgun"] and only().get("kind") == "pistol",map+": bot gave up its rifle")
	game._forget_dropped(game.dropped.keys()[0])
	expect(not game.arena.pickup_nodes.has(key),map+": taken gun is still there")
	# Emptied, it disappears.
	foe.ammo.shotgun = 0
	foe.hurt(1000,1)
	expect(game.dropped.is_empty(),map+": an empty gun was dropped")
	# A new gun takes the place of the one in hand, which is left behind.
	revive(me,spot)
	revive(foe,far)
	foe.inventory = ["br","smg"]
	foe.ammo.smg = 7
	foe.reserve.smg = 0
	foe.position = spot
	foe.hurt(1000,1)
	me.ammo.br = 30
	game._take(1)
	expect(me.inventory == ["smg","pistol"] and me.weapon == "smg" and me.ammo.smg == 7,map+": the rifle in hand was not replaced")
	expect(only().get("kind") == "br" and only().get("rounds") == 138,map+": replaced rifle not left behind")
	game._take(1)
	expect(me.inventory == ["br","pistol"] and me.ammo.br+me.reserve.br == 138 and only().get("kind") == "smg",map+": could not swap back")
	me.equip("pistol")
	game._take(1)
	expect(me.inventory == ["br","smg"] and me.weapon == "smg" and only().get("kind") == "pistol",map+": the sidearm in hand was not replaced")
	game._forget_dropped(game.dropped.keys()[0])
	# The same kind only tops up, without changing what is in hand.
	me.equip("br")
	me.reserve.smg = me.CAPACITY.smg*3-4
	revive(foe,far)
	foe.give_weapon("smg")
	foe.position = spot
	foe.hurt(1000,1)
	var before: int = only().rounds
	game._take(1)
	expect(me.weapon == "br" and me.reserve.smg == me.CAPACITY.smg*3 and only().get("rounds") == before-4,map+": top-up went wrong")
	game._take(1)
	expect(only().get("rounds") == before-4,map+": a full gun still took rounds")
	game._forget_dropped(game.dropped.keys()[0])
	# Two special guns both stay when their owner dies.
	me.inventory = ["sniper","smg"]
	me.hurt(1000,-1)
	expect(game.dropped.values().map(func(gun): return gun.kind) == ["sniper","smg"],map+": did not leave both guns")
	for gun in game.dropped.keys(): game._forget_dropped(gun)
	revive(me,spot)
	revive(foe,far)
	# A matching pad refills only the reserve, even mid-reload.
	for item in game.arena.pickup_nodes:
		var gun: Node3D = game.arena.pickup_nodes[item]
		if gun.get_meta("weapon") != "sniper": continue
		me.give_weapon("sniper")
		me.ammo.sniper = 1
		me.position = gun.position-Vector3.UP*.62
		game._gather_supplies()
		expect(gun.visible,map+": full reserve used a pad")
		me.position.x += 2.5
		me.reserve.sniper = 1
		me.start_reload()
		game._gather_supplies()
		expect(me.reserve.sniper == 1,map+": collected ammo too far away")
		me.position.x -= 2.5
		game._gather_supplies()
		expect(me.reserve.sniper == 12 and me.ammo.sniper == 1 and me.reload_left > 0,map+": pad bypassed reload or failed to refill")
		expect(not gun.visible and game.cooldowns.has(item),map+": collected pad not on cooldown")
		revive(me,spot)
		break
	# A sword lying around holds its pad back.
	foe.give_weapon("sword")
	foe.hurt(1000,1)
	expect(only().get("kind") == "sword",map+": sword not dropped")
	var pad := ""
	for item in game.arena.pickup_nodes: if not game.dropped.has(item) and game.arena.pickup_nodes[item].get_meta("weapon") == "sword": pad = item
	if not pad.is_empty():
		game._use_pad(pad)
		game.cooldowns[pad] = 0
		game._physics_process(.016)
		expect(not game.arena.pickup_nodes[pad].visible,map+": second sword appeared")
		game._forget_dropped(game.dropped.keys()[0])
		revive(foe,far)
		game._physics_process(.016)
		expect(game.arena.pickup_nodes[pad].visible,map+": sword pad never came back")
	# Off the map, it is gone.
	me.position = Vector3(400,-10,400)
	var count: int = game.dropped.size()
	me.hurt(1000,1,"fall")
	expect(game.dropped.size() == count,map+": dropped a gun into the void")
	# Grenades: run over them when short, leave them when full.
	var frags := ""
	for item in game.arena.pickup_nodes: if game.arena.pickup_nodes[item].get_meta("weapon") == "frags": frags = item
	if not frags.is_empty():
		var at: Vector3 = game.arena.pickup_nodes[frags].position-Vector3.UP*.62
		revive(me,at)
		game._gather_supplies()
		expect(game.arena.pickup_nodes[frags].visible,map+": took grenades while full")
		me.grenades = 0
		me.position = at+Vector3(2.5,0,0)
		game._gather_supplies()
		expect(me.grenades == 0,map+": grenades taken from too far away")
		me.position = at+Vector3(.8,0,0)
		game._gather_supplies()
		expect(me.grenades == 2 and not game.arena.pickup_nodes[frags].visible,map+": grenades not picked up")
	# A new round starts clean, and the pile has a limit.
	for i in game.DROP_LIMIT+5:
		revive(me,spot)
		game._drop_gun(1,"br" if i == 3 else "smg")
	expect(game.dropped.size() == game.DROP_LIMIT,map+": no limit on dropped guns")
	expect(not game.dropped.values().any(func(gun): return gun.kind == "br"),map+": a starting weapon outlasted a special one")
	game.round_end = 1
	game._physics_process(.016)
	expect(game.dropped.is_empty(),map+": guns survived the round")
	game.set_physics_process(true)
	game._leave()
	await process_frame

func run() -> void:
	game = Game.new()
	root.add_child(game)
	for map: String in Matches.MAPS: await check(map)
	game.queue_free()
	await process_frame
	for failure in failures: printerr(failure)
	print("Pickups: ",failures.size()," failures")
	quit(int(not failures.is_empty()))
