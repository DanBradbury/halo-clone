extends Node3D

signal impact(shielded: bool, broken: bool, armored: bool)

const SHIELD_SHADER := preload("res://player/shield_impact.gdshader")
const HIT_DURATION := 0.30
const BREAK_DURATION := 0.43
const WOUND_DURATION := 0.22
const FLINCH_DURATION := 0.27
const BEARING_COUNT := 24
const SPARK_DIRECTIONS := [
	Vector3(-0.9, 0.46, 0.25), Vector3(-0.36, 0.83, -0.45),
	Vector3(0.46, 0.70, 0.15), Vector3(0.96, 0.26, -0.27),
	Vector3(-0.32, -0.28, 0.75), Vector3(0.58, -0.20, -0.70),
]

var pending := false
var took_shield := false
var lost_shield := false
var took_health := false
var incoming_bearings := 0
var field: ShaderMaterial
var covered: Array[MeshInstance3D] = []
var sparks: Array[MeshInstance3D] = []
var upper: Node3D
var shield_time := 0.0
var shield_duration := HIT_DURATION
var flinch_time := 0.0
var flinch_side := 1.0

func _ready() -> void:
	set_process(false)
	var actor = get_parent()
	if actor.local_player() or DisplayServer.get_name() == "headless":
		return
	upper = actor.avatar.impact_pivot
	field = ShaderMaterial.new()
	field.shader = SHIELD_SHADER

	var spark_mesh := PrismMesh.new()
	spark_mesh.size = Vector3(0.052, 0.055, 0.22)
	var metal := StandardMaterial3D.new()
	metal.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	metal.albedo_color = Color("#ffad4c")
	spark_mesh.material = metal
	for direction: Vector3 in SPARK_DIRECTIONS:
		var spark := MeshInstance3D.new()
		spark.mesh = spark_mesh
		spark.basis = Basis.looking_at(direction.normalized(), Vector3.UP)
		spark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		spark.hide()
		add_child(spark)
		sparks.append(spark)

# One blast or shotgun volley can deal several kinds of damage in one physics tick.
func record(shielded: bool, broken: bool, armored: bool, source := Vector3.INF) -> void:
	took_shield = took_shield or shielded
	lost_shield = lost_shield or broken
	took_health = took_health or armored
	if source.is_finite():
		var offset := source - get_parent_node_3d().global_position
		var planar := Vector2(offset.x, offset.z)
		if not planar.is_zero_approx():
			var sector := posmod(roundi(planar.angle() * BEARING_COUNT / TAU), BEARING_COUNT)
			incoming_bearings |= 1 << sector
	if not pending:
		pending = true
		_flush.call_deferred()

func _flush() -> void:
	if pending:
		pending = false
		if is_inside_tree():
			get_parent().actor_event(_show_impact,[took_shield, lost_shield, took_health, incoming_bearings])
		incoming_bearings = 0
		took_shield = false
		lost_shield = false
		took_health = false

@rpc("authority", "call_local", "reliable")
func _show_impact(shielded: bool, broken: bool, armored: bool, bearings: int) -> void:
	impact.emit(shielded, broken, armored)
	if get_parent().hud:
		get_parent().hud.show_damage(bearings)
	if not field:
		return
	if bearings:
		# The blow carries the body away from wherever it came from.
		var away := Vector2.ZERO
		for sector in BEARING_COUNT:
			if bearings & (1 << sector): away -= Vector2.from_angle(sector * TAU / BEARING_COUNT)
		var push: Vector3 = get_parent_node_3d().global_basis.inverse() * Vector3(away.x, 0, away.y)
		get_parent().avatar.flinch(push, 1.0 if armored else (.8 if broken else .35))
	# The flare plays over the armor itself: blue while the shield holds, orange as it
	# collapses, and a short red flash when the hit reaches health.
	if shielded or armored:
		var kind := 1 if broken else (0 if shielded else 2)
		shield_duration = [HIT_DURATION, BREAK_DURATION, WOUND_DURATION][kind]
		shield_time = shield_duration
		field.set_shader_parameter("kind", kind)
		_cover(true)
	if armored:
		flinch_side *= -1.0
		flinch_time = FLINCH_DURATION
		for spark in sparks:
			spark.show()
	_update_pose(0.0)
	set_process(true)

func reset() -> void:
	pending = false
	incoming_bearings = 0
	if get_parent().hud:
		get_parent().hud.clear_damage()
	took_shield = false
	lost_shield = false
	took_health = false
	shield_time = 0.0
	flinch_time = 0.0
	if field:
		_update_pose(0.0)
	set_process(false)

func _process(delta: float) -> void:
	_update_pose(delta)
	if shield_time <= 0 and flinch_time <= 0:
		set_process(false)

func _update_pose(delta: float) -> void:
	var crouch_scale: float = get_parent().capsule.height / get_parent().HEIGHT
	shield_time = maxf(0.0, shield_time - delta)
	if shield_time > 0:
		field.set_shader_parameter("phase", 1.0 - shield_time / shield_duration)
		field.set_shader_parameter("base_height", get_parent_node_3d().get_global_transform_interpolated().origin.y - (1.0 - crouch_scale) * 0.6)
	else:
		_cover(false)

	flinch_time = maxf(0.0, flinch_time - delta)
	var progress := 1.0 - flinch_time / FLINCH_DURATION
	var recoil := (1.0 - progress) * (1.0 - progress)
	upper.rotation = Vector3(0.10, flinch_side * 0.08, flinch_side * 0.10) * recoil
	for i in sparks.size():
		var spark := sparks[i]
		spark.visible = flinch_time > 0
		if spark.visible:
			var direction: Vector3 = SPARK_DIRECTIONS[i]
			direction.x *= flinch_side
			spark.position = Vector3(0, 1.26 * crouch_scale - 0.25 * progress * progress, -0.10)
			spark.position += direction * (0.38 + progress * 0.90)
			spark.scale = Vector3.ONE * (1.15 - progress)

# Lay the flare over every armor and weapon mesh the soldier is wearing right now.
func _cover(active: bool) -> void:
	for mesh in covered:
		if is_instance_valid(mesh):
			mesh.material_overlay = null
	covered.clear()
	if not active:
		return
	for mesh: MeshInstance3D in get_parent().avatar.find_children("*", "MeshInstance3D", true, false):
		if mesh.has_meta("flash") or not mesh.is_visible_in_tree():
			continue
		mesh.material_overlay = field
		covered.append(mesh)
