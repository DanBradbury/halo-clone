extends RefCounted
## Everything beyond the walls: a ring of mountains around open water. Scenery only; nobody can reach it.

const Look = preload("res://look/look.gd")

static func coast(parent: Node3D, sea_level := -12.0) -> void:
	if DisplayServer.get_name() == "headless": return
	var ranges := MeshInstance3D.new()
	ranges.name = "Mountains"
	ranges.mesh = _mountains(sea_level)
	var ground := ShaderMaterial.new()
	ground.shader = preload("res://look/terrain.gdshader")
	ground.set_shader_parameter("detail", Look.DETAIL)
	ranges.material_override = ground
	ranges.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(ranges)
	var sea := MeshInstance3D.new()
	sea.name = "Sea"
	var plane := PlaneMesh.new()
	plane.size = Vector2(1500, 1500)
	sea.mesh = plane
	var water := ShaderMaterial.new()
	water.shader = preload("res://look/sea.gdshader")
	water.set_shader_parameter("detail_normal", Look.DETAIL_NORMAL)
	sea.material_override = water
	sea.position.y = sea_level
	sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(sea)

static func _mountains(floor_y: float) -> ArrayMesh:
	const SPOKES := 360
	const RINGS := 60
	var ridges := FastNoiseLite.new()
	ridges.seed = 812
	ridges.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	ridges.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	ridges.fractal_octaves = 5
	ridges.fractal_gain = .42
	ridges.frequency = .0044
	var massif := FastNoiseLite.new()
	massif.seed = 97
	massif.frequency = .0045
	var points := PackedVector3Array()
	for ring in RINGS:
		var t := float(ring) / (RINGS - 1)
		var radius := lerpf(125.0, 470.0, pow(t, 1.25))
		for spoke in SPOKES:
			var a := TAU * spoke / SPOKES
			var x := sin(a) * radius
			var z := cos(a) * radius
			var broad := clampf(massif.get_noise_2d(x, z) * 1.5 + .50, .08, 1.0)
			var ridge := ridges.get_noise_2d(x, z) * .5 + .5
			var climb := smoothstep(0.0, .42, t) * (1.0 - .35 * smoothstep(.75, 1.0, t))
			points.append(Vector3(x, floor_y - 6.0 + climb * (14.0 + 128.0 * broad * ridge), z))
	var normals := PackedVector3Array()
	normals.resize(points.size())
	var indices := PackedInt32Array()
	for ring in RINGS - 1:
		for spoke in SPOKES:
			var next := (spoke + 1) % SPOKES
			var a := ring * SPOKES + spoke
			var b := ring * SPOKES + next
			var c := a + SPOKES
			var d := b + SPOKES
			indices.append_array([a, c, b, b, c, d])
			var normal := (points[b] - points[a]).cross(points[c] - points[a])
			if normal.y < 0: normal = -normal
			for i: int in [a, b, c, d]: normals[i] += normal
	for i in normals.size(): normals[i] = normals[i].normalized()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
