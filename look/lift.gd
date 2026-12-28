extends Node3D
## A flush launch turbine. Only the emission, exhaust and local spill react to a launch.
## The floor, launch radius and trajectory belong to TempleKit.
const Look = preload("res://look/look.gd")
const STEEL := Color("#697784")
const RIM := Color("#96a1a5")
const PLATE := Color("#414b54")
const GASKET := Color("#141c23")
const SAFETY := Color("#e89930")
const LAMP := Color.WHITE

static var deck: ArrayMesh
var housing := ShaderMaterial.new()
var exhaust := ShaderMaterial.new()
var spill := OmniLight3D.new()
var pulse: Tween

func _init(at: Vector3, direction: Vector3, tint: Color) -> void:
	position = at
	basis = Basis.looking_at(direction)
	if not deck: deck = _build_deck()
	var light := Color("#80deff") if tint.s < .15 else tint
	housing.shader = preload("res://look/lift.gdshader")
	housing.set_shader_parameter("tint",light)
	housing.set_shader_parameter("wear",Look.DETAIL)
	_part(deck,housing)
	var air := CylinderMesh.new()
	air.bottom_radius = .48
	air.top_radius = .68
	air.height = 3.2
	air.rings = 10
	air.cap_bottom = false
	air.cap_top = false
	exhaust.shader = preload("res://look/updraft.gdshader")
	exhaust.set_shader_parameter("tint",light)
	exhaust.set_shader_parameter("noise_map",Look.DETAIL)
	_part(air,exhaust).position.y = air.height*.5+.064
	spill.position.y = .54
	spill.light_color = light
	spill.omni_range = 2.55
	spill.light_energy = .48
	add_child(spill)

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
	pulse.tween_method(_power,1.0,0.0,.72).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

func _power(value: float) -> void:
	housing.set_shader_parameter("boost",value)
	exhaust.set_shader_parameter("boost",value)
	spill.light_energy = .48+value*.78

# Bake the entire housing into one draw. UV.x identifies the light inlays.
static func _face(mesh: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, paint: Color) -> void:
	mesh.set_normal((c-a).cross(b-a).normalized())
	mesh.set_color(paint.srgb_to_linear())
	mesh.set_uv(Vector2(1 if paint == LAMP else 0,0))
	for point: Vector3 in [a,b,c,a,c,d]:
		mesh.add_vertex(point)

static func _polar(r: float, y: float, angle: float) -> Vector3:
	return Vector3(sin(angle)*r,y,-cos(angle)*r)

# Inner and outer radii, with independent heights for turned edges and raked vanes.
static func _band(mesh: SurfaceTool, r: float, y: float, outer: float, top: float, paint: Color,
		start := 0.0, sweep := TAU, skew := 0.0, center := Vector3.ZERO) -> void:
	var count := 8 if outer < .03 else maxi(1,ceili(sweep*96/TAU))
	for step in count:
		var a := start+sweep*step/count
		var b := start+sweep*(step+1)/count
		_face(mesh,center+_polar(r,y,a),center+_polar(outer,top,a+skew),
			center+_polar(outer,top,b+skew),center+_polar(r,y,b),paint)

static func _build_deck() -> ArrayMesh:
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Recessed backing and chamfered perimeter.
	_band(mesh,0,.028,.79,.028,GASKET)
	_band(mesh,.733,.067,.771,.055,STEEL)
	_band(mesh,.771,.055,.789,.026,RIM)
	_band(mesh,.789,.026,.798,-.006,GASKET)
	_band(mesh,.514,.052,.532,.081,STEEL)
	_band(mesh,.532,.081,.546,.081,RIM)
	_band(mesh,.546,.081,.556,.052,PLATE)
	_band(mesh,.474,.046,.514,.052,GASKET)
	_band(mesh,.24,.085,.255,.072,RIM)
	_band(mesh,.255,.072,.277,.039,PLATE)
	_band(mesh,.224,.085,.24,.085,STEEL)
	_band(mesh,0,.079,.224,.079,PLATE)
	for i in 8:
		var angle := TAU*i/8
		var span := TAU/8
		_band(mesh,.557,.071,.726,.071,PLATE,angle+.009,span-.018)
		_band(mesh,.726,.071,.733,.064,STEEL,angle+.009,span-.018)
		_band(mesh,.567,.073,.613,.073,GASKET,angle+.036,span-.072)
		_band(mesh,.576,.075,.604,.075,LAMP,angle+.05,span-.10)
		# Fastener sockets and three short safety stripes on alternating panels.
		for offset: float in [.077,span-.077]:
			var p := _polar(.671,0,angle+offset)
			_band(mesh,0,.073,.024,.073,GASKET,0,TAU,0,p)
			_band(mesh,.008,.077,.017,.077,RIM,0,TAU,0,p)
		for j in 3:
			_band(mesh,.638,.073,.705,.073,SAFETY if i%2 else STEEL,angle+.237+j*.084,.049,.06)
	for i in 36:
		var a := TAU*i/36
		_band(mesh,.283,.043,.466,.043,LAMP,a,.035,.13)
		# Each slat has a rolled leading edge over the recessed light source.
		_band(mesh,.278,.067,.477,.069,STEEL,a+.05,.085,.13)
		_face(mesh,_polar(.278,.067,a+.135),_polar(.477,.069,a+.265),
			_polar(.477,.044,a+.29),_polar(.278,.044,a+.16),PLATE)
	# Double inlaid chevron points toward the actual landing.
	for z: float in [-.109,.002]:
		for side: int in [-1,1]:
			var tip := Vector3(0,.082,z)
			var end := tip+Vector3(.139*side,0,.079)
			var width := Vector3.BACK*.047
			if side > 0: _face(mesh,tip,end,end+width,tip+width,LAMP)
			else: _face(mesh,tip,tip+width,end+width,end,LAMP)
	mesh.index()
	return mesh.commit()
