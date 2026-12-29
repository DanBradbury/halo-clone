extends SceneTree
## godot --headless --fixed-fps 60 --path . --script res://tests/pistol.gd
## One shot per press: holding, quick clicking, reloading, and a bot's trigger finger.

const Pilot = preload("res://player.gd")
const Bots = preload("res://bots.gd")
const STEP := 1.0 / 60.0
var failures: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func expect(ok: bool, message: String) -> void:
	if not ok: failures.append(message)

func ready_pistol(p: Pilot, rounds := 12) -> void:
	p.equip("pistol")
	p.ammo.pistol = rounds
	p.reserve.pistol = 24
	p.cooldown = 0
	p.flags = 0

func ticks(p: Pilot, count: int) -> void:
	for tick in count: p.weapons_tick(STEP)

func run() -> void:
	var p := Pilot.new()
	p.peer_id = -1
	root.add_child(p)
	p.set_physics_process(false)
	await physics_frame

	# What collect_input does with a button: one action when it goes down, and a flag for as long as it is held.
	ready_pistol(p)
	p.flags = Pilot.S_SHOOT
	p.perform_action("fire")
	ticks(p,180)
	expect(p.ammo.pistol == 11,"held trigger fired %d shots" % (12-p.ammo.pistol))
	p.flags = 0
	ticks(p,5)
	p.perform_action("fire")
	ticks(p,1)
	expect(p.ammo.pistol == 10,"second press did not fire")

	# A trigger held through a switch to the pistol does not fire it.
	ready_pistol(p)
	p.flags = Pilot.S_SHOOT
	ticks(p,60)
	expect(p.ammo.pistol == 12,"trigger held from another gun fired the pistol")

	# Pressing faster than the gun recovers fires at its limit, and leaves at most one shot to come.
	ready_pistol(p)
	for tick in 60:
		if tick%4 == 0: p.perform_action("fire")
		ticks(p,1)
	expect(12-p.ammo.pistol == 5,"quick clicking fired %d shots in a second" % (12-p.ammo.pistol))
	ticks(p,60)
	expect(12-p.ammo.pistol <= 6,"presses piled up")

	# A press on the way into a reload is not saved for the end of it, and an empty gun reloads when pressed.
	ready_pistol(p,5)
	p.perform_action("fire")
	ticks(p,1)
	p.perform_action("fire")
	p.perform_action("reload")
	ticks(p,300)
	expect(p.ammo.pistol == 12,"a shot went off after reloading")
	ready_pistol(p,0)
	p.perform_action("fire")
	ticks(p,1)
	expect(p.reload_left > 0,"pressing fire on an empty pistol did not reload")

	# Other guns still fire for as long as the trigger is held.
	p.give_weapon("smg")
	p.cooldown = 0
	var before: int = p.ammo.smg
	p.flags = Pilot.S_SHOOT
	ticks(p,60)
	expect(before-p.ammo.smg > 8,"automatic weapon stopped firing while held")

	# Bots press for each shot.
	ready_pistol(p)
	var foe := Pilot.new()
	foe.peer_id = -2
	root.add_child(foe)
	foe.set_physics_process(false)
	p.position = Vector3(0,0,10)
	foe.position = Vector3.ZERO
	await physics_frame
	var bot := Bots.new()
	bot.actor = p
	bot.target = foe
	bot.set_difficulty("Insane")
	for tick in 60:
		p.flags = 0
		var aim: Vector3 = foe.global_position+Vector3.UP*foe.body_shape.position.y-p.eye()
		p.pitch = atan2(aim.y,Vector2(aim.x,aim.z).length())
		bot._attack()
		ticks(p,1)
	expect(12-p.ammo.pistol >= 3,"bot fired only %d shots in a second" % (12-p.ammo.pistol))
	bot.free()

	for message in failures: printerr(message)
	print("Pistol trigger ","passed" if failures.is_empty() else "failed")
	quit(int(not failures.is_empty()))
