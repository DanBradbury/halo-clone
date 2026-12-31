extends Node3D
## A hill as players see it: emitters set into the floor, the ring they throw, a curtain of light around it and a
## shaft above. Purely for show. hill.gd decides who holds it and calls `mark`, `open` and `close`.

const Look = preload("res://look/look.gd")
const Style = preload("res://hill/hill_style.gd")
const Quality = preload("res://look/quality.gd")
const WALL_HEIGHT := 2.4
const EMITTERS := 12
const PILLAR := 42.0

var radius: float
## The time left, or the countdown. hill.gd keeps it up to date.
var share := 0.0
var floor_light := ShaderMaterial.new()
var wall := ShaderMaterial.new()
var pillar := ShaderMaterial.new()
var caps := StandardMaterial3D.new()
var lamp := OmniLight3D.new()
var sparks := CPUParticles3D.new()
var emitters: Array[MultiMeshInstance3D] = []
var shaft: MeshInstance3D
var fitted := false

# Where each of these is heading, and where it is now.
var wanted_power := 0.0
var power := 0.0
var wanted_live := 0.0
var live := 0.0
var wanted_contest := 0.0
var contest := 0.0
var flash := 0.0
var sweep := 1.0
var burst := 1.0
var team := -1
var tint := Style.COMING
var old_tint := Style.COMING

func _init(at: Vector3, size: float) -> void:
	position = at
	radius = size
	floor_light.shader = preload("res://hill/floor.gdshader")
	wall.shader = preload("res://hill/wall.gdshader")
	pillar.shader = preload("res://hill/pillar.gdshader")
	for mat: ShaderMaterial in [floor_light,wall,pillar]:
		mat.set_shader_parameter("radius",radius)
		mat.set_shader_parameter("red",Style.WORLD[0])
		mat.set_shader_parameter("blue",Style.WORLD[1])
	wall.set_shader_parameter("height",WALL_HEIGHT)
	wall.set_shader_parameter("noise_map",Look.DETAIL)
	var reach := radius*1.5
	floor_light.set_shader_parameter("reach",reach)
	var ground := QuadMesh.new()
	ground.size = Vector2.ONE*reach*2
	ground.orientation = PlaneMesh.FACE_Y
	# Over the inlays some floors have, and under everything that stands on them.
	_part(ground,floor_light).position.y = .075
	_part(_curtain(radius,WALL_HEIGHT,96),wall).position.y = .06
	lamp.position.y = 1.7
	lamp.omni_range = radius*2.1
	lamp.omni_attenuation = 1.1
	lamp.light_energy = 0
	add_child(lamp)
	_sparks()
	hide()

func _part(shape: Mesh, material: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = shape
	part.material_override = material
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(part)
	return part

## An open tube. UV.x runs once around it and UV.y from the foot to the top.
static func _curtain(around: float, height: float, sides: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in sides:
		for corner: Vector2i in [Vector2i(0,0),Vector2i(0,1),Vector2i(1,1),Vector2i(0,0),Vector2i(1,1),Vector2i(1,0)]:
			var share_of := float(i+corner.x)/sides
			var out := Vector3(sin(TAU*share_of),0,cos(TAU*share_of))
			st.set_normal(out)
			st.set_uv(Vector2(share_of,corner.y))
			st.add_vertex(out*around+Vector3.UP*height*corner.y)
	return st.commit()

func _sparks() -> void:
	sparks.amount = 54
	sparks.lifetime = 2.6
	sparks.local_coords = true
	sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	sparks.emission_ring_axis = Vector3.UP
	sparks.emission_ring_height = .1
	sparks.emission_ring_radius = radius+.05
	sparks.emission_ring_inner_radius = radius-.25
	sparks.direction = Vector3.UP
	sparks.spread = 6
	sparks.gravity = Vector3(0,.25,0)
	sparks.initial_velocity_min = .45
	sparks.initial_velocity_max = 1.3
	sparks.scale_amount_min = .5
	var quad := QuadMesh.new()
	quad.size = Vector2(.028,.085)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color(1.5,1.5,1.5)
	quad.material = mat
	sparks.mesh = quad
	var fade := Gradient.new()
	fade.set_color(0,Color(1,1,1,0))
	fade.set_color(1,Color(1,1,1,0))
	fade.add_point(.12,Color.WHITE)
	fade.add_point(.5,Color(1,1,1,.7))
	sparks.color_ramp = fade
	sparks.emitting = false
	sparks.add_to_group(Quality.AMBIENT_FX)
	sparks.visible = Quality.ambient_fx()
	add_child(sparks)

## Sets the emitters down where there is floor for them, and stops the shaft at the ceiling.
func _fit() -> void:
	fitted = true
	var space := get_world_3d().direct_space_state
	var feet: Array[Transform3D] = []
	for i in EMITTERS:
		var bearing := TAU*(i+.5)/EMITTERS
		var at := Vector3(sin(bearing),0,cos(bearing))*radius
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(global_position+at+Vector3.UP*1.4,global_position+at+Vector3.DOWN*.4,1))
		if not hit.is_empty() and absf(hit.position.y-global_position.y) < .08: feet.append(Transform3D(Basis(Vector3.UP,bearing),at))
	caps.albedo_color = Color.BLACK
	caps.emission_enabled = true
	var steel := Look.surface(Color("#39424a"),0,{"metal": .8,"rough": .40,"moss_amount": 0.0,"boxed": false})
	for layer: Array in [[Look.prism_mesh(.21,.09,8,.02),steel,.045],[Look.prism_mesh(.115,.05,8,.008),caps,.095]]:
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.mesh = layer[0]
		many.instance_count = feet.size()
		for i in feet.size(): many.set_instance_transform(i,feet[i].translated_local(Vector3.UP*layer[2]))
		var node := MultiMeshInstance3D.new()
		node.multimesh = many
		node.material_override = layer[1]
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		emitters.append(node)
	var from := global_position+Vector3(radius*.3,2.2,radius*.3)
	var roof := space.intersect_ray(PhysicsRayQueryParameters3D.create(from,from+Vector3.UP*PILLAR,1))
	if not roof.is_empty(): return
	shaft = _part(_curtain(.42,PILLAR,20),pillar)
	shaft.position.y = 3.4

## Shows where the next hill is. It cannot score yet.
func mark() -> void:
	if wanted_power == 0.0:
		_recolour(Style.COMING,true)
		live = 0
		contest = 0
	team = -1
	wanted_power = 1.0
	wanted_live = 0.0
	wanted_contest = 0.0
	show()

func open(holder: int, both: bool) -> void:
	show()
	wanted_power = 1.0
	if wanted_live == 0.0:
		wanted_live = 1.0
		flash = 1.0
		burst = 0.0
		team = -1
		_recolour(Style.NEUTRAL)
	if holder != team and not (both and holder < 0):
		team = holder
		if holder >= 0: flash = 1.0
		_recolour(Style.glow(holder))
	wanted_contest = float(both)

func close() -> void:
	wanted_power = 0.0
	wanted_live = 0.0
	wanted_contest = 0.0

func _recolour(to: Color, at_once := false) -> void:
	old_tint = to if at_once else old_tint.lerp(tint,sweep)
	tint = to
	sweep = 1.0 if at_once else 0.0

func _process(delta: float) -> void:
	if not visible: return
	if not fitted: _fit()
	power = move_toward(power,wanted_power,delta*(1.5 if wanted_power > 0 else 2.6))
	if power <= 0 and wanted_power <= 0:
		sparks.emitting = false
		hide()
		return
	live = move_toward(live,wanted_live,delta*3.0)
	contest = move_toward(contest,wanted_contest,delta*5.0)
	flash = maxf(0.0,flash-delta*1.5)
	sweep = minf(1.0,sweep+delta*2.4)
	burst = minf(1.0,burst+delta*1.25)
	var now := old_tint.lerp(tint,sweep)
	for mat: ShaderMaterial in [floor_light,wall,pillar]:
		mat.set_shader_parameter("tint",tint)
		mat.set_shader_parameter("old_tint",old_tint)
		mat.set_shader_parameter("sweep",sweep)
		mat.set_shader_parameter("contest",contest)
		mat.set_shader_parameter("live",live)
		mat.set_shader_parameter("power",power)
		mat.set_shader_parameter("flash",flash)
		mat.set_shader_parameter("share",share)
	floor_light.set_shader_parameter("burst",burst)
	var camera := get_viewport().get_camera_3d()
	if camera:
		var off := camera.global_position-global_position
		var near := off.y > -1.0 and off.y < 4.5
		floor_light.set_shader_parameter("facing",atan2(off.x,off.z))
		var there := 1.0-smoothstep(radius-.8,radius+.4,Vector2(off.x,off.z).length()) if near else 0.0
		for mat: ShaderMaterial in [floor_light,wall]: mat.set_shader_parameter("within",there)
	if contest > 0: now = now.lerp(Style.WORLD[int(fmod(Time.get_ticks_msec()*.0022,2.0))],contest)
	lamp.light_color = now.lerp(Color.WHITE,.15)
	lamp.light_energy = power*(lerpf(.35,1.0,live)+flash*1.8)
	caps.emission = now
	caps.emission_energy_multiplier = power*(lerpf(1.1,2.4,live)+flash*3.0)
	sparks.color = now.lerp(Color.WHITE,.25)
	sparks.emitting = power > .5 and live > .5
	for node in emitters: node.position.y = lerpf(-.13,0.0,smoothstep(0,1,power))
