extends SceneTree
## godot --headless --fixed-fps 60 --path . --script res://tests/sword_lunge.gd
## A lunge must reach an airborne target without throwing the attacker across, or out of, the map.

const Pilot = preload("res://player.gd")
const STEP := 1.0/60.0
var failures: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func pilot(id: int) -> Pilot:
	var p := Pilot.new()
	p.peer_id = id
	root.add_child(p)
	p.set_physics_process(false)
	return p

func run() -> void:
	var ground := StaticBody3D.new()
	var slab := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200,1,200)
	slab.shape = box
	slab.position.y = -.5
	ground.add_child(slab)
	root.add_child(ground)
	var attacker := pilot(-1)
	var target := pilot(-2)
	await physics_frame
	# Target height, gap and rise speed; whether the attacker is jumping; whether the hit should land.
	for case: Array in [[0.0,6.0,0.0,false,true],[1.6,6.0,2.0,false,true],[2.2,3.0,0.0,false,true],[2.2,.4,1.0,false,true],
			[1.2,2.0,4.0,true,true],[2.2,8.0,0.0,true,true],[0.0,6.0,-1.0,false,false]]:
		attacker._spawn(Vector3(0,.02,0),0)
		target._spawn(Vector3(0,.02+case[0],-case[1]),0)
		for i in 3:
			await physics_frame
			attacker.simulate(STEP)
		if case[3]: attacker.velocity = Vector3(0,Pilot.JUMP_SPEED,-Pilot.RUN)
		attacker.dash_target = target
		attacker.dash_kind = "sword"
		attacker.dash_age = 0.0
		attacker.dash_left = Pilot.LUNGE.sword.time
		target.velocity = Vector3(0,case[2],0)
		var peak := 0.0
		var hit := false
		for i in 150:
			await physics_frame
			# The last case is killed by someone else in the middle of the lunge.
			if i == 5 and not case[4]: target.alive = false
			if case[0] > 0 and target.alive: target.simulate(STEP)
			attacker.simulate(STEP)
			hit = hit or (case[4] and not target.alive)
			peak = maxf(peak,attacker.position.y)
		var travel := Vector2(attacker.position.x,attacker.position.z).length()
		print("LUNGE height %.1f gap %.1f jumping %s: hit %s, peak %.2f m, travelled %.1f m" % [case[0],case[1],case[3],hit,peak,travel])
		if hit != case[4]: failures.append("Lunge %s: wrong hit result" % [case])
		if peak > 3.6: failures.append("Lunge %s: thrown %.1f m up" % [case,peak])
		if travel > case[1]+3.0: failures.append("Lunge %s: carried %.1f m" % [case,travel])
	for failure in failures: printerr(failure)
	print("Sword lunge: ",failures.size()," failures")
	quit(int(not failures.is_empty()))
