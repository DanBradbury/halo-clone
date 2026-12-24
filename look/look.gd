extends RefCounted
## Shared art direction: heavy, dim and weathered with rare bright accents.
## Both maps take their sky, light, haze and surface materials from here.

const SURFACE := preload("res://look/surface.gdshader")
const SKY := preload("res://look/sky.gdshader")
const POOL := preload("res://look/glow_pool.gdshader")

# Palette. Roughly 80% muted environment, 15% team colour, 5% energy.
const STONE := Color("#5e6459")
const STONE_ALT := Color("#454f50")
const SLATE := Color("#323b39")
const SLATE_ALT := Color("#2a3133")
const MOSS := Color("#3a4a36")
const BRONZE := Color("#5a5038")
const BRASS := Color("#8c7442")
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
	mat.set_shader_parameter("bevel", opts.get("bevel", .07))
	mat.set_shader_parameter("boxed", opts.get("boxed", true))
	mat.set_shader_parameter("scale", opts.get("scale", 1.0))
	mat.set_shader_parameter("rough", opts.get("rough", .88))
	mat.set_shader_parameter("metal", opts.get("metal", 0.0))
	mat.set_shader_parameter("carve_depth", opts.get("carve", 1.0))
	mat.set_shader_parameter("stains", opts.get("stains", 1.0))
	return mat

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

## Overcast sky, low-key fill, soft key light, haze and mild bloom.
static func world(parent: Node3D, key_rotation := Vector3(-58, -32, 0), opts := {}) -> DirectionalLight3D:
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = SKY
	sky_mat.set_shader_parameter("cover", opts.get("cover", .58))
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = opts.get("ambient", Color("#7c8782"))
	env.ambient_light_energy = opts.get("ambient_energy", .62)
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = opts.get("exposure", 1.05)
	env.tonemap_white = 5.0
	env.fog_enabled = true
	env.fog_light_color = opts.get("fog", Color("#56625d"))
	env.fog_light_energy = 1.0
	env.fog_density = opts.get("fog_density", .011)
	env.fog_sky_affect = .35
	env.fog_aerial_perspective = .25
	env.glow_enabled = true
	env.glow_intensity = .9
	env.glow_strength = 1.0
	env.glow_bloom = .02
	env.glow_hdr_threshold = .85
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.set_glow_level(0, 0.0)
	env.set_glow_level(1, 1.0)
	env.set_glow_level(2, .8)
	env.set_glow_level(3, .6)
	env.set_glow_level(4, .3)
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = .86
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	parent.add_child(world_env)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = key_rotation
	key.light_color = opts.get("key", Color("#d8d6bd"))
	key.light_energy = opts.get("key_energy", .62)
	key.shadow_enabled = true
	key.shadow_opacity = .82
	key.shadow_blur = 1.6
	key.shadow_bias = .035
	key.shadow_normal_bias = .65
	key.directional_shadow_blend_splits = true
	key.directional_shadow_max_distance = 62
	parent.add_child(key)
	return key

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
