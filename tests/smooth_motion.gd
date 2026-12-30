extends SceneTree
## godot --headless --fixed-fps 240 --path . --script res://tests/smooth_motion.gd
## Drawn at four frames per physics tick, everything on screen has to move on every frame, by an even amount.

const Frag = preload("res://player/grenade.gd")

## Runs without a captured mouse, which the headless display cannot provide.
class Runner extends "res://player.gd":
	var way := Vector2.ZERO
	func collect_input() -> void:
		wish = way
		flags = 0

var pilot := Runner.new()
var other := Runner.new()
var failures: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func expect(condition: bool, message: String) -> void:
	if not condition: failures.append(message)

func eye() -> Vector3:
	return pilot.feel.lens.get_global_transform_interpolated().origin

func body() -> Vector3:
	return other.avatar.get_global_transform_interpolated().origin

func hand() -> Vector3:
	return other.world_mount.get_global_transform_interpolated().origin

## How far something is drawn from where it was a frame ago, frame by frame.
func steps(where: Callable, frames: int) -> PackedFloat32Array:
	var moved := PackedFloat32Array()
	await process_frame
	var last: Vector3 = where.call()
	for frame in frames:
		await process_frame
		var now: Vector3 = where.call()
		moved.append(now.distance_to(last))
		last = now
	return moved

func check_even(what: String, where: Callable) -> void:
	var moved := await steps(where,60)
	var least := INF
	var most := 0.0
	var still := 0
	for step in moved:
		least = minf(least,step)
		most = maxf(most,step)
		if step < .001: still += 1
	print("%s: %d of %d frames stood still, steps from %.1f to %.1f mm" % [what,still,moved.size(),least*1000,most*1000])
	var even: float = pilot.RUN/240.0
	expect(least > even*.6 and most < even*1.4,"%s moved unevenly" % what)

## Looking up and down must show on the very next frame, as turning does.
func check_look() -> void:
	var late := 0
	for frame in 12:
		pilot.pitch += .01
		pilot.rotation.y += .01
		await process_frame
		await process_frame
		var ahead: Vector3 = -pilot.feel.lens.get_global_transform_interpolated().basis.z
		var wanted := -(Basis(Vector3.UP,pilot.rotation.y)*Basis(Vector3.RIGHT,pilot.pitch)).z
		if ahead.angle_to(wanted) > .004: late += 1
	print("look: late on %d of 12 frames" % late)
	expect(late == 0,"The view trailed the mouse")

## Being moved is not movement: nobody may be seen streaking across the map.
func check_warp() -> void:
	var goal := Vector3(30,0,30)
	pilot.way = Vector2.ZERO
	other.way = Vector2.ZERO
	await physics_frame
	pilot.gate_warp(goal,0,pilot.travel_revision+1)
	other._spawn(goal+Vector3.RIGHT*3,0)
	# This signal comes before the frame is laid out, so the first one still shows the old place.
	await process_frame
	for frame in 8:
		await process_frame
		expect(Vector2(eye().x-goal.x,eye().z-goal.z).length() < .5,"The view streaked through a gate, at %s" % eye())
		expect(body().distance_to(other.global_position) < .5,"A respawn streaked, at %s" % body())

func check_grenade() -> void:
	other._launch_frag(1,other.eye(),Vector3(10,3,0))
	var frag: Frag = other.active_grenades[1]
	var last := other.eye()
	var still := 0
	for frame in 40:
		await process_frame
		var now := frag.get_global_transform_interpolated().origin
		expect(now.distance_to(last) < .15,"A grenade jumped %.2f m in a frame" % now.distance_to(last))
		if frame > 8 and now.distance_to(last) < .005: still += 1
		last = now
	print("grenade: %d of 31 frames stood still" % still)
	expect(still == 0,"A grenade moved unevenly")

func run() -> void:
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200,1,200)
	shape.shape = box
	floor_body.add_child(shape)
	floor_body.position.y = -.5
	root.add_child(floor_body)
	pilot.peer_id = 1
	other.peer_id = -1
	other.position = Vector3(5,0,0)
	var world := Node3D.new()
	root.add_child(world)
	world.add_child(pilot)
	world.add_child(other)
	pilot.way = Vector2.UP
	other.way = Vector2.UP
	other.wish = Vector2.UP
	for tick in 60: await physics_frame
	await check_even("own view",eye)
	await check_even("other player",body)
	await check_even("other player's gun",hand)
	await check_look()
	await check_warp()
	await check_grenade()
	for failure in failures: printerr(failure)
	print("smooth motion: %s" % ("ok" if failures.is_empty() else "%d failed" % failures.size()))
	quit(0 if failures.is_empty() else 1)
