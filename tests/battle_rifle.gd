extends SceneTree
## godot --headless --fixed-fps 60 --path . --script res://tests/battle_rifle.gd
const Player = preload("res://player.gd")
const STEP := 1.0 / 60.0

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var pilot := Player.new()
	pilot.name = "-1"
	pilot.peer_id = -1
	root.add_child(pilot)
	pilot.set_physics_process(false)
	await physics_frame
	var shots: Array[int] = []
	pilot.flags = Player.S_SHOOT
	for tick in 340:
		var before: int = pilot.ammo.br
		pilot.weapons_tick(STEP)
		if pilot.ammo.br < before: shots.append(tick)
		if pilot.ammo.br == 0: break
	var passed := shots.size() == 36
	for index in range(1, shots.size()):
		var interval := 21 if index % 3 == 0 else 4
		passed = passed and shots[index] - shots[index - 1] == interval

	pilot.flags = 0
	pilot.cooldown = 0
	pilot.ammo.br = 4
	pilot.perform_action("fire")
	for tick in 60: pilot.weapons_tick(STEP)
	passed = passed and pilot.ammo.br == 1
	pilot.perform_action("fire")
	for tick in 10: pilot.weapons_tick(STEP)
	passed = passed and pilot.ammo.br == 0 and pilot.burst_left == 0
	if not passed: printerr("Unexpected BR shot ticks or tap behavior: ",shots)
	print("Battle Rifle cadence ", "passed" if passed else "failed")
	quit(int(not passed))
