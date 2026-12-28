extends SceneTree
## godot --headless --fixed-fps 60 --path . --script res://tests/shotgun.gd
## Deadly up close, and fading fast: prints and checks what one centred blast does at each distance.

const Pilot = preload("res://player.gd")
const FULL := 120.0
var failures: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func expect(ok: bool, message: String) -> void:
	if not ok: failures.append(message)

func pilot(id: int) -> Pilot:
	var p := Pilot.new()
	p.peer_id = id
	root.add_child(p)
	p.set_physics_process(false)
	return p

func check_reload(p: Pilot) -> void:
	p.give_weapon("shotgun")
	p.ammo.shotgun = 0
	p.reserve.shotgun = 4
	p.perform_action("reload")
	var first := p.reload_left
	p.weapons_tick(first-.01)
	expect(p.ammo.shotgun == 0 and p.reserve.shotgun == 4,"shell credited before insertion")
	p.weapons_tick(.01)
	expect(p.ammo.shotgun == 1 and p.reserve.shotgun == 3 and p.reload_left > 0,"first shell did not load alone")
	p.weapons_tick(Pilot.Moves.SHELL_TIME+.05)
	expect(p.ammo.shotgun == 2 and p.reserve.shotgun == 2,"second shell did not load alone")
	p.perform_action("fire")
	expect(p.ammo.shotgun == 1 and p.reload_left == 0 and p.reserve.shotgun == 2,"tap did not interrupt reload")
	p.perform_action("reload")
	p.perform_action("fire")
	expect(p.ammo.shotgun == 1 and p.reload_left == 0,"reload bypassed pump recovery")
	p.weapons_tick(p.cooldown)
	expect(p.ammo.shotgun == 0 and p.reserve.shotgun == 2,"tap lost during pump recovery")
	p.weapons_tick(p.cooldown)
	p.start_reload()
	p.perform_action("fire")
	p.weapons_tick(first)
	expect(p.ammo.shotgun == 0 and p.reserve.shotgun == 1 and p.cooldown > 0 and p.reload_left == 0,"empty tap did not fire first shell")
	p.weapons_tick(p.cooldown)
	p.reserve.shotgun = 3
	p.start_reload()
	p.flags = Pilot.S_SHOOT
	p.weapons_tick(first)
	p.flags = 0
	expect(p.ammo.shotgun == 0 and p.reserve.shotgun == 2 and p.reload_left == 0,"held fire did not interrupt on first shell")
	p.start_reload()
	p.weapons_tick(5)
	expect(p.ammo.shotgun == 2 and p.reserve.shotgun == 0 and p.reload_left == 0,"reload did not stop at empty reserve")
	p.reserve.shotgun = 10
	p.start_reload()
	p.weapons_tick(5)
	expect(p.ammo.shotgun == 8 and p.reserve.shotgun == 4 and p.reload_left == 0,"reload did not stop at capacity")
	p.equip("pistol")
	p.ammo.pistol = 1
	p.start_reload()
	p.perform_action("fire")
	expect(p.ammo.pistol == 1 and p.reload_left > 0,"magazine reload interrupted")
	p.weapons_tick(p.reload_left)
	expect(p.ammo.pistol == p.CAPACITY.pistol,"magazine no longer fills at once")

func run() -> void:
	var shooter := pilot(-1)
	check_reload(shooter)
	var target := pilot(-2)
	target.position = Vector3.ZERO
	var dealt := {}
	for gap in [1.5,2,3,4,5,6,7,8,10,12,15,20,25]:
		# More than anyone has, so a blast can be measured past the point where it kills.
		target.shield = 0
		target.health = 1000
		shooter.weapon = "shotgun"
		shooter.ammo.shotgun = 8
		shooter.position = Vector3(0,target.body_shape.position.y-shooter.camera.position.y,gap)
		await physics_frame
		await physics_frame
		shooter.fire_round()
		dealt[gap] = 1000.0-target.health
		print("%4.1f m: %5.1f damage, %d to kill" % [gap,dealt[gap],ceili(FULL/dealt[gap]) if dealt[gap] > 0 else 0])
	for gap in [1.5,2,3,4]: expect(dealt[gap] >= FULL,"no longer kills at %s m" % gap)
	expect(dealt[5] < FULL and dealt[6]*2 >= FULL,"should take two blasts at 5 and 6 m")
	expect(dealt[8]*2 < FULL and dealt[8]*3 >= FULL,"should take three blasts at 8 m")
	expect(dealt[10]*3 < FULL,"too strong at 10 m")
	expect(dealt[15] < 10 and dealt[15] > 0,"should only scratch at 15 m")
	for failure in failures: printerr(failure)
	print("Shotgun: ",failures.size()," failures")
	quit(int(not failures.is_empty()))
