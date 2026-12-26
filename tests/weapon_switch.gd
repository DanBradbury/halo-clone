extends SceneTree
## godot --headless --fixed-fps 60 --path . --script res://tests/weapon_switch.gd
## One press always switches guns, as soon as the shot under way is over, and never speeds a gun up.

const Player = preload("res://player.gd")
const STEP := 1.0 / 60.0
var failures: Array[String] = []
var pilot

func _initialize() -> void:
	run.call_deferred()

func expect(ok: bool, message: String) -> void:
	if not ok: failures.append(message)

func ticks(count: int) -> void:
	for i in count: pilot.weapons_tick(STEP)

## A rested pilot holding the first of two guns.
func arm(first: String, second: String) -> void:
	pilot.flags = 0
	ticks(120)
	pilot.reset_loadout()
	pilot.inventory = [first,second]
	pilot.equip(first)
	pilot.cooldown = 0

func run() -> void:
	pilot = Player.new()
	pilot.name = "-1"
	pilot.peer_id = -1
	root.add_child(pilot)
	pilot.set_physics_process(false)
	await physics_frame
	# A single shot is over at once.
	for gun in ["sniper","shotgun","pistol","smg"]:
		arm(gun,"br")
		pilot.perform_action("fire")
		expect(pilot.ammo[gun] == Player.CAPACITY[gun]-1,gun+": did not fire")
		pilot.perform_action("swap_weapon")
		expect(pilot.weapon == "br",gun+": switch waited after the shot")
		pilot.perform_action("fire")
		ticks(10)
		expect(pilot.ammo.br == 36,gun+": the next gun fired before it was up")
		ticks(6)
		pilot.perform_action("fire")
		ticks(1)
		expect(pilot.ammo.br < 36,gun+": the next gun was not ready in time")
	# A burst is finished first, and two presses during it are still one switch.
	arm("br","pistol")
	pilot.perform_action("fire")
	ticks(1)
	pilot.perform_action("swap_weapon")
	pilot.perform_action("swap_weapon")
	expect(pilot.weapon == "br" and pilot.burst_left == 2,"burst cut short")
	ticks(9)
	expect(pilot.weapon == "pistol" and pilot.ammo.br == 33,"no switch right after the burst")
	ticks(60)
	expect(pilot.weapon == "pistol","switched back on its own")
	# So is a melee swing.
	arm("br","pistol")
	pilot.perform_action("melee")
	ticks(1)
	pilot.perform_action("swap_weapon")
	expect(pilot.weapon == "br","melee swing cut short")
	ticks(38)
	expect(pilot.weapon == "pistol","press during a melee swing was lost")
	# Switching away and back with the trigger held does not beat the gun's own rate of fire.
	arm("sniper","shotgun")
	pilot.perform_action("fire")
	pilot.perform_action("swap_weapon")
	pilot.perform_action("swap_weapon")
	expect(pilot.weapon == "sniper","second press was lost")
	pilot.flags = Player.S_SHOOT
	ticks(52)
	expect(pilot.ammo.sniper == 3,"switching skipped the sniper's recovery")
	ticks(4)
	expect(pilot.ammo.sniper == 2,"sniper recovered too slowly")
	# A new life starts with rested guns.
	pilot.reset_loadout()
	expect(pilot.gun_rest.is_empty() and not pilot.swap_wanted,"recovery outlived the pilot")
	for failure in failures: printerr(failure)
	print("Weapon switch: ",failures.size()," failures")
	quit(int(not failures.is_empty()))
