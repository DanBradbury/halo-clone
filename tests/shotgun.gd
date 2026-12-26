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

func run() -> void:
	var shooter := pilot(-1)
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
