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
	check_stand(runner)
	for i in 8:
		check_crouch(runner,Vector3.FORWARD.rotated(Vector3.UP,TAU*i/8.0))
	check_gun(runner)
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
		body.pose(STEP,velocity,true,0.0,false,0,"br",0)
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

func bend(body: Soldier, i: int) -> float:
	var knee: Vector3 = body.legs[i][1].position
	return rad_to_deg(PI-(body.legs[i][0].position-knee).angle_to(body.legs[i][2].position-knee))

func check_stand(body: Soldier) -> void:
	body.reset_pose()
	for tick in 60: body.pose(STEP,Vector3.ZERO,true,0.0,false,0,"br",0)
	for i in 2: expect(bend(body,i) > 8 and bend(body,i) < 32,"Standing with a knee bent %d degrees" % bend(body,i))
	expect(absf(body.legs[0][2].global_position.x-body.legs[1][2].global_position.x) > .3,"Standing with the boots together")

func check_crouch(body: Soldier, direction: Vector3) -> void:
	for moving in [false,true]:
		body.reset_pose()
		var velocity := direction*Pilot.CROUCH_SPEED*float(moving)
		for tick in 150:
			body.position += velocity*STEP
			body.pose(STEP,velocity,true,1.0,false,0,"br",0)
			if tick < 60: continue
			for i in 2: expect(body.legs[i][1].global_position.y > .02,"Knee sank into the floor crouching %s" % velocity)

## The gun is carried low on a run and level on a sidestep, and a shot brings it straight back up.
func check_gun(body: Soldier) -> void:
	var dip := func(velocity: Vector3, ticks: int) -> float:
		for tick in ticks:
			body.position += velocity*STEP
			body.pose(STEP,velocity,true,0.0,false,0,"br",0)
		return -(-body.weapon_mount.global_basis.z).y
	body.reset_pose()
	expect(dip.call(Vector3.RIGHT*Pilot.RUN,60) < .1,"Gun dropped on a sidestep")
	expect(dip.call(Vector3.FORWARD*Pilot.RUN,60) > .2,"Gun stayed level on a run")
	body.play_action("br")
	expect(dip.call(Vector3.FORWARD*Pilot.RUN,8) < .1,"Gun was slow to come up")
	# Only players in a match tire of aiming at nothing.
	expect(dip.call(Vector3.ZERO,240) < .1,"A posed figure lowered its gun")
	body.relaxes = true
	expect(dip.call(Vector3.ZERO,60) < .1,"Gun sank at once")
	expect(dip.call(Vector3.ZERO,180) > .3,"Gun stayed up with nothing to shoot at")
	body.play_action("br")
	expect(dip.call(Vector3.ZERO,10) < .15,"Gun was slow to come up from rest")
	body.relaxes = false
