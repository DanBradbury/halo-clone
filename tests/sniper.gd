extends SceneTree
## godot --headless --fixed-fps 60 --path . --script res://tests/sniper.gd
## A round through the head kills from any angle, in any stance, at any health. Cover, teammates and body shots do not count.

const Pilot = preload("res://player.gd")
const STEP := 1.0/60.0
const STANCES := {"stand": [Vector2.ZERO,0,0.0], "run": [Vector2(0,-1),0,0.0], "strafe": [Vector2(1,0),0,0.0], "crouch": [Vector2.ZERO,2,0.0],
	"crouch walk": [Vector2(0,-1),2,0.0], "look down": [Vector2.ZERO,0,-1.2], "look up": [Vector2.ZERO,0,1.2]}
var failures: Array[String] = []
var shooter: Pilot
var target: Pilot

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

func solid(at: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	collider.shape = BoxShape3D.new()
	collider.shape.size = size
	body.add_child(collider)
	body.position = at
	root.add_child(body)
	return body

func skull() -> Vector3:
	return target.avatar.head.global_transform*Pilot.HEAD_CENTER

## Fires one round at a point from `gap` metres away, looking up or down by `tilt`.
func shoot(at: Vector3, bearing: float, tilt: float, gap := 12.0) -> void:
	var direction := Vector3.FORWARD.rotated(Vector3.RIGHT,tilt).rotated(Vector3.UP,bearing)
	shooter.rotation.y = bearing
	shooter.camera.rotation.x = tilt
	shooter.global_position += at-direction*gap-shooter.eye()
	shooter.weapon = "sniper"
	shooter.ammo.sniper = 4
	shooter.fire_round()

func stand(stance: Array) -> void:
	target._spawn(Vector3(0,.02,0),0)
	target.pitch = stance[2]
	for i in 45:
		target.wish = stance[0]
		target.flags = stance[1]
		target.simulate(STEP)
		target.avatar.pose(STEP,target.global_basis.inverse()*target.velocity,target.is_on_floor(),target.lowered(),false,target.pitch,"br",0)
		await physics_frame

## Dying switches the body off at the end of the frame, so that has to land before it is switched on again.
func revive() -> void:
	await physics_frame
	if target.ragdoll:
		target.ragdoll.free()
		target.ragdoll = null
	target.alive = true
	target.body_shape.disabled = false
	target.shield = 80
	target.health = 40
	await physics_frame

## Keep advancing into a solid wall. Both the barrel and receiver must stay in front of
## it, with world-space effects still at the rifle's full reach.
func check_wall_contact() -> void:
	var local := pilot(1)
	local.position = Vector3(25,.01,2)
	local.give_weapon("sniper")
	var wall := solid(Vector3(25,2,-.2),Vector3(6,6,.4))
	local.wish = Vector2(0,-1)
	for low in [false,true]:
		local.flags = Pilot.S_CROUCH if low else 0
		for i in 60:
			await physics_frame
			local.simulate(STEP)
			local.view_tick(STEP)
		var muzzle := local.view_mount.find_child("Muzzle",true,false) as Node3D
		var gap := local.eye().z
		expect(gap > 0 and gap < .16,"Did not reach wall")
		expect(local.view_mount.visible and muzzle.global_position.z > 0,"Barrel clipped into wall")
		expect(local.ammo_counter.global_position.z < gap-local.feel.lens.near,"Near plane clipped receiver")
		var full := local.feel.world_point(muzzle.global_position)
		expect(local.eye().distance_to(full) > 1.4,"World muzzle moved into the camera")
		var impact := local.ray(local.eye(),full,[local.get_rid()])
		expect(impact.get("collider") == wall,"View model bypassed cover")
	local.aiming = true
	local.view_tick(STEP)
	expect(not local.view_mount.visible,"Rifle obstructed scope")
	local.queue_free()
	wall.queue_free()

func run() -> void:
	# The ground is switched off while shooting, so that shots can come from below.
	var ground := solid(Vector3(0,-.5,0),Vector3(200,1,200))
	shooter = pilot(-1)
	target = pilot(-2)
	await physics_frame
	for stance: String in STANCES:
		await stand(STANCES[stance])
		ground.collision_layer = 0
		await physics_frame
		for tilt: int in [-50,-25,0,25,50]:
			for turn in 8:
				await revive()
				var center := skull()
				var bearing := turn*TAU/8
				# The middle of the head and both sides of it.
				var edge := Vector3.RIGHT.rotated(Vector3.UP,bearing)*(.11*(turn%3-1))
				shoot(center+edge,bearing,deg_to_rad(tilt))
				expect(not target.alive,"%s: survived a headshot at %d degrees, bearing %d" % [stance,tilt,turn*45])
		await revive()
		ground.collision_layer = 1
		await physics_frame
	await stand(STANCES.stand)
	# More health than anyone normally has.
	await revive()
	target.shield = 400
	target.health = 300
	shoot(skull(),0,0)
	expect(not target.alive,"Survived a headshot with extra health")
	# The chest and legs are not the head.
	for height: float in [1.2,.5]:
		await revive()
		shoot(target.global_position+Vector3.UP*height,0,0)
		expect(target.alive and target.shield == 0 and is_equal_approx(target.health,30),"Wrong body shot damage at %.1f m" % height)
	# It leaves them one precision headshot from death. A body shot is not enough, and an SMG gets no such help.
	for finish: Array in [["br",true],["pistol",true],["br",false],["pistol",false],["smg",true]]:
		await revive()
		var chest := target.global_position+Vector3.UP*1.2
		shoot(chest,0,0)
		shooter.equip(finish[0])
		shooter.global_position += (skull()-chest) if finish[1] else Vector3.ZERO
		shooter.fire_round()
		expect(target.alive == (not finish[1] or finish[0] == "smg"),"Wrong finish with one %s round to the %s" % [finish[0],"head" if finish[1] else "body"])
	# A shield takes the same from a round to the head as from one to the body, however little of it is left.
	for left: float in [80.0,1.0]:
		await revive()
		target.shield = left
		shooter.equip("br")
		shooter.rotation.y = 0
		shooter.camera.rotation.x = 0
		shooter.global_position += skull()+Vector3.BACK*12-shooter.eye()
		shooter.fire_round()
		expect(is_equal_approx(target.shield+target.health,left+40-8),"Wrong headshot damage through a shield of %d" % left)
	# Nor does a near miss count.
	await revive()
	shoot(skull()+Vector3.UP*.45,0,0)
	expect(target.alive and target.shield == 80,"Hit from a shot over the head")
	# Cover and teammates.
	var wall := solid(Vector3(0,2,4),Vector3(6,6,.4))
	await physics_frame
	shoot(skull(),0,0)
	expect(target.alive and target.shield == 80,"Headshot through a wall")
	wall.free()
	await physics_frame
	shooter.team = 0
	target.team = 0
	shoot(skull(),0,0)
	expect(target.alive and target.shield == 80,"Hit a teammate")
	await check_wall_contact()
	for failure in failures: printerr(failure)
	print("Sniper: ",failures.size()," failures")
	quit(int(not failures.is_empty()))
