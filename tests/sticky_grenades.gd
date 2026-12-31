extends SceneTree
## godot --headless --fixed-fps 60 --path . --script res://tests/sticky_grenades.gd
## Stickies hold on to players and walls and go off after a moment. Rockets & Grenades is built around them.

const Game = preload("res://main.gd")
const Matches = preload("res://match_options.gd")
const Frag = preload("res://player/grenade.gd")
const Gamepad = preload("res://player/gamepad.gd")
var failures: Array[String] = []
var game
var me
var foe
var brain

func _initialize() -> void:
	run.call_deferred()

func expect(ok: bool, message: String) -> void:
	if not ok: failures.append(message)

func open(map: String, mode: String) -> void:
	game._host("Sticky test",4,map,mode,1)
	game.set_physics_process(false)
	me = game.actors.get_node("1")
	foe = game.actors.get_node("-1")
	for p in [me,foe]:
		p.set_physics_process(false)
		for child in p.get_children():
			if child is Game.BotBrain:
				brain = child
				child.set_physics_process(false)
	for i in 3: await physics_frame

func close() -> void:
	game._leave()
	await process_frame
	game.set_physics_process(true)

## Runs the thrower's grenades without anyone moving.
func tick(count := 1) -> void:
	for i in count:
		await physics_frame
		me.controls_enabled = true
		me._physics_process(1.0/60.0)

func fresh(at: Vector3, other: Vector3) -> void:
	game.respawns.clear()
	me.respawn_at(at,0)
	foe.respawn_at(other,0)
	me.controls_enabled = true
	me.stickies = 2
	me.prefers_sticky = true
	me.grenade_cooldown = 0
	await physics_frame
	await physics_frame

func thrown() -> Frag:
	return me.active_grenades.values().back()

func sticking() -> void:
	await open(Matches.ORIGINAL,"Death Match")
	expect(me.grenades == 2 and me.stickies == 0 and not me.sticky_next(),"a normal life does not start with two frags")
	# One key throws, another picks which.
	me.controls_enabled = true
	me.perform_action("switch_grenade")
	expect(not me.sticky_next(),"switched to a sticky without having one")
	expect(me.take_item("stickies") and me.stickies == 2 and me.grenades == 2,"could not carry two of each")
	expect(not me.take_item("stickies") and not me.take_item("frags"),"took a third grenade")
	expect(not me.sticky_next(),"picking stickies up changed the grenade in hand")
	me.perform_action("switch_grenade")
	expect(me.sticky_next(),"could not switch to stickies")
	me.stickies = 0
	expect(not me.sticky_next(),"did not fall back to frags")
	me.grenades = 0
	me.stickies = 1
	me.prefers_sticky = false
	expect(me.sticky_next(),"did not fall back to stickies")
	# On a player: it rides along, then kills through a full shield.
	var spot := Vector3(21.4,.1,4)
	await fresh(spot,spot+Vector3(0,0,-6))
	me.throw_frag()
	expect(me.stickies == 1 and me.grenades == 2,"threw the wrong grenade")
	var bomb := thrown()
	for i in 60:
		if bomb.armed: break
		await tick()
	expect(bomb.host == foe,"did not stick to a player")
	expect(foe.shield == 80,"sticking alone did damage")
	var gap: float = bomb.global_position.distance_to(foe.global_position)
	foe.position += Vector3(-2,0,1)
	foe.rotation.y = 2.0
	await tick(2)
	expect(absf(bomb.global_position.distance_to(foe.global_position)-gap) < .02,"did not follow whoever it is on")
	await tick(roundi(Frag.STICKY_FUSE*60)-8)
	expect(foe.alive,"went off early")
	await tick(10)
	expect(not foe.alive and foe.death_cause == "sticky_grenade","someone stuck survived: %s" % foe.death_cause)
	expect(me.active_grenades.is_empty() and me.alive,"grenade left behind")
	# A level throw carries far enough to hit someone ten metres off.
	await fresh(Vector3(21.4,.1,8),Vector3(21.4,.1,-2))
	me.throw_frag()
	bomb = thrown()
	for i in 60:
		if bomb.armed: break
		await tick()
	expect(bomb.host == foe,"a level throw fell short of ten metres")
	await tick(110)
	# Its victim dying first drops it, still burning.
	await fresh(spot,spot+Vector3(0,0,-6))
	me.throw_frag()
	bomb = thrown()
	for i in 60:
		if bomb.armed: break
		await tick()
	foe.hurt(1000,1)
	var burning := bomb.fuse
	await tick(40)
	expect(bomb.host == null and bomb.resting and bomb.global_position.y < .3,"did not drop from a dead player")
	expect(bomb.fuse < burning-.5,"fuse started over")
	await tick(80)
	expect(me.active_grenades.is_empty(),"dropped grenade never went off")
	# And its victim leaving the match.
	await fresh(spot,spot+Vector3(0,0,-6))
	me.throw_frag()
	bomb = thrown()
	for i in 60:
		if bomb.armed: break
		await tick()
	game._remove_bot()
	await process_frame
	await tick(110)
	expect(me.active_grenades.is_empty(),"grenade outlived someone who left")
	game._add_bot()
	foe = game.actors.get_node("-2")
	foe.set_physics_process(false)
	for child in foe.get_children(): if child is Game.BotBrain: child.set_physics_process(false)
	# On a wall: it stays exactly where it hit, and splashes whoever is near.
	var wall := StaticBody3D.new()
	var box := CollisionShape3D.new()
	box.shape = BoxShape3D.new()
	box.shape.size = Vector3(8,6,.5)
	wall.add_child(box)
	wall.position = Vector3(21.4,3,-1)
	game.arena.add_child(wall)
	await fresh(spot,Vector3(18.9,.1,1))
	me.throw_frag()
	bomb = thrown()
	for i in 60:
		if bomb.armed: break
		await tick()
	expect(bomb.resting and bomb.facing.z > .9 and bomb.global_position.y > 1.0,"did not stick to a wall")
	var at := bomb.global_position
	await tick(60)
	expect(bomb.global_position == at,"slid down the wall")
	await tick(50)
	expect(foe.alive and foe.shield == 0 and foe.health == 40,"splash at %.1f/%.1f" % [foe.shield,foe.health])
	# A frag thrown after a sticky can go off first. Neither hides the other from clients.
	await fresh(spot,Vector3(-20,.1,8))
	me.throw_frag()
	var first: int = me.grenade_serial
	await tick(2)
	me._finish_frag(first+1,Vector3.ZERO)
	expect(not me.detonated.has(first) and me.detonated.has(first+1),"an earlier grenade was written off")
	# What clients are told is enough to rebuild it.
	var state: Array = thrown().state()
	expect(state[4] and state.size() == 8,"snapshot leaves out the sticky")
	await close()

## Routes come up on another thread, which fixed-FPS runs would outpace, so this waits in real time.
## Until this map's own are in, lookups use the last map's or give the world origin.
func routes_up(map: String) -> bool:
	var routes_until := Time.get_ticks_msec()+15000
	while NavigationServer3D.map_get_closest_point_owner(brain.navigation_map,Vector3.ZERO) != game.arena.get_node("BotNavigation").get_rid():
		if Time.get_ticks_msec() >= routes_until:
			expect(false,map+": bot routes never came up")
			return false
		await physics_frame
	return true

func pads(map: String) -> void:
	for mode: String in [Matches.modes(map)[0],Matches.ROCKETS_GRENADES,Matches.SHOTTIES_SWORDS]:
		await open(map,mode)
		if mode == Matches.modes(map)[0]: await routes_up(map)
		var kinds := {}
		var space: PhysicsDirectSpaceState3D = game.arena.get_world_3d().direct_space_state
		for key: String in game.arena.pickup_nodes:
			var item: Node3D = game.arena.pickup_nodes[key]
			var kind: String = item.get_meta("weapon")
			kinds[kind] = kinds.get(kind,0)+1
			if kind != "stickies" or mode != Matches.modes(map)[0]: continue
			# There is a floor under it, nothing in it, and a way there.
			var ground := space.intersect_ray(PhysicsRayQueryParameters3D.create(item.position,item.position+Vector3.DOWN*1.3,1))
			expect(not ground.is_empty(),"%s: %s floats" % [map,key])
			var ball := PhysicsShapeQueryParameters3D.new()
			ball.shape = SphereShape3D.new()
			ball.shape.radius = .5
			ball.transform.origin = item.position
			ball.collision_mask = 1
			expect(space.intersect_shape(ball).is_empty(),"%s: %s is inside something" % [map,key])
			var foot: Vector3 = item.position+Vector3.DOWN*.68
			var path := NavigationServer3D.map_get_path(brain.navigation_map,game.arena.spawn_transform(-1,0).origin,foot,true,3)
			expect(not path.is_empty() and path[-1].distance_to(foot) < 1.0,"%s: %s cannot be reached: %s for %s" % [map,key,path[-1] if not path.is_empty() else Vector3.INF,foot])
		print(map," / ",mode,": ",kinds)
		if mode == Matches.SHOTTIES_SWORDS: expect(not kinds.has("stickies"),map+": stickies in Shotties & Swords")
		else: expect(kinds.get("stickies",0) >= 2,map+": no stickies in "+mode)
		if mode == Matches.ROCKETS_GRENADES:
			for kind: String in kinds: expect(kind in ["stickies","frags","camo"],map+": found "+kind)
			for p in [me,foe]:
				expect(p.inventory == ["rocket","sword"] and p.weapon == "rocket" and p.grenades == 2 and p.stickies == 2,map+": wrong start")
			await round_of(map)
		await close()

func round_of(map: String) -> void:
	expect(game.teams.values() == [-1,-1],map+": not a free-for-all")
	# Running over a pad refills stickies only, and uses it up.
	var pad := ""
	for key: String in game.arena.pickup_nodes: if game.arena.pickup_nodes[key].get_meta("weapon") == "stickies": pad = key
	me.stickies = 0
	me.position = game.arena.pickup_nodes[pad].position+Vector3.DOWN*.62
	game._gather_supplies()
	expect(me.stickies == 2 and not game.arena.pickup_nodes[pad].visible,map+": stickies not picked up")
	var picks := []
	for distance in [12.0,5.0,3.0,5.0,12.0]:
		brain._pick_gun(distance)
		picks.append(foe.weapon)
	expect(picks == ["rocket","rocket","sword","sword","rocket"],map+": bot picked "+str(picks))
	# The fallen leave rockets to refill from, and no sword.
	foe.position = me.position
	foe.hurt(1000,1)
	expect(game.dropped.values().map(func(gun): return gun.kind) == ["rocket"],map+": wrong guns left behind")
	game.scores[1] = 24
	game.respawns.clear()
	foe.stickies = 0
	foe.respawn_at(me.position,0)
	expect(foe.stickies == 2 and foe.grenades == 2,map+": wrong respawn")
	foe.hurt(1000,1)
	expect(game.scores[1] == 25 and game.round_end > 0,map+": round did not end at 25")

## A bot left alone with someone uses its grenades as well as its rockets.
func bots() -> void:
	await open(Matches.ORIGINAL,Matches.ROCKETS_GRENADES)
	if not await routes_up(Matches.ORIGINAL):
		await close()
		return
	var threw := 0
	var causes := {}
	for life in 8:
		me.respawn_at(Vector3(21.4,.1,7),0)
		foe.respawn_at(Vector3(21.4,.1,-4),0)
		foe.set_physics_process(true)
		brain.set_physics_process(true)
		var before: int = foe.grenade_serial
		for i in 1200:
			if not me.alive: break
			if not foe.alive: foe.respawn_at(Vector3(21.4,.1,-4),0)
			me.shield = maxf(me.shield,20)
			await physics_frame
		threw += foe.grenade_serial-before
		expect(not me.alive,"bot never got its kill")
		causes[me.death_cause] = causes.get(me.death_cause,0)+1
	print("Bot kills: ",causes,", grenades thrown: ",threw)
	expect(threw > 0,"bots never threw a grenade")
	await close()

func buttons() -> void:
	# Someone whose saved buttons already use the new action's default keeps them.
	var old := Gamepad.DEFAULTS.duplicate(true)
	old.switch_grenade = []
	old.jump = [JOY_BUTTON_DPAD_LEFT,Gamepad.NONE]
	Gamepad.restore(old)
	expect(Gamepad.buttons.jump[0] == JOY_BUTTON_DPAD_LEFT and Gamepad.buttons.switch_grenade[0] == JOY_BUTTON_DPAD_RIGHT,"older saved buttons were lost")
	Gamepad.reset()

func run() -> void:
	game = Game.new()
	root.add_child(game)
	buttons()
	await sticking()
	for map: String in Matches.MAPS:
		expect(Matches.ROCKETS_GRENADES in Matches.modes(map),map+": mode missing")
		await pads(map)
	await bots()
	game.queue_free()
	# Audio playback is released on the mix thread, which fixed-FPS runs would outpace.
	var mix_until := Time.get_ticks_msec()+200
	while Time.get_ticks_msec() < mix_until: await process_frame
	for failure in failures: printerr(failure)
	print("Sticky grenades: ",failures.size()," failures")
	quit(int(not failures.is_empty()))
