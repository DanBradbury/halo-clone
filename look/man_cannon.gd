extends Node3D
## The light of a man cannon: chevrons streaming up the first stretch of the arc, air rushing off the pad and a lamp.
## The housing is part of the map, and the trigger and trajectory belong to TempleKit.
const Look = preload("res://look/look.gd")
## Seconds of flight the stream covers, and its width in metres.
const STREAM := .42
const WIDTH := 1.5

var stream := ShaderMaterial.new()
var lamp := OmniLight3D.new()
var hoops: StandardMaterial3D
var pulse: Tween

func _init(at: Vector3, launch: Vector3, gravity: float, tint: Color) -> void:
	position = at
	basis = Basis.looking_at(launch*Vector3(1,0,1))
	var reach := Vector2(launch.x,launch.z).length()
	var arc := func(t: float) -> Vector3: return Vector3(0,.12+launch.y*t-gravity*t*t*.5,-reach*t)
	stream.shader = preload("res://look/man_cannon.gdshader")
	stream.set_shader_parameter("tint",tint)
	_part(_ribbon(arc),stream)
	# Three hoops around the path show where it leads, even from the side.
	hoops = Look.glow(tint,1.6)
	for i in 3:
		var t := .09+i*.085
		var ring := TorusMesh.new()
		ring.inner_radius = 1.16+i*.07
		ring.outer_radius = ring.inner_radius+.07
		ring.rings = 40
		ring.ring_segments = 6
		var hoop := _part(ring,hoops)
		hoop.position = arc.call(t)+Vector3.UP*.95
		hoop.rotation.x = atan2(launch.y,reach)-PI/2
	lamp.position = Vector3(0,1.1,-.8)
	lamp.light_color = tint
	lamp.light_energy = 1.4
	lamp.omni_range = 6.0
	add_child(lamp)

func _ribbon(arc: Callable) -> ArrayMesh:
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	const STEPS := 16
	for i in STEPS:
		var a: Vector3 = arc.call(STREAM*i/STEPS)
		var b: Vector3 = arc.call(STREAM*(i+1)/STEPS)
		var corners := [[a,-1,i],[b,-1,i+1],[b,1,i+1],[a,-1,i],[b,1,i+1],[a,1,i]]
		for corner: Array in corners:
			mesh.set_uv(Vector2(corner[1]*.5+.5,float(corner[2])/STEPS))
			mesh.add_vertex(corner[0]+Vector3.RIGHT*corner[1]*WIDTH*.5)
	return mesh.commit()

func _part(shape: Mesh, material: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = shape
	part.material_override = material
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(part)
	return part

func fire() -> void:
	if pulse: pulse.kill()
	_power(1.0)
	pulse = create_tween()
	pulse.tween_method(_power,1.0,0.0,.9).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

func _power(value: float) -> void:
	stream.set_shader_parameter("boost",value)
	hoops.emission_energy_multiplier = 1.6+value*3.0
	lamp.light_energy = 1.4+value*4.0
