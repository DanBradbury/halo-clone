extends Node3D
## The visible rocket. The server owns the real one; this follows the same straight line at the same speed.

const Models = preload("res://player/models.gd")
const GunFx = preload("res://player/gun_fx.gd")
const Sound = preload("res://player/sound.gd")
const MERGE := .22

var line := Vector3.ZERO
var velocity := Vector3.ZERO
var offset := Vector3.ZERO
var age := 0.0
var life := 3.5
var gap := 0.0

func _init(start: Vector3, muzzle: Vector3, speed: Vector3) -> void:
	top_level = true
	line = start
	velocity = speed
	# It leaves the tube, then eases onto the true line of flight.
	offset = muzzle - start

func _ready() -> void:
	global_position = line + offset
	look_at(global_position + velocity, Vector3.UP if absf(velocity.normalized().y) < .98 else Vector3.RIGHT)
	Models.tube(self, Vector3(0, 0, .02), .050, .34, Color("#59604f"))
	Models.tube(self, Vector3(0, 0, -.10), .053, .05, Models.ORANGE)
	var nose := CylinderMesh.new()
	nose.top_radius = .006
	nose.bottom_radius = .050
	nose.height = .16
	nose.radial_segments = 12
	Models.part(self, nose, Vector3(0, 0, -.23), Models.SHELL_RED).rotation.x = -PI * .5
	for i in 4:
		var fin := Models.box(self, Vector3.ZERO, Vector3(.10, .008, .09), Models.DARK)
		fin.transform = Transform3D(Basis(Vector3.BACK, PI * .5 * i + PI * .25), Vector3.ZERO) * Transform3D(Basis.IDENTITY, Vector3(.075, 0, .15))
	var lamp := OmniLight3D.new()
	lamp.light_color = Color("#ff9a48")
	lamp.light_energy = 3.0
	lamp.omni_range = 6.0
	lamp.position.z = .3
	add_child(lamp)
	Sound.loop(self, "rocket_fly")

func _process(delta: float) -> void:
	age += delta
	if age >= life:
		queue_free()
		return
	line += velocity * delta
	global_position = line + offset * (1.0 - smoothstep(0.0, MERGE, age))
	rotate_object_local(Vector3.BACK, delta * 9.0)
	var fx := GunFx.of(get_parent().get_parent())
	var back := -velocity.normalized()
	var tail := global_position + back * .24
	fx.glow(tail + back * .08, .42 * randf_range(.8, 1.2), 0.0, .03, Color("#ffb45a"), 1.5)
	fx.spark(tail, back * randf_range(3, 9) + GunFx.scatter() * 1.6, .28, .016, GunFx.FIRE, 2.0, .6)
	# Spaced by distance so the trail stays even at any frame rate.
	gap += velocity.length() * delta
	while gap > .36:
		gap -= .36
		fx.puff(tail + back * gap, back * 1.2 + GunFx.scatter() * .22, .16, .75, randf_range(.9, 1.4), Color(.40, .39, .37), .40)
