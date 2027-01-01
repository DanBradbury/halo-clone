extends Node3D

var shooter
var target
var direction := Vector3.FORWARD
var life := 1.7
var origin := Vector3.ZERO
var ignored: Array[RID] = []
# The shard is drawn leaving the barrel, then eases onto the line it really flies.
var muzzle := Vector3.INF
var drift := Vector3.ZERO
var age := 0.0
var needle: MeshInstance3D
const GunFx = preload("res://player/gun_fx.gd")

func _ready() -> void:
	ignored = shooter.own_bodies()
	top_level = true
	global_position = origin
	if DisplayServer.get_name() != "headless":
		needle = GunFx.crystal(self,1.7)
		look_at(origin+direction,Vector3.UP if absf(direction.y) < .98 else Vector3.RIGHT)
		if muzzle.is_finite(): drift = muzzle-origin
		_pose_needle()
	reset_physics_interpolation()

func _physics_process(delta: float) -> void:
	if not is_instance_valid(shooter):
		queue_free()
		return
	life -= delta
	if is_instance_valid(target) and target.alive and target.cloak_left <= 0:
		var desired: Vector3 = (target.global_position+Vector3.UP*target.body_shape.position.y-global_position).normalized()
		var angle := maxf(.0001,direction.angle_to(desired))
		direction = direction.slerp(desired,minf(1.0,delta*3.2/angle)).normalized()
	var dest := global_position+direction*24.0*delta
	var impact: Dictionary = shooter.ray(global_position,dest,ignored)
	if not impact.is_empty():
		if multiplayer.is_server():
			var body = impact.collider
			var struck: bool = body.is_in_group("arena_players")
			shooter.actor_event(shooter.crystal_hit,[impact.position,direction,impact.normal,body.peer_id if struck else 0,struck and body.shield > 0])
			if body.is_in_group("vehicles"):
				if body.hurt(body.fleet.DENT.crystal,shooter.peer_id,"crystal",origin): shooter.feedback()
			elif shooter.enemy(body):
				body.hurt(16,shooter.peer_id,"crystal",origin)
				shooter.feedback(not body.alive)
		queue_free()
	elif life <= 0:
		queue_free()
	else:
		var from := _drawn_at()
		age += delta
		global_position = dest
		look_at(dest+direction,Vector3.UP if absf(direction.y) < .98 else Vector3.RIGHT)
		if needle:
			_pose_needle()
			# A ribbon of light hangs behind it, so a curving shot draws its own path.
			GunFx.of(shooter.get_parent()).vapour(from,_drawn_at(),.030,GunFx.PINK,.26)

func _drawn_at() -> Vector3:
	return global_position+drift*(1.0-smoothstep(0.0,.2,age))

func _pose_needle() -> void:
	needle.global_position = _drawn_at()
	needle.rotation.z = age*26.0
