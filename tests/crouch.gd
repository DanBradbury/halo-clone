extends SceneTree
## godot --headless --fixed-fps 60 --path . --script res://tests/crouch.gd

const Pilot = preload("res://player.gd")
const STEP := 1.0/60.0
var pilot := Pilot.new()
var roof: StaticBody3D
var failures: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func expect(condition: bool, message: String) -> void:
	if not condition: failures.append(message)

func solid(at: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.position = at
	root.add_child(body)
	return body

func step(low: bool) -> void:
	pilot.flags = Pilot.S_CROUCH if low else 0
	await physics_frame
	pilot.simulate(STEP)
	pilot.avatar.pose(STEP,Vector3.ZERO,pilot.is_on_floor(),pilot.lowered(),false,0,"br",0)

func place() -> void:
	pilot.wish = Vector2.ZERO
	pilot._spawn(Vector3(0,.02,0),0)
	for tick in 5: await step(false)

## The eye moves a little each tick, always the same way, and takes about CROUCH_TIME over it.
func check_ease(low: bool) -> void:
	var goal := (Pilot.CROUCH_HEIGHT if low else Pilot.HEIGHT)-.21
	var way := -1.0 if low else 1.0
	var ticks := 0
	while ticks < 60 and not is_equal_approx(pilot.camera.position.y,goal):
		var before := pilot.camera.position.y
		await step(low)
		var moved := (pilot.camera.position.y-before)*way
		expect(moved > 0 and moved < .12,"Eye moved %.3f m in one tick" % moved)
		expect(pilot.is_on_floor() and absf(pilot.position.y) < .02,"Feet left the ground at %s" % pilot.position)
		var crown: float = pilot.to_local(pilot.avatar.head.global_transform*Pilot.HEAD_CENTER).y
		expect(crown < pilot.capsule.height and crown > pilot.capsule.height*.75,"Head at %.2f m in a body %.2f m tall" % [crown,pilot.capsule.height])
		ticks += 1
	expect(absf(ticks*STEP-Pilot.CROUCH_TIME) < .035,"%s took %d ticks" % ["Crouching" if low else "Standing",ticks])

func check_turnaround() -> void:
	await place()
	for tick in 6: await step(true)
	var partway := pilot.camera.position.y
	expect(partway > Pilot.CROUCH_HEIGHT-.1 and partway < Pilot.HEIGHT-.3,"A short press got to %.2f m" % partway)
	await step(false)
	expect(pilot.camera.position.y > partway and pilot.camera.position.y < partway+.12,"Letting go partway jumped to %.2f m" % pilot.camera.position.y)
	for tick in 10: await step(false)
	expect(pilot.stance == 0,"Did not get back up")

## In the air the eye keeps its path while the feet come up, and tapping crouch cannot climb.
func check_air() -> void:
	var paths := []
	for kind in ["plain","tuck","tap"]:
		await place()
		pilot.jump_queued = true
		var path := []
		var feet := 0.0
		for tick in 70:
			await step((kind == "tuck" and tick > 5) or (kind == "tap" and tick > 5 and tick%6 < 3))
			path.append(pilot.eye().y)
			feet = maxf(feet,pilot.position.y)
		paths.append(path)
		if kind != "plain":
			var lift := Pilot.HEIGHT-Pilot.CROUCH_HEIGHT
			expect(feet > 2.9 and feet < 2.35+lift,"Feet reached %.2f m with a %s" % [feet,kind])
			for tick in path.size():
				expect(absf(path[tick]-paths[0][tick]) < .02,"The %s moved the eye %.2f m at tick %d" % [kind,path[tick]-paths[0][tick],tick])

func check_roof() -> void:
	await place()
	for tick in 20: await step(true)
	roof = solid(Vector3(0,1.6,0),Vector3(4,.4,4))
	await physics_frame
	for tick in 30: await step(false)
	expect(pilot.stance == 1,"Rose to %.2f under a low roof" % pilot.capsule.height)
	roof.free()
	for tick in 4: await step(false)
	expect(pilot.stance > 0 and pilot.stance < 1,"Did not start to rise once clear")
	roof = solid(Vector3(0,1.9,0),Vector3(4,.2,4))
	await physics_frame
	for tick in 30: await step(false)
	expect(pilot.stance == 1,"Stayed half up under a roof")
	roof.free()

## Walking speed follows the body down rather than dropping at once.
func check_speed() -> void:
	await place()
	pilot.wish = Vector2.UP
	for tick in 30: await step(false)
	var run_speed := pilot.velocity.length()
	for tick in 4: await step(true)
	expect(pilot.velocity.length() > Pilot.RUN*.7,"Slowed to %.1f m/s at once" % pilot.velocity.length())
	for tick in 20: await step(true)
	expect(is_equal_approx(run_speed,Pilot.RUN) and is_equal_approx(pilot.velocity.length(),Pilot.CROUCH_SPEED),"Settled at %.2f m/s" % pilot.velocity.length())

func run() -> void:
	solid(Vector3(0,-.5,0),Vector3(100,1,100))
	pilot.peer_id = -1
	root.add_child(pilot)
	pilot.set_physics_process(false)
	await place()
	await check_ease(true)
	await check_ease(false)
	await check_turnaround()
	await check_air()
	await check_roof()
	await check_speed()
	for failure in failures: printerr(failure)
	print("crouch: %s" % ("ok" if failures.is_empty() else "%d failed" % failures.size()))
	quit(0 if failures.is_empty() else 1)
