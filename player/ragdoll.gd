extends Node3D

const Soldier = preload("res://player/soldier.gd")
const FOLD_SIGN := -1.0

var segments: Array[Node3D] = []
var targets: Array = []
var simulating := false
var death_camera: Camera3D
var camera_offset := Vector3.ZERO

func build(soldier: Soldier, speed: Vector3, fall: Vector3, poses: Array = []) -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	simulating = poses.is_empty()
	# Origins of the mesh nodes are joint pivots. Body origins are centers of mass.
	_segment(soldier.hips,Vector3(0,.025,0),Vector3(.33,.19,.24),12,-1)
	_segment(soldier.spine,Vector3(0,.24,.01),Vector3(.39,.48,.255),22,0,Vector2(.55,.40))
	_segment(soldier.head,Vector3(0,.185,0),Vector3(.27,.33,.27),5,1,Vector2(.60,.55))
	for chain: Array in soldier.legs:
		var thigh := _segment(chain[0],Vector3.DOWN*.215,Vector3(.172,.44,.172),7,0,Vector2(1.05,.35))
		var shin := _segment(chain[1],Vector3.DOWN*.195,Vector3(.145,.40,.145),4,thigh,Vector2.ZERO,-1.0)
		_segment(chain[2],Vector3(0,-.026,-.052),Vector3(.152,.115,.25),1.5,shin,Vector2(.55,.25))
	for chain: Array in soldier.arms:
		var upper := _segment(chain[0],Vector3.DOWN*.14,Vector3(.145,.30,.145),3,1,Vector2(1.35,.60))
		var lower := _segment(chain[1],Vector3.DOWN*.12,Vector3(.115,.25,.115),2,upper,Vector2.ZERO,1.0)
		_segment(chain[2],Vector3(0,-.021,-.019),Vector3(.089,.101,.099),.8,lower,Vector2(.70,.40))
	_wear(soldier)
	if simulating:
		var spin := Vector3.UP.cross(fall)*1.7
		for i in segments.size():
			var body := segments[i] as RigidBody3D
			var height := body.position.y-segments[0].position.y
			body.linear_velocity = speed + fall*clampf(height,-.55,.75)
			body.angular_velocity = spin * (1.1 if i < 3 else .7)
	else:
		for i in segments.size():
			segments[i].transform = poses[i]
		targets = poses
	reset_physics_interpolation()

# The body hangs off the falling segments. Toes and waist have none of their own and stay as they were.
func _wear(soldier: Soldier) -> void:
	var body := Soldier.Body.new()
	add_child(body)
	body.build(Soldier.Armor.paint_for(soldier.suit),false)
	var rigged := soldier.rig()
	var owners := [soldier.hips,soldier.spine,soldier.head]
	for i in 2: owners.append_array(soldier.legs[i])
	for i in 2: owners.append_array(soldier.arms[i])
	var stiff := {soldier.waist: soldier.spine, soldier.toes[0]: soldier.legs[0][2], soldier.toes[1]: soldier.legs[1][2]}
	for bone: String in rigged:
		var joint: Node3D = rigged[bone]
		var part := segments[owners.find(stiff.get(joint,joint))]
		body.drive(bone,part,part.global_transform.affine_inverse()*joint.global_transform)

func _segment(joint: Node3D, center: Vector3, size: Vector3, mass: float, parent_index: int, give := Vector2.ONE, hinge := 0.0) -> int:
	var part: Node3D
	if simulating:
		var body := RigidBody3D.new()
		body.mass = mass
		body.collision_layer = 0
		body.collision_mask = 1
		body.linear_damp = .18
		body.angular_damp = 3.0
		# A hand's true inertia is so small that its joint overcorrects and whips the whole limb around.
		body.inertia = Vector3.ONE*maxf(mass*size.length_squared()/12.0,.12)
		var collider := CollisionShape3D.new()
		if size.x == size.z:
			var capsule := CapsuleShape3D.new()
			capsule.radius = size.x*.5
			capsule.height = size.y
			collider.shape = capsule
		else:
			var box := BoxShape3D.new()
			box.size = size
			collider.shape = box
		body.add_child(collider)
		part = body
	else:
		part = Node3D.new()
	part.transform = joint.global_transform.translated_local(center)
	add_child(part)
	var index := segments.size()
	segments.append(part)
	if simulating and parent_index >= 0:
		var constraint: Joint3D
		if hinge != 0.0:
			# Knees and elbows fold one way only. The limits count from the bend they died with.
			var bent := joint.global_basis.y.angle_to(segments[parent_index].global_basis.y)
			var elbow_or_knee := HingeJoint3D.new()
			elbow_or_knee.set_flag(HingeJoint3D.FLAG_USE_LIMIT,true)
			var folded := 2.35-bent
			var straight := .04-bent
			elbow_or_knee.set_param(HingeJoint3D.PARAM_LIMIT_LOWER,minf(straight*FOLD_SIGN*hinge,folded*FOLD_SIGN*hinge))
			elbow_or_knee.set_param(HingeJoint3D.PARAM_LIMIT_UPPER,maxf(straight*FOLD_SIGN*hinge,folded*FOLD_SIGN*hinge))
			constraint = elbow_or_knee
			constraint.transform = joint.global_transform * Transform3D(Basis(Vector3.UP,PI*.5),Vector3.ZERO)
		else:
			# Everything else swings inside a cone around the pose it died in, x: swing, y: twist.
			var socket := ConeTwistJoint3D.new()
			socket.set_param(ConeTwistJoint3D.PARAM_SWING_SPAN,give.x)
			socket.set_param(ConeTwistJoint3D.PARAM_TWIST_SPAN,give.y)
			constraint = socket
			constraint.transform = joint.global_transform * Transform3D(Basis(Vector3.BACK,PI*.5),Vector3.ZERO)
		add_child(constraint)
		constraint.node_a = constraint.get_path_to(segments[parent_index])
		constraint.node_b = constraint.get_path_to(part)
	return index

func pose() -> Array[Transform3D]:
	var result: Array[Transform3D] = []
	for part in segments:
		result.append(part.transform)
	return result

func watch(from: Basis) -> void:
	death_camera = Camera3D.new()
	death_camera.near = .035
	death_camera.fov = 73
	add_child(death_camera)
	camera_offset = from.z*2.35 + from.x*.55 + Vector3.UP*1.05
	_update_camera()
	death_camera.reset_physics_interpolation()
	death_camera.make_current()

func _physics_process(delta: float) -> void:
	if not simulating:
		for i in targets.size():
			segments[i].transform = segments[i].transform.interpolate_with(targets[i],1-exp(-delta*24))
	if death_camera: _update_camera()

func _update_camera() -> void:
	var focus := segments[1].global_position
	var query := PhysicsRayQueryParameters3D.create(focus,focus+camera_offset,1)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	var reach := camera_offset.length()
	if not hit.is_empty(): reach = maxf(.08,focus.distance_to(hit.position)-.13)
	death_camera.global_position = focus+camera_offset.normalized()*reach
	death_camera.look_at(focus)
