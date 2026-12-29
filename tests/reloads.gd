extends SceneTree
## godot --headless --fixed-fps 60 --path . --script res://tests/reloads.gd
## Reloads that start by themselves, load round by round, and stop on a click.
## The rocket launcher and sniper reload by themselves after the last loaded round, while there is spare ammo.

const Pilot = preload("res://player.gd")
const Bots = preload("res://bots.gd")
const Moves = preload("res://player/moves.gd")
const STEP := 1.0 / 60.0
var failures: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func expect(ok: bool, message: String) -> void:
	if not ok: failures.append(message)

func ready_gun(p: Pilot, gun: String, rounds: int, stock: int) -> void:
	p.inventory = [gun,"br"]
	p.equip(gun)
	p.ammo[gun] = rounds
	p.reserve[gun] = stock
	p.cooldown = 0
	p.melee_rest = 0
	p.gun_rest.clear()

func ticks(p: Pilot, seconds: float) -> void:
	for tick in ceili(seconds/STEP): p.weapons_tick(STEP)

func hold(p: Pilot, down: bool) -> void:
	p.flags = Pilot.S_SHOOT if down else 0
	if down: p.perform_action("fire")

## Only the missing rocket goes in, and the launcher comes down as soon as it has.
func check_rocket_count(p: Pilot) -> void:
	ready_gun(p,"rocket",1,6)
	p.perform_action("reload")
	ticks(p,.70)
	expect(p.ammo.rocket == 1,"rocket counted before it was seated")
	ticks(p,.15)
	expect(p.ammo.rocket == 2 and p.reserve.rocket == 5 and p.reload_left > 0,"rocket not counted once seated")
	ticks(p,.40)
	expect(p.reload_left == 0 and p.reserve.rocket == 5,"one missing rocket took longer than one rocket")
	ready_gun(p,"rocket",0,6)
	p.perform_action("reload")
	ticks(p,1.0)
	expect(p.ammo.rocket == 1 and p.reload_left > 0,"rockets did not load one at a time")
	ticks(p,1.0)
	expect(p.ammo.rocket == 2 and p.reload_left > 0,"second rocket did not follow the first")
	ticks(p,.15)
	expect(p.reload_left == 0 and p.reserve.rocket == 4,"two rockets took longer than before")
	# One long tick gives the same result.
	ready_gun(p,"rocket",0,6)
	p.perform_action("reload")
	p.weapons_tick(5)
	expect(p.ammo.rocket == 2 and p.reserve.rocket == 4 and p.reload_left == 0,"a long tick loaded the wrong number")

## A click ends the reload without a shot. The next one fires, but not before the gun is down.
func check_cut_short(p: Pilot, gun: String) -> void:
	var first := Moves.duration(gun)
	ready_gun(p,gun,0,8)
	p.perform_action("reload")
	ticks(p,.3)
	hold(p,true)
	ticks(p,STEP*3)
	hold(p,false)
	expect(p.reload_left > 0,gun+": click stopped the reload of an empty gun")
	ticks(p,first-.3)
	expect(p.ammo[gun] == 1 and p.reload_left > 0,gun+": first round not in")
	# Held down, this one press never fires.
	hold(p,true)
	expect(p.reload_left == 0 and p.ammo[gun] == 1,gun+": click fired instead of ending the reload")
	ticks(p,1.5)
	expect(p.ammo[gun] == 1 and p.reload_left == 0,gun+": holding the click fired")
	hold(p,false)
	ticks(p,STEP*2)
	hold(p,true)
	hold(p,false)
	expect(p.ammo[gun] == 0,gun+": second click did not fire")
	# A second click on the way down waits for the gun.
	ready_gun(p,gun,1,8)
	p.perform_action("reload")
	ticks(p,.2)
	hold(p,true)
	hold(p,false)
	ticks(p,.1)
	hold(p,true)
	hold(p,false)
	ticks(p,Moves.LOWER_TIME-.1-STEP*3)
	expect(p.ammo[gun] == 1,gun+": fired before the gun was down")
	ticks(p,STEP*5)
	expect(p.ammo[gun] == 0,gun+": click on the way down was lost")
	# A remote player's held button is reported after the press itself.
	ready_gun(p,gun,1,8)
	p.perform_action("reload")
	ticks(p,.2)
	p.perform_action("fire")
	ticks(p,.05)
	p.flags = Pilot.S_SHOOT
	ticks(p,1.0)
	expect(p.ammo[gun] == 1,gun+": late button report fired")
	p.flags = 0

func check_bot(p: Pilot, foe: Pilot, gun: String) -> void:
	ready_gun(p,gun,0,8)
	p.position = Vector3(0,0,8)
	foe.position = Vector3.ZERO
	await physics_frame
	var bot := Bots.new()
	bot.actor = p
	bot.target = foe
	bot.set_difficulty("Insane")
	var shots := 0
	for tick in 180:
		p.flags = 0
		var aim: Vector3 = foe.global_position+Vector3.UP*foe.body_shape.position.y-p.eye()
		p.pitch = atan2(aim.y,Vector2(aim.x,aim.z).length())
		bot._attack()
		var before: int = p.ammo[gun]
		ticks(p,STEP)
		if p.ammo[gun] < before: shots += 1
	bot.free()
	p.flags = 0
	expect(shots >= 2,"%s: bot fired %d shots in three seconds from empty" % [gun,shots])

func run() -> void:
	var p := Pilot.new()
	p.peer_id = -1
	root.add_child(p)
	p.set_physics_process(false)
	await physics_frame
	for gun: String in ["rocket","sniper"]:
		var full: int = p.CAPACITY[gun]
		var length := Moves.duration(gun)+(Moves.ROCKET_TIME if gun == "rocket" else 0.0)

		# One click each time, and nothing else pressed.
		ready_gun(p,gun,2,full+1)
		p.perform_action("fire")
		ticks(p,p.INTERVAL[gun]+.1)
		expect(p.ammo[gun] == 1 and p.reload_left == 0,gun+": reloaded with a round still loaded")
		p.perform_action("fire")
		ticks(p,STEP)
		expect(p.ammo[gun] == 0 and p.reload_left > 0,gun+": last round did not start a reload")
		ticks(p,length)
		expect(p.ammo[gun] == full and p.reserve[gun] == 1 and p.reload_left == 0,gun+": reload did not fill the gun")

		# Fewer spare rounds than the gun holds, then none.
		ready_gun(p,gun,1,1)
		p.perform_action("fire")
		ticks(p,length+.1)
		expect(p.ammo[gun] == 1 and p.reserve[gun] == 0,gun+": did not load the only spare round")
		p.perform_action("fire")
		ticks(p,2.0)
		expect(p.ammo[gun] == 0 and p.reload_left == 0,gun+": reloaded with no spare ammo")
		# Finding ammo for the empty gun loads it.
		p.reserve[gun] = full
		ticks(p,length+.1)
		expect(p.ammo[gun] == full,gun+": new ammo was not loaded")

		# A blow stops the reload. It starts again once the swing is over.
		ready_gun(p,gun,1,full)
		p.perform_action("fire")
		ticks(p,.2)
		p.perform_action("melee")
		ticks(p,.3)
		expect(p.melee_rest > 0 and p.reload_left == 0,gun+": reloaded in the middle of a swing")
		ticks(p,.6)
		expect(p.reload_left > 0,gun+": did not reload after a swing")

		# Switching away also stops it, and it starts again when the gun comes back out.
		ready_gun(p,gun,1,full)
		p.perform_action("fire")
		ticks(p,.2)
		p.perform_action("swap_weapon")
		ticks(p,1.0)
		expect(p.weapon == "br" and p.reload_left == 0 and p.ammo[gun] == 0,gun+": reload followed the switch")
		p.perform_action("swap_weapon")
		ticks(p,length+.1)
		expect(p.weapon == gun and p.ammo[gun] == full,gun+": did not reload when drawn empty")
	check_rocket_count(p)
	for gun: String in ["shotgun","rocket"]: check_cut_short(p,gun)
	var foe := Pilot.new()
	foe.peer_id = -2
	root.add_child(foe)
	foe.set_physics_process(false)
	for gun: String in ["shotgun","rocket"]: await check_bot(p,foe,gun)
	for message in failures: printerr(message)
	print("Reloads ","passed" if failures.is_empty() else "failed")
	quit(int(not failures.is_empty()))
