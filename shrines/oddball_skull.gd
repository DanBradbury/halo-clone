extends Node3D

const Sculpt = preload("res://player/soldier_mesh.gd")
const RADIUS := .27
const IVORY := Color("#d3c3a0")
const CHEEK := Color("#c3ac85")
const TOOTH := Color("#e3d5b6")
const SOCKET := Color("#352d27")

func _ready() -> void:
	var bone := Sculpt.Piece.new()
	bone.hull(Vector3.ZERO, [
		Vector4(-.105,.126,.129,.05), Vector4(-.03,.191,.162,.045),
		Vector4(.07,.215,.196,.023), Vector4(.115,.214,.205,.014),
		Vector4(.16,.199,.196,.011), Vector4(.194,.182,.182,.014),
		Vector4(.222,.151,.156,.018), Vector4(.246,.115,.122,.021),
		Vector4(.263,.044,.050,.026)
	], IVORY, 20)
	for side in [-1, 1]:
		# The orbit has a projecting brow, a bevel and a recessed socket.
		_socket(bone, Vector3(side*.10,.037,-.166), Vector2(.089,.075), side*.16, 12)
		bone.plate(Vector3(side*.131,-.055,-.115), Vector3(.109,.075,.137), CHEEK, side*.31)
		bone.plate(Vector3(side*.122,-.119,-.027), Vector3(.045,.141,.109), CHEEK, side*-.19)
		bone.plate(Vector3(side*.085,-.175,-.084), Vector3(.082,.063,.163), CHEEK, side*.15)
	bone.plate(Vector3(0,.007,-.189), Vector3(.036,.080,.061), IVORY)
	bone.plate(Vector3(0,-.086,-.127), Vector3(.174,.074,.113), IVORY)
	_socket(bone, Vector3(0,-.056,-.204), Vector2(.047,.050), 0, 3)
	bone.hull(Vector3(0,-.169,-.099), [
		Vector4(-.054,.064,.058,0), Vector4(-.035,.106,.091,0),
		Vector4(-.01,.129,.093,0), Vector4(.012,.125,.078,0)
	], CHEEK,14)
	for i in range(-3,4):
		var x := i*.028
		var z := -.196 + .021*pow(absf(i/3.),1.6)
		bone.plate(Vector3(x,-.123,z),Vector3(.026,.041,.031),TOOTH,i*.045,6)
		bone.plate(Vector3(x*.94,-.158,z+.005),Vector3(.024,.028,.028),IVORY,i*.035,6)
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = .82
	bone.attach(self,material,false)

func _socket(bone: Sculpt.Piece, center: Vector3, radii: Vector2, tilt: float, segments: int) -> void:
	for i in segments:
		var outline: Array[Vector3] = []
		for index: int in [i,i+1]:
			var angle := TAU*index/segments + PI*.5
			var rim := Vector2(cos(angle)*radii.x*(1.0+sin(angle)*.16),sin(angle)*radii.y).rotated(tilt)
			outline.append(Vector3(rim.x,rim.y,0))
		var a := outline[0]
		var b := outline[1]
		var lip := center + Vector3.FORWARD*.029
		var inside := center + Vector3.FORWARD*.008
		bone.tri(center+a, center+b, lip+a*.74, IVORY)
		bone.tri(center+b, lip+b*.74, lip+a*.74, IVORY)
		bone.tri(lip+a*.74, lip+b*.74, inside+a*.50, CHEEK.darkened(.36))
		bone.tri(lip+b*.74, inside+b*.50, inside+a*.50, CHEEK.darkened(.36))
		bone.tri(inside+a*.50, inside+b*.50, inside, SOCKET)

static func drop_body() -> RigidBody3D:
	var body := RigidBody3D.new()
	body.collision_layer = 0
	# Players' invisible walls stop it too, so it can never leave the map.
	body.collision_mask = 5
	body.continuous_cd = true
	body.mass = .65
	body.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	body.angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	body.linear_damp = .75
	body.angular_damp = 1.0
	body.physics_material_override = PhysicsMaterial.new()
	body.physics_material_override.bounce = .28
	body.physics_material_override.friction = .76
	var collider := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = RADIUS
	collider.shape = sphere
	body.add_child(collider)
	return body
