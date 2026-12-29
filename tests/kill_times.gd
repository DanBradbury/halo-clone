extends SceneTree
## godot --headless --fixed-fps 60 --path . --script res://tests/kill_times.gd
## Prints how long each weapon takes to kill a standing player with full shield and health when nothing misses,
## from the first pull of the trigger, and checks the order the guns are meant to come in.

const Pilot = preload("res://player.gd")
const STEP := 1.0/60.0
const NEVER := 99.0
var failures: Array[String] = []
var shooter: Pilot
var target: Pilot

func _initialize() -> void:
	run.call_deferred()

func expect(ok: bool, message: String) -> void:
	if not ok: failures.append(message)

func pilot(id: int) -> Pilot:
	var p := Pilot.new()
	p.name = str(id)
	p.peer_id = id
	root.add_child(p)
	p.set_physics_process(false)
	return p

## Seconds from the first shot to the kill, firing at the head or the body from `gap` metres.
func measure(gun: String, gap: float, head := false) -> float:
	await physics_frame
	if target.ragdoll:
		target.ragdoll.free()
		target.ragdoll = null
	shooter._spawn(Vector3(0,.02,gap),0)
	target._spawn(Vector3(0,.02,0),PI)
	shooter.team = -1
	target.team = -1
	for i in 30:
		await physics_frame
		shooter.simulate(STEP)
		target.simulate(STEP)
	if gun != "melee": shooter.give_weapon(gun)
	shooter.cooldown = 0
	var height: float = target.capsule.height*.9 if head else target.body_shape.position.y
	for tick in 300:
		var line := target.global_position+Vector3.UP*height-shooter.eye()
		shooter.pitch = atan2(line.y,Vector2(line.x,line.z).length())
		shooter.camera.rotation.x = shooter.pitch
		if gun == "melee":
			if shooter.melee_rest <= 0: shooter.perform_action("melee")
		elif gun in Pilot.SEMI_AUTO:
			if shooter.cooldown <= .000001: shooter.perform_action("fire")
		else:
			shooter.flags = Pilot.S_SHOOT
		shooter.weapons_tick(STEP)
		shooter.rockets_tick(STEP)
		if gun in ["sword","melee"]: shooter.simulate(STEP)
		if not target.alive:
			shooter.flags = 0
			return tick*STEP
		await physics_frame
	shooter.flags = 0
	return NEVER

func run() -> void:
	var ground := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	collider.shape = BoxShape3D.new()
	collider.shape.size = Vector3(200,1,200)
	collider.position.y = -.5
	ground.add_child(collider)
	root.add_child(ground)
	shooter = pilot(-1)
	target = pilot(-2)
	await physics_frame
	var best := {}
	var worst := {}
	for gun in ["sniper","smg","br","pistol"]:
		best[gun] = await measure(gun,12,true)
		worst[gun] = await measure(gun,12)
		print("%-9s headshots %.2f s, body shots %.2f s" % [gun,best[gun],worst[gun]])
	for test in [["shotgun",3.0],["shotgun",6.0],["shotgun",8.0],["shotgun",10.0],["sword",1.5],["sword",8.0],
			["rocket",3.0],["rocket",14.0],["repeater",10.0],["crystal",3.0],["crystal",14.0],["melee",2.0]]:
		var time := await measure(test[0],test[1])
		print("%-9s at %4.1f m %.2f s" % [test[0],test[1],time])
		expect(time < NEVER,"%s never killed" % test[0])
	for times: Dictionary in [best,worst]:
		expect(times.pistol >= times.br+.15,"The pistol kills in %.2f s, too close to the battle rifle's %.2f s" % [times.pistol,times.br])
		expect(times.smg < times.br,"The SMG is slower than the battle rifle")
		expect(times.sniper < times.smg,"The sniper is slower than the SMG")
		expect(times.pistol < 2.5,"The pistol takes too long to kill")
	# Aim should matter more than the choice of starting gun.
	expect(best.pistol < worst.br,"Pistol headshots lose to battle rifle body shots")
	for failure in failures: printerr(failure)
	print("Kill times ","passed" if failures.is_empty() else "failed")
	quit(int(not failures.is_empty()))
