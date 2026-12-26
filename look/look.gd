extends RefCounted
## Shared art direction: monumental, weathered architecture under a strong key light, with bright accents
## reserved for things that matter in a match. Both maps take their sky, light, haze and materials from here.

const SURFACE := preload("res://look/surface.gdshader")
const SKY := preload("res://look/sky.gdshader")
const POOL := preload("res://look/glow_pool.gdshader")
const BEAM := preload("res://look/beam.gdshader")
const DETAIL := preload("res://look/detail.png")
const DETAIL_NORMAL := preload("res://look/detail_normal.png")
const Quality = preload("res://look/quality.gd")

# Palette. Roughly 80% muted environment, 15% team colour, 5% energy.
const STONE := Color("#7d7a6c")
const STONE_ALT := Color("#5d6462")
const SLATE := Color("#4a5356")
const SLATE_ALT := Color("#3a4448")
const MOSS := Color("#4d6136")
const BRONZE := Color("#8d6f42")
const BRASS := Color("#c9a050")
const IRON := Color("#25292a")
const ENERGY := Color("#c6faff")
const TEAL := Color("#3aa597")
const GOLD := Color("#c99a3c")
const RUST := Color("#a24a32")
const SLATE_BLUE := Color("#56769a")

static func surface(base: Color, pattern: int, opts := {}) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SURFACE
	mat.set_shader_parameter("base_color", base)
	mat.set_shader_parameter("alt_color", opts.get("alt", base.darkened(.12).lerp(Color("#3d4a4c"), .35)))
	mat.set_shader_parameter("moss_color", opts.get("moss", MOSS))
	mat.set_shader_parameter("moss_amount", opts.get("moss_amount", .45))
	mat.set_shader_parameter("pattern", pattern)
	mat.set_shader_parameter("bevel", opts.get("bevel", .05))
	mat.set_shader_parameter("boxed", opts.get("boxed", true))
	mat.set_shader_parameter("scale", opts.get("scale", 1.0))
	mat.set_shader_parameter("rough", opts.get("rough", .8))
	mat.set_shader_parameter("metal", opts.get("metal", 0.0))
	mat.set_shader_parameter("carve_depth", opts.get("carve", 1.0))
	mat.set_shader_parameter("stains", opts.get("stains", 1.0))
	mat.set_shader_parameter("wetness", opts.get("wetness", 0.0))
	mat.set_shader_parameter("detail", DETAIL)
	mat.set_shader_parameter("detail_normal", DETAIL_NORMAL)
	return mat

static var _box: ArrayMesh

## A unit cube with a face, edge strip or corner for every vertex normal. surface.gdshader pulls the
## vertices in by a set number of metres, which turns the strips into real chamfers at any scale.
static func box_mesh() -> ArrayMesh:
	if _box: return _box
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var lookup := {}
	for axis in 3:
		for corner in 8:
			var at := Vector3(1 if corner & 1 else -1, 1 if corner & 2 else -1, 1 if corner & 4 else -1)
			var normal := Vector3.ZERO
			normal[axis] = at[axis]
			lookup[[axis, at]] = points.size()
			points.append(at * .5)
			normals.append(normal)
	var indices := PackedInt32Array()
	var tri := func(a: int, b: int, c: int) -> void:
		# Judge the winding on inset positions, where strips and corners have area.
		var inset: Array = [a, b, c].map(func(i): return points[i] - (points[i] - normals[i] * .5) * .2)
		var facing: Vector3 = (inset[2] - inset[0]).cross(inset[1] - inset[0])
		if facing.dot(normals[a] + normals[b] + normals[c]) < 0: indices.append_array([a, c, b])
		else: indices.append_array([a, b, c])
	var quad := func(a: int, b: int, c: int, d: int) -> void:
		tri.call(a, b, c)
		tri.call(b, d, c)
	for axis in 3:
		var u := (axis + 1) % 3
		var v := (axis + 2) % 3
		for side: int in [-1, 1]:
			var face: Array[int] = []
			for i: int in [-1, 1]:
				for j: int in [-1, 1]:
					var at := Vector3.ZERO
					at[axis] = side
					at[u] = i
					at[v] = j
					face.append(lookup[[axis, at]])
			quad.call(face[0], face[1], face[2], face[3])
			for other: int in [-1, 1]:
				# The strip shared by the `axis` face and the `u` face runs along v.
				var strip: Array[int] = []
				for j: int in [-1, 1]:
					var at := Vector3.ZERO
					at[axis] = side
					at[u] = other
					at[v] = j
					strip.append(lookup[[axis, at]])
					strip.append(lookup[[u, at]])
				quad.call(strip[0], strip[1], strip[2], strip[3])
	for corner in 8:
		var at := Vector3(1 if corner & 1 else -1, 1 if corner & 2 else -1, 1 if corner & 4 else -1)
		tri.call(lookup[[0, at]], lookup[[1, at]], lookup[[2, at]])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	_box = ArrayMesh.new()
	_box.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return _box

static var _solids := {}

## A chamfered box of an exact size for ordinary materials. Identical sizes share one mesh.
static func solid_box(size: Vector3, chamfer := .004) -> ArrayMesh:
	var key := [size, chamfer]
	if _solids.has(key): return _solids[key]
	var arrays := box_mesh().surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var cut := minf(chamfer, .28 * minf(size.x, minf(size.y, size.z)))
	for i in points.size():
		points[i] = points[i].sign() * (size * .5 - (Vector3.ONE - normals[i].abs()) * cut)
	arrays[Mesh.ARRAY_VERTEX] = points
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_solids[key] = mesh
	return mesh

## Many boxes of one material in a single draw.
static func boxes(parent: Node3D, transforms: Array, material: Material, title: String, shadows := true) -> MultiMeshInstance3D:
	var instances := MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	instances.mesh = box_mesh() if material is ShaderMaterial and material.shader == SURFACE else BoxMesh.new()
	instances.instance_count = transforms.size()
	for i in transforms.size():
		instances.set_instance_transform(i, transforms[i])
	var model := MultiMeshInstance3D.new()
	model.multimesh = instances
	model.material_override = material
	model.name = title
	if not shadows: model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(model)
	return model

static func unboxed(mat: ShaderMaterial) -> ShaderMaterial:
	var copy := mat.duplicate() as ShaderMaterial
	copy.set_shader_parameter("boxed", false)
	return copy

static func glow(color: Color, energy := 1.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color.darkened(.35)
	mat.roughness = .55
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	return mat

## Sky, sun, bounce light, haze and grading. Quality.apply() trims the expensive parts to the player's preset.
static func world(parent: Node3D, key_rotation := Vector3(-58, -32, 0), opts := {}) -> DirectionalLight3D:
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = SKY
	sky_mat.set_shader_parameter("detail", DETAIL)
	for id: String in opts.get("sky", {}):
		sky_mat.set_shader_parameter(id, opts.sky[id])
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = opts.get("ambient", Color("#8ea6bd"))
	env.ambient_light_sky_contribution = opts.get("ambient_sky", .35)
	env.ambient_light_energy = opts.get("ambient_energy", .7)
	# The OpenGL fallback renders shade much darker and sun much hotter; rebalance so armour stays readable.
	var fallback := RenderingServer.get_current_rendering_method() == "gl_compatibility"
	if fallback:
		env.ambient_light_energy *= 2.1
		env.ambient_light_sky_contribution = .1
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = opts.get("exposure", 1.0)
	env.tonemap_white = 6.0
	env.fog_enabled = true
	env.fog_light_color = opts.get("fog", Color("#9fb0bd"))
	env.fog_light_energy = 1.0
	env.fog_sun_scatter = opts.get("fog_sun", .12)
	env.fog_density = opts.get("fog_density", .003)
	env.fog_sky_affect = 0.0
	env.volumetric_fog_density = opts.get("air", .010)
	env.volumetric_fog_albedo = opts.get("air_tint", Color("#dfe6ea"))
	env.volumetric_fog_anisotropy = .55
	env.volumetric_fog_length = 72.0
	env.volumetric_fog_ambient_inject = .25
	env.volumetric_fog_sky_affect = 0.0
	env.ssao_radius = 1.6
	env.ssao_intensity = 2.6
	env.ssao_power = 1.4
	env.ssao_light_affect = .12
	env.ssil_radius = 6.0
	env.ssil_intensity = 1.1
	env.ssr_max_steps = 48
	env.ssr_fade_in = .12
	env.ssr_fade_out = 1.6
	env.glow_enabled = true
	env.glow_intensity = .55
	env.glow_strength = 1.0
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.15
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	for level in 7:
		env.set_glow_level(level, [0.0, .9, .8, .55, .35, .15, 0.0][level])
	env.adjustment_enabled = true
	env.adjustment_contrast = opts.get("contrast", 1.04)
	env.adjustment_saturation = opts.get("saturation", 1.06)
	var world_env := WorldEnvironment.new()
	world_env.name = "Atmosphere"
	world_env.environment = env
	parent.add_child(world_env)
	var key := DirectionalLight3D.new()
	key.name = "Sun"
	key.rotation_degrees = key_rotation
	key.light_color = opts.get("key", Color("#ffdcae"))
	key.light_energy = opts.get("key_energy", 2.0) * (.62 if fallback else 1.0)
	key.light_angular_distance = .5
	key.light_volumetric_fog_energy = opts.get("shafts", 1.0)
	key.shadow_enabled = true
	key.shadow_blur = 1.1
	key.shadow_bias = .04
	key.shadow_normal_bias = 1.1
	key.directional_shadow_blend_splits = true
	key.directional_shadow_max_distance = 90
	key.directional_shadow_split_1 = .09
	key.directional_shadow_split_2 = .24
	key.directional_shadow_split_3 = .52
	key.light_cull_mask = 0xFFFFF & ~VIEW_LAYER
	parent.add_child(key)
	# The first-person gun cannot use the sun's shadow map, because the player's own body would darken it.
	# It gets a twin of the sun that shade_view() dims whenever the player walks out of the light.
	var twin := key.duplicate() as DirectionalLight3D
	twin.name = "ViewSun"
	twin.shadow_enabled = false
	twin.light_volumetric_fog_energy = 0.0
	twin.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	twin.light_cull_mask = VIEW_LAYER
	parent.add_child(twin)
	_view_sun = weakref(twin)
	_view_sun_energy = key.light_energy
	Quality.adopt(env, key)
	return key

const VIEW_LAYER := 2
static var _view_sun: WeakRef
static var _view_sun_energy := 1.0

static func shade_view(eye: Vector3, space: PhysicsDirectSpaceState3D, delta: float) -> void:
	var twin: DirectionalLight3D = _view_sun.get_ref() if _view_sun else null
	if not twin: return
	var query := PhysicsRayQueryParameters3D.create(eye, eye + twin.global_basis.z * 60.0, 1)
	var goal := _view_sun_energy * (.06 if not space.intersect_ray(query).is_empty() else 1.0)
	twin.light_energy = lerpf(twin.light_energy, goal, 1.0 - exp(-delta * 11.0))

## A soft upright shaft of light over something worth walking to.
static func beam(parent: Node3D, pos: Vector3, radius: float, height: float, tint: Color, strength := .35) -> MeshInstance3D:
	var shell := CylinderMesh.new()
	shell.top_radius = radius
	shell.bottom_radius = radius
	shell.height = height
	shell.radial_segments = 24
	shell.rings = 1
	shell.cap_top = false
	shell.cap_bottom = false
	var mat := ShaderMaterial.new()
	mat.shader = BEAM
	mat.set_shader_parameter("tint", tint)
	mat.set_shader_parameter("strength", strength)
	var inst := MeshInstance3D.new()
	inst.mesh = shell
	inst.material_override = mat
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	inst.position = pos + Vector3.UP * height * .5
	parent.add_child(inst)
	return inst

## Slow dust motes and a few drifting sparks hanging in the air.
static func motes(parent: Node3D, center: Vector3, extents: Vector3, amount := 160, tint := Color(.82, .86, .74, .5), size := .022, rise := .08) -> CPUParticles3D:
	if DisplayServer.get_name() == "headless":
		return null
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = 9.0
	p.preprocess = 9.0
	p.local_coords = false
	p.position = center
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = extents
	p.direction = Vector3(.3, 1, .1)
	p.spread = 60
	p.gravity = Vector3(0, rise, 0)
	p.initial_velocity_min = .02
	p.initial_velocity_max = .14
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = tint
	quad.material = mat
	p.mesh = quad
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0))
	fade.set_color(1, Color(1, 1, 1, 0))
	fade.add_point(.25, Color(1, 1, 1, 1))
	fade.add_point(.75, Color(1, 1, 1, 1))
	p.color_ramp = fade
	p.add_to_group(Quality.AMBIENT_FX)
	p.visible = Quality.ambient_fx()
	parent.add_child(p)
	p.emitting = true
	return p

static func glow_pool(parent: Node3D, pos: Vector3, radius: float, tint: Color, strength := .35, pulse := 0.0) -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = Vector2(radius * 2, radius * 2)
	quad.orientation = PlaneMesh.FACE_Y
	var mat := ShaderMaterial.new()
	mat.shader = POOL
	mat.set_shader_parameter("tint", tint)
	mat.set_shader_parameter("strength", strength)
	mat.set_shader_parameter("pulse", pulse)
	var inst := MeshInstance3D.new()
	inst.mesh = quad
	inst.material_override = mat
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	inst.position = pos
	parent.add_child(inst)
	return inst

## A chamfered n-sided prism whose flat sides sit at `apothem`, so it covers the circle it replaces.
static func prism_mesh(apothem: float, height: float, sides: int, chamfer := .06) -> ArrayMesh:
	var radius := apothem / cos(PI / sides)
	var c := minf(chamfer, minf(height * .3, apothem * .2))
	var rings := [
		[-height * .5, radius - c], [-height * .5 + c, radius],
		[height * .5 - c, radius], [height * .5, radius - c]]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts: Array = []
	for ring: Array in rings:
		var row := PackedVector3Array()
		for i in sides:
			var a := TAU * (i + .5) / sides
			row.append(Vector3(sin(a) * ring[1], ring[0], cos(a) * ring[1]))
		pts.append(row)
	for r in 3:
		for i in sides:
			var j := (i + 1) % sides
			var a: Vector3 = pts[r][i]
			var b: Vector3 = pts[r][j]
			var cc: Vector3 = pts[r + 1][j]
			var d: Vector3 = pts[r + 1][i]
			var normal := (b - a).cross(d - a).normalized()
			if normal.dot(a + cc) < 0:
				normal = -normal
			for v in [a, d, cc, a, cc, b]:
				st.set_normal(normal)
				st.add_vertex(v)
	for cap in [0, 3]:
		var y: float = rings[cap][0]
		var up := Vector3.UP if cap == 3 else Vector3.DOWN
		for i in sides:
			var j := (i + 1) % sides
			var tri := [Vector3(0, y, 0), pts[cap][i], pts[cap][j]] if cap == 0 else [Vector3(0, y, 0), pts[cap][j], pts[cap][i]]
			for v in tri:
				st.set_normal(up)
				st.add_vertex(v)
	return st.commit()

static func prism_shape(apothem: float, height: float, sides: int) -> ConvexPolygonShape3D:
	var radius := apothem / cos(PI / sides)
	var points := PackedVector3Array()
	for y in [-height * .5, height * .5]:
		for i in sides:
			var a := TAU * (i + .5) / sides
			points.append(Vector3(sin(a) * radius, y, cos(a) * radius))
	var shape := ConvexPolygonShape3D.new()
	shape.points = points
	return shape
