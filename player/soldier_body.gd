extends Node3D
## The armoured suit players see on each other. tools/soldier_body.py fits it to the joints in soldier.gd,
## so every bone simply sits on the joint, or the ragdoll segment, that drives it.
## The model is by the Unvanquished team: see player/body/CREDITS.md.

const MODEL := "res://player/body/soldier.glb"
const SUIT := preload("res://look/suit.gdshader")
const PAINT := preload("res://player/body/suit.jpg")
const RELIEF := preload("res://player/body/suit_normal.jpg")
const MASK := preload("res://player/body/suit_mask.png")

static var paints := {}

var skeleton: Skeleton3D
# Each driver is a node, the offset from it, and the bones it moves.
var drivers: Array[Array] = []
var shown := DisplayServer.get_name() != "headless"

static func material_for(paint: Color) -> ShaderMaterial:
	if not paints.has(paint):
		var mat := ShaderMaterial.new()
		mat.shader = SUIT
		mat.set_shader_parameter("team",paint)
		mat.set_shader_parameter("suit",PAINT)
		mat.set_shader_parameter("relief",RELIEF)
		mat.set_shader_parameter("mask",MASK)
		paints[paint] = mat
	return paints[paint]

func build(paint: Color, first_person: bool) -> void:
	var model: Node3D = load(MODEL).instantiate()
	add_child(model)
	skeleton = model.find_children("*","Skeleton3D",true,false)[0]
	for mesh: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		mesh.material_override = material_for(paint)
		# Players see their own legs. The rest only casts a shadow, since the camera is inside it.
		if first_person and mesh.name == "Upper": mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY

## Ties a bone, and the finger bones numbered after it, to a node.
func drive(bone: String, by: Node3D, offset := Transform3D.IDENTITY) -> void:
	var bones := PackedInt32Array()
	for i in skeleton.get_bone_count():
		if skeleton.get_bone_name(i).get_slice("-",0) == bone: bones.append(i)
	drivers.append([by,offset,bones])

func _process(_delta: float) -> void:
	if shown and is_visible_in_tree(): follow()

func follow() -> void:
	var smooth := is_physics_interpolated_and_enabled()
	var home := (skeleton.get_global_transform_interpolated() if smooth else skeleton.global_transform).affine_inverse()
	for driver: Array in drivers:
		var by: Node3D = driver[0]
		var pose: Transform3D = home*(by.get_global_transform_interpolated() if smooth else by.global_transform)*driver[1]
		for bone: int in driver[2]: skeleton.set_bone_pose(bone,pose)
