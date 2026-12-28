extends SceneTree
## Run the same pose solver used by players and bots, with the actor moving over flat ground.

const Soldier = preload("res://player/soldier.gd")
const Pilot = preload("res://player.gd")
const STEP := 1.0/60.0
var failures: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func expect(ok: bool, message: String) -> void:
	if not ok and message not in failures: failures.append(message)

func run() -> void:
	var runner := Soldier.new()
	var other := Soldier.new()
	for body in [runner,other]:
		root.add_child(body)
		body.build(Color("#56769a"),false)
	for i in 2:
		expect(runner.toes[i].position.is_equal_approx(other.toes[i].position) and runner.toes[i].position.z < -.1,
			"Cached boots must flex at the same point on the sole")
	for i in 24:
		check_run(runner,Vector3.FORWARD.rotated(Vector3.UP,TAU*i/24.0))
	for message in failures: push_error(message)
	print("Locomotion: %d failures" % failures.size())
	quit(int(not failures.is_empty()))

func check_run(body: Soldier, direction: Vector3) -> void:
	body.reset_pose()
	var velocity := direction*Pilot.RUN
	var planted := [0,0]
	var flight := 0
	# The toe pivot is 22 mm above the floor with the sole flat.
	var last_ball := [Vector3.ZERO,Vector3.ZERO]
	for tick in 180:
		body.position += velocity*STEP
		body.pose(STEP,velocity,true,false,false,0,"br",0)
		if tick < 60: continue
		expect(body.travel.dot(direction) > .99,"Legs cycle against the direction of travel")
		var airborne := true
		for i in 2:
			var ankle: Node3D = body.legs[i][2]
			var target: Vector4 = body.shown[i]
			expect(ankle.global_transform.is_finite(),"Invalid boot transform")
			var error := body.to_local(ankle.global_position).distance_to(Vector3(target.x,target.y,target.z))
			expect(error < .002,"Leg reached its extension limit running %s" % direction)
			var guard := body.kneecaps[i]
			expect(guard.global_position.is_equal_approx(body.legs[i][1].global_position),"Knee guard came loose")
			var ball := body.toes[i].global_position
			if ball.y < .0221:
				airborne = false
				planted[i] += 1
				if last_ball[i].y < .0221 and tick > 60:
					expect(ball.distance_to(last_ball[i]) < .003,"Planted boot skated running %s" % direction)
			last_ball[i] = ball
		if airborne: flight += 1
		var wrist := body.weapon_mount.to_local(body.arms[0][2].global_position)
		expect(wrist.distance_to(Soldier.Moves.SUPPORT.br) < .001,"Hand left the rifle running %s" % direction)
	expect(planted.min() > 10 and flight > 10,"Missing stance or flight running %s" % direction)
