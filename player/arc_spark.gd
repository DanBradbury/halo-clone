extends MeshInstance3D
## An idle electric arc that crackles between two points, redrawn as a fresh zigzag every few frames.

var from := Vector3.ZERO
var to := Vector3.ZERO
var lines := ImmediateMesh.new()
var clock := 0.0
static var glow: StandardMaterial3D

func setup(a: Vector3, b: Vector3) -> void:
	from = a
	to = b

func _ready() -> void:
	mesh = lines
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if not glow:
		glow = StandardMaterial3D.new()
		glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		glow.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		glow.cull_mode = BaseMaterial3D.CULL_DISABLED
		glow.albedo_color = Color(1.4, 2.2, 2.6)
	material_override = glow
	if DisplayServer.get_name() == "headless":
		set_process(false)

func _process(delta: float) -> void:
	clock -= delta
	if clock > 0.0:
		return
	clock = randf_range(.03, .07)
	lines.clear_surfaces()
	# The arc stutters: now and then it drops out for a frame.
	if randf() < .18:
		return
	var points := PackedVector3Array([from])
	var steps := 7
	for i in range(1, steps):
		var t := float(i) / steps
		var jitter := Vector3(0, randf_range(-1, 1), randf_range(-1, 1)) * .011
		points.append(from.lerp(to, t) + jitter + Vector3.UP * sin(PI * t) * .014)
	points.append(to)
	# Two crossed ribbons keep the bolt visible from any angle.
	for side in [Vector3.UP * .0022, Vector3.BACK * .0022]:
		lines.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for p in points:
			lines.surface_add_vertex(p + side)
			lines.surface_add_vertex(p - side)
		lines.surface_end()
