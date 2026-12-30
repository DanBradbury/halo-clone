extends Node3D
## The flash at the end of a barrel. Parent it to a gun's muzzle so it stays there while the gun recoils.

const FLASH := preload("res://player/muzzle_flash.gdshader")
# star and jet are metres; spikes and sharp shape the star; light is [range, energy].
const STYLE := {
	"br": {"star": .30, "jet": .34, "spikes": 4.0, "sharp": 4.0, "life": .050, "tint": Color("#ffb056"), "light": [5.0, 2.6]},
	"pistol": {"star": .36, "jet": .30, "spikes": 5.0, "sharp": 3.0, "life": .065, "tint": Color("#ffa548"), "light": [5.5, 3.2]},
	"smg": {"star": .40, "jet": .26, "spikes": 3.0, "sharp": 2.5, "life": .045, "tint": Color("#ffc878"), "light": [4.0, 1.8]},
	"shotgun": {"star": .66, "jet": .80, "spikes": 9.0, "sharp": 1.3, "life": .095, "tint": Color("#ff8a32"), "light": [9.0, 6.0]},
	"sniper": {"star": .78, "jet": .95, "spikes": 2.0, "sharp": 5.0, "life": .085, "tint": Color("#ffd9a0"), "light": [10.0, 6.5]},
	"rocket": {"star": .70, "jet": .55, "spikes": 11.0, "sharp": .8, "life": .130, "tint": Color("#ff7a2a"), "light": [10.0, 5.5]},
	"crystal": {"star": .30, "jet": .18, "spikes": 6.0, "sharp": 7.0, "life": .075, "tint": Color("#e06cff"), "light": [4.5, 2.4]},
}

var planes: Array[MeshInstance3D] = []
var lamp: OmniLight3D
var age := 0.0
var life := .05
var energy := 0.0

## Fires the flash for a weapon at `muzzle`, building it the first time.
static func pop(muzzle: Node3D, id: String, origin: Vector3) -> void:
	if not muzzle or not STYLE.has(id): return
	var flash = muzzle.get_node_or_null("Flash")
	if not flash:
		flash = load("res://player/muzzle_flash.gd").new()
		flash.name = "Flash"
		muzzle.add_child(flash)
	# The flame follows recoil, while its light illuminates the world at the shot origin.
	flash.lamp.global_position = origin - muzzle.global_basis.z.normalized() * .12
	flash.fire(id)

func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	for index in 3:
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE
		var plane := MeshInstance3D.new()
		plane.mesh = quad
		plane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# The cloak swaps materials on every mesh of a gun except its flash.
		plane.set_meta("flash", true)
		var mat := ShaderMaterial.new()
		mat.shader = FLASH
		mat.set_shader_parameter("jet", index > 0)
		plane.material_override = mat
		add_child(plane)
		planes.append(plane)
	lamp = OmniLight3D.new()
	lamp.omni_attenuation = 1.4
	lamp.top_level = true
	add_child(lamp)
	hide()
	set_process(false)

func fire(id: String) -> void:
	var style: Dictionary = STYLE[id]
	var spread := randf_range(.85, 1.2)
	age = 0.0
	life = style.life
	energy = style.light[1]
	lamp.light_color = style.tint
	lamp.omni_range = style.light[0]
	var pattern := randf() * 10.0
	for index in 3:
		var plane := planes[index]
		var mat: ShaderMaterial = plane.material_override
		mat.set_shader_parameter("tint", style.tint)
		mat.set_shader_parameter("spikes", style.spikes)
		mat.set_shader_parameter("sharp", style.sharp)
		mat.set_shader_parameter("seed", pattern + index)
		if index == 0:
			# A brake vents sideways, so the sniper's star keeps level. Everything else tumbles.
			var roll := randf_range(-.08, .08) if style.spikes == 2.0 else randf() * TAU
			plane.transform = Transform3D(Basis(Vector3.BACK, roll).scaled_local(Vector3.ONE * style.star * spread), Vector3(0, 0, -.015))
		else:
			# Two crossed cards laid along the barrel, with the top of the quad (V = 0) at the muzzle.
			var reach: float = style.jet * spread
			var lay := Basis(Vector3.BACK, PI * .5 * index + .4) * Basis(Vector3.RIGHT, PI * .5)
			plane.transform = Transform3D(lay.scaled_local(Vector3(reach * .55, reach, 1)), Vector3(0, 0, -reach * .5))
	show()
	set_process(true)
	_show_age()

func _show_age() -> void:
	var progress := clampf(age / life, 0.0, 1.0)
	for plane in planes:
		(plane.material_override as ShaderMaterial).set_shader_parameter("age", progress)
	lamp.light_energy = energy * (1.0 - progress)

func _process(delta: float) -> void:
	age += delta
	# However slow the frame, the flash is seen at least once before it goes.
	if age >= life + delta:
		hide()
		set_process(false)
		return
	_show_age()
