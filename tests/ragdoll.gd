extends SceneTree
## godot --headless --fixed-fps 60 --path . --script res://tests/ragdoll.gd
## A fallen body must stay in one piece: joints hold, nothing whirls, and knees and elbows fold one way only.

const Pilot = preload("res://player.gd")
const CAUSES := ["br","melee","frag_grenade","rocket"]
const GUNS := ["br","shotgun","sniper","rocket","pistol","sword"]
var failures: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func expect(ok: bool, message: String) -> void:
	if not ok: failures.append(message)

func run() -> void:
	seed(7)
	var floor_body := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	collider.shape = BoxShape3D.new()
	collider.shape.size = Vector3(400,1,400)
	collider.position.y = -.5
	floor_body.add_child(collider)
	root.add_child(floor_body)
	var pilots: Array[Pilot] = []
	for i in 24:
		var p := Pilot.new()
		p.peer_id = -1-i
		root.add_child(p)
		p._spawn(Vector3((i%6)*9-24,.02,floorf(i/6.0)*9),randf()*TAU)
		p.controls_enabled = true
		p.weapon = GUNS[i%6]
		p.pitch = randf_range(-1.4,1.4)
		p.wish = Vector2.from_angle(randf()*TAU) if i%3 else Vector2.ZERO
		p.flags = Pilot.S_CROUCH if i%4 == 2 else 0
		pilots.append(p)
	for frame in 45: await physics_frame
	var links := []
	for i in pilots.size():
		var p := pilots[i]
		p.hurt(999,-999,CAUSES[i%4],p.global_position+Vector3(randf()-.5,0,randf()-.5)*3)
		for joint in p.ragdoll.get_children():
			if not joint is Joint3D: continue
			var a: Node3D = joint.get_node(joint.node_a)
			var b: Node3D = joint.get_node(joint.node_b)
			links.append({"a": a, "b": b, "hinge": joint is HingeJoint3D, "knee": p.ragdoll.segments.find(b) < 9,
				"on_a": a.to_local(joint.global_position), "on_b": b.to_local(joint.global_position)})
	var gap := 0.0
	var spin := 0.0
	var backward := 0.0
	for frame in 150:
		await physics_frame
		for link: Dictionary in links:
			gap = maxf(gap,link.a.to_global(link.on_a).distance_to(link.b.to_global(link.on_b)))
			spin = maxf(spin,link.b.angular_velocity.length())
			if link.hinge:
				var bend: float = link.a.global_basis.y.signed_angle_to(link.b.global_basis.y,link.a.global_basis.x)
				# Folded nearly flat, the measured angle can wrap round to the other sign.
				if absf(bend) < 2.6: backward = maxf(backward,bend if link.knee else -bend)
	print("Worst joint gap %.2f m, spin %.0f rad/s, backward bend %.2f rad" % [gap,spin,backward])
	expect(gap < .12,"A limb came away from the body")
	expect(spin < 45,"A limb whirled around")
	expect(backward < .5,"A knee or elbow bent backwards")
	for p in pilots: p.free()
	for failure in failures: push_error(failure)
	print("Ragdoll: %d failures" % failures.size())
	quit(1 if failures else 0)
