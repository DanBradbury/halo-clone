extends SceneTree
## godot --headless --fixed-fps 60 --path . --script res://tests/melee.gd
## A blow must reach a little way out, take two hits to kill, finish a broken shield, and respect walls and teams.

const Pilot = preload("res://player.gd")
const STEP := 1.0/60.0
var failures: Array[String] = []
var attacker: Pilot
var target: Pilot

func _initialize() -> void:
	run.call_deferred()

func expect(condition: bool, message: String) -> void:
	if not condition: failures.append(message)

func pilot(id: int) -> Pilot:
	var p := Pilot.new()
	p.peer_id = id
	root.add_child(p)
	p.set_physics_process(false)
	return p

func solid(at: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	collider.shape = BoxShape3D.new()
	collider.shape.size = size
	collider.position = at
	body.add_child(collider)
	root.add_child(body)
	return body

## The attacker looks along -Z. The target stands `gap` metres off, `bearing` radians to the side, facing the attacker unless turned away.
func face_off(gap: float, bearing := 0.0, turned := false) -> void:
	attacker._spawn(Vector3(0,.02,0),0)
	target._spawn(Vector3(sin(bearing)*gap,.02,-cos(bearing)*gap),0.0 if turned else PI)
	attacker.team = -1
	target.team = -1
	await tick(30)

func tick(count: int) -> void:
	for i in count:
		await physics_frame
		for p in [attacker,target]:
			if p.alive:
				p.simulate(STEP)
				p.weapons_tick(STEP)

func lost() -> float:
	return 120.0-target.shield-target.health

func run() -> void:
	solid(Vector3(0,-.5,0),Vector3(200,1,200))
	attacker = pilot(-1)
	target = pilot(-2)
	await physics_frame
	for gap in [1.0,2.0,3.0,4.0]:
		await face_off(gap)
		attacker.perform_action("melee")
		await tick(32)
		expect(is_equal_approx(lost(),70),"A blow from %.1f m took %.0f" % [gap,lost()])
		var between := attacker.position.distance_to(target.position)
		expect(between > .66 and between < 3.0,"After a blow from %.1f m they stood %.2f m apart" % [gap,between])
		expect(attacker.position.y < .1,"The lunge from %.1f m left the ground" % gap)
	await face_off(5.5)
	attacker.perform_action("melee")
	await tick(32)
	expect(lost() == 0 and attacker.position.length() < .5,"A blow landed from 5.5 m")
	await face_off(3.8,.6)
	attacker.perform_action("melee")
	await tick(32)
	expect(lost() == 0,"A blow landed on someone far off to the side")
	# Two blows, the second pressed early.
	await face_off(2.0)
	attacker.perform_action("melee")
	await tick(34)
	expect(target.alive,"One blow killed through a full shield")
	attacker.perform_action("melee")
	var ticks := 34
	while target.alive and ticks < 120:
		await tick(1)
		ticks += 1
	print("Beatdown: two blows in %.2f s" % (ticks*STEP))
	expect(ticks < 70,"Two blows took %.2f s" % (ticks*STEP))
	# One blow finishes a broken shield, straight out of a rifle burst.
	await face_off(3.0)
	target.shield = 0
	target.recovery = 9
	attacker.cooldown = Pilot.BR_RECOVERY
	attacker.perform_action("melee")
	await tick(20)
	expect(not target.alive and target.death_cause == "melee","A blow after a burst did not finish an unshielded target")
	await face_off(2.0,0,true)
	attacker.perform_action("melee")
	await tick(24)
	expect(not target.alive,"A blow from behind did not kill")
	await face_off(2.0)
	attacker.team = 1
	target.team = 1
	attacker.perform_action("melee")
	await tick(24)
	expect(lost() == 0,"A blow hurt a teammate")
	var wall := solid(Vector3(0,1.5,-1.2),Vector3(4,3,.2))
	await face_off(2.4)
	attacker.perform_action("melee")
	await tick(32)
	expect(lost() == 0,"A blow went through a wall")
	wall.queue_free()
	# An airborne target can be hit without sending anyone flying.
	await face_off(2.5)
	target.velocity.y = Pilot.JUMP_SPEED
	target.position.y = .3
	await tick(4)
	attacker.perform_action("melee")
	var peak := 0.0
	for i in 60:
		await tick(1)
		peak = maxf(peak,attacker.position.y)
	expect(lost() > 0 and peak < 2.3,"Against a jumping target: took %.0f, rose %.1f m" % [lost(),peak])
	for failure in failures: printerr(failure)
	print("Melee: ",failures.size()," failures")
	quit(int(not failures.is_empty()))
