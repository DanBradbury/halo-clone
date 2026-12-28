extends CharacterBody3D

const Models = preload("res://player/models.gd")
const Sound = preload("res://player/sound.gd")
const FUSE := 1.7
const RADIUS := 0.115
const GRAVITY := 16.0

var fuse := FUSE
var bounces := 0
var resting := false
var shell: Node3D

func _ready() -> void:
	top_level = true
	collision_layer = 0
	collision_mask = 3
	var collider := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = RADIUS
	collider.shape = sphere
	add_child(collider)
	add_collision_exception_with(get_parent())
	if DisplayServer.get_name() != "headless":
		shell = Models.frag(self)

func advance(delta: float) -> void:
	fuse -= delta
	if resting:
		return
	velocity.y -= GRAVITY*delta
	var impact := move_and_collide(velocity*delta)
	if shell:
		shell.rotate_x(delta * minf(velocity.length(), 18))
	if not impact:
		return
	var normal := impact.get_normal()
	var normal_speed := -velocity.dot(normal)
	if normal_speed > 0:
		# Reduce tangential speed and reflect part of the normal speed.
		velocity = velocity.slide(normal)*.72 + normal*normal_speed*.49
	if normal_speed > 1.7:
		bounces += 1
		Sound.play(self,global_position,"frag_bounce")
	if normal.y > .65 and velocity.length_squared() < 1.0:
		resting = true
		velocity = Vector3.ZERO

func synchronize(pos: Vector3, speed: Vector3, time_left: float, grounded: bool) -> void:
	global_position = pos
	velocity = speed
	fuse = time_left
	resting = grounded
