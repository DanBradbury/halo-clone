extends Node3D

# Coordinates are in metres. A spawn transform places a player's feet above the deck.
var pickup_nodes: Dictionary = {}
var _materials: Dictionary = {}
var _batches: Dictionary = {}
var _static_body := StaticBody3D.new()
var _clock := 0.0

const DECK := Color("#58696b")
const SLAB := Color("#889b9c")
const EDGE := Color("#283a40")
const BLACK := Color("#182b32")
const WHITE := Color("#e6efe7")
const AMBER := Color("#ffad44")
const AZURE := Color("#4abff2")
const RED := Color("#ff675c")
const MINT := Color("#83ffe1")
const Look = preload("res://look/look.gd")
const PROPS := {"deck": Color("#2b3133"), "edge": Color("#1d2224"), "black": Color("#141719"), "slab": Color("#3b4244")}

func _ready() -> void:
	_static_body.name = "Architecture"
	add_child(_static_body)
	_materials = {
		"deck": Look.surface(Color("#4a5146"), 1, {"alt": Color("#3b4646")}),
		"slab": Look.surface(Color("#646b59"), 1),
		"edge": Look.surface(Look.SLATE, 1, {"alt": Look.SLATE_ALT, "moss_amount": .55}),
		"black": Look.surface(Look.IRON, 3, {"metal": .5, "rough": .62, "moss_amount": .1}),
		"white": Look.surface(Color("#7a7d6c"), 2, {"moss_amount": .2, "bevel": .03}),
		"amber": Look.glow(Color("#d9a24a"), .8),
		"azure": Look.glow(Color("#5b8fd0"), 1.1),
		"red": Look.glow(Color("#c9553b"), 1.1),
		"mint": Look.glow(Look.ENERGY, 2.4),
		"hills": Look.surface(Color("#39413a"), 0, {"stains": .4, "moss_amount": .6}),
		"far": Look.surface(Color("#434c46"), 0, {"stains": .3}),
	}
	for key: String in _materials:
		_batches[key] = []
		_batches[key + "_detail"] = []
	_sky()
	_ground()
	for side: int in [-1, 1]:
		_base(side)
		_gallery(side)
	_center()
	_scenery()
	_debris(Rect2(-32, -22, 64, 44), 220, ["edge", "deck", "slab"])
	_flush_geometry()
	_pickup("shotgun", Vector3(0, 1.1, 0))
	_pickup("rocket", Vector3(0, 6.05, 0))
	_pickup("sniper", Vector3(0, 8.40, -16))
	_pickup("sword", Vector3(0, 8.40, 16))
	_arena_lights()

func spawn_transform(team: int, slot: int) -> Transform3D:
	var side := -1 if team == 0 else 1
	var bay := posmod(slot, 5)
	if team < 0:
		side = -1 if posmod(slot, 2) == 0 else 1
		bay = posmod(floori(float(slot) / 2.0), 5)
	var z: float = [-4.5, 4.5, -12.5, 12.5, -2.6][bay]
	# Look through the gaps beside the bunkers, toward an open crossing or the gallery.
	var destination_z: float = [3.8, -3.8, 0.0, 0.0, -12.0][bay]
	var start := Vector3(27.5 * side, 0.12, z)
	var direction := Vector3(0, start.y, destination_z) - start
	return Transform3D(Basis.looking_at(direction, Vector3.UP), start)

func set_pickup_available(id: String, available: bool) -> void:
	if pickup_nodes.has(id):
		pickup_nodes[id].visible = available

func _sky() -> void:
	Look.world(self, Vector3(-56, -32, 0), {"fog_density": .009, "ambient_energy": .66, "key_energy": .7})
	Look.motes(self, Vector3(0, 4, 0), Vector3(30, 4, 21), 260)

func _arena_lights() -> void:
	# Team bases glow faintly in their colour; the central lift spills white-cyan light.
	for spot: Array in [[Vector3(-27.5, 3.6, 0), Color("#d0583c"), 11.0], [Vector3(27.5, 3.6, 0), Color("#5b8fd0"), 11.0],
			[Vector3(0, 2.3, 0), Look.ENERGY, 6.5], [Vector3(0, 6.6, 0), Look.ENERGY, 4.0]]:
		var lamp := OmniLight3D.new()
		lamp.position = spot[0]
		lamp.light_color = spot[1]
		lamp.light_energy = 1.6
		lamp.omni_range = spot[2]
		lamp.omni_attenuation = 1.6
		add_child(lamp)
	for side: int in [-1, 1]:
		Look.glow_pool(self, Vector3(side * 3.1, .02, 0), 2.2, Look.ENERGY, .22, 1.0)

## Scatter loose rubble along wall feet and around cover. Purely visual, never solid.
## Runs after the first physics frame so the floor can be ray-cast.
func _debris(area: Rect2, count: int, surfaces: Array) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await get_tree().physics_frame
	if not is_inside_tree():
		return
	var space := get_world_3d().direct_space_state
	var rng := RandomNumberGenerator.new()
	rng.seed = 40411
	var piles := {}
	var placed := 0
	var tries := 0
	while placed < count and tries < count * 30:
		tries += 1
		var pos := Vector3(rng.randf_range(area.position.x, area.end.x), 0, rng.randf_range(area.position.y, area.end.y))
		var floor_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 11, pos + Vector3.DOWN * 2, 1))
		if floor_hit.is_empty() or floor_hit.normal.y < .95:
			continue
		var ground: Vector3 = floor_hit.position
		# Rubble gathers where a wall or block meets the floor.
		var near_wall := false
		for dir: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]:
			var from := ground + Vector3.UP * .15
			if not space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + dir * .9, 1)).is_empty():
				near_wall = true
				break
		if not near_wall and rng.randf() > .1:
			continue
		var size := Vector3(rng.randf_range(.06, .28), rng.randf_range(.04, .16), rng.randf_range(.06, .26))
		var tilt := Vector3(rng.randf_range(-.3, .3), rng.randf() * TAU, rng.randf_range(-.3, .3))
		var surface: String = surfaces[rng.randi() % surfaces.size()]
		if not piles.has(surface):
			piles[surface] = []
		piles[surface].append(Transform3D(Basis.from_euler(tilt) * Basis.from_scale(size), ground + Vector3.UP * size.y * .3))
		placed += 1
	for surface: String in piles:
		var transforms: Array = piles[surface]
		var cube := BoxMesh.new()
		cube.material = _materials[surface]
		var instances := MultiMesh.new()
		instances.transform_format = MultiMesh.TRANSFORM_3D
		instances.mesh = cube
		instances.instance_count = transforms.size()
		for i in transforms.size():
			instances.set_instance_transform(i, transforms[i])
		var model := MultiMeshInstance3D.new()
		model.multimesh = instances
		model.name = "Rubble_" + surface
		model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(model)

func _box(center: Vector3, size: Vector3, surface: String, solid := false, rotation_rads := Vector3.ZERO) -> void:
	var orientation := Basis.from_euler(rotation_rads)
	var batch := surface if solid else surface + "_detail"
	_batches[batch].append(Transform3D(orientation * Basis.from_scale(size), center))
	if solid:
		var box := BoxShape3D.new()
		box.size = size
		var collider := CollisionShape3D.new()
		collider.shape = box
		collider.transform = Transform3D(orientation, center)
		_static_body.add_child(collider)

func _flush_geometry() -> void:
	for surface: String in _batches:
		var transforms: Array = _batches[surface]
		if transforms.is_empty():
			continue
		var cube := BoxMesh.new()
		cube.material = _materials[surface.trim_suffix("_detail")]
		var instances := MultiMesh.new()
		instances.transform_format = MultiMesh.TRANSFORM_3D
		instances.mesh = cube
		instances.instance_count = transforms.size()
		for i in transforms.size():
			instances.set_instance_transform(i, transforms[i])
		var model := MultiMeshInstance3D.new()
		model.multimesh = instances
		model.name = surface
		# Thin overlays and distant scenery should not stamp shadows onto the deck.
		if surface.ends_with("_detail"):
			model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(model)
	_batches.clear()

func _ground() -> void:
	_box(Vector3(0, -1, 0), Vector3(66, 2, 46), "deck", true)
	for x in range(-32, 33, 4):
		_box(Vector3(x, 0.004, 0), Vector3(0.034, 0.01, 46), "edge")
	for z in range(-22, 23, 4):
		_box(Vector3(0, 0.006, z), Vector3(66, 0.01, 0.035), "edge")
	for z: int in [-1, 1]:
		_box(Vector3(0, 3.3, z * 23), Vector3(66, 6.6, 1), "edge", true)
		_box(Vector3(0, 6.4, z * 22.48), Vector3(65, 0.12, 0.08), "slab")
		for x in range(-30, 31, 5):
			_box(Vector3(x, 3.15, 22.55 * z), Vector3(4.8, 5.8, 0.35), "deck", true)
			_box(Vector3(x, 3.1, 22.34 * z), Vector3(3.2, 0.12, 0.08), "white")
	for x: int in [-1, 1]:
		_box(Vector3(x * 33, 4, 0), Vector3(1, 8, 46), "edge", true)
	# Clear collision boundary above the retaining walls keeps rocket jumps inside the map.
	for side: int in [-1, 1]:
		for edge in [Vector3(33.5 * side, 27, 0), Vector3(0, 27, 23.5 * side)]:
			var barrier := CollisionShape3D.new()
			var shape := BoxShape3D.new()
			shape.size = Vector3(1, 56, 49) if edge.x != 0 else Vector3(69, 56, 1)
			barrier.shape = shape
			barrier.position = edge
			_static_body.add_child(barrier)

func _base(side: int) -> void:
	var trim := "red" if side == -1 else "azure"
	var title := "WEST    /    01" if side == -1 else "EAST    /    02"
	var x := 28.0 * side
	_box(Vector3(x, 4.85, 0), Vector3(9.4, 0.7, 20), "slab", true)
	_box(Vector3(x, 4.48, 0), Vector3(9.3, 0.08, 19.8), "black")
	for z: int in [-8, 0, 8]:
		_box(Vector3(22.65 * side, 1.6, z), Vector3(1.2, 3.2, 3.7), "slab", true)
		_box(Vector3(21.99 * side, 2.35, z), Vector3(0.14, 0.30, 3.7), trim)
		_box(Vector3(28.0 * side, 4.51, z), Vector3(4.4, 0.09, 0.15), trim)
	for z: int in [-1, 1]:
		_box(Vector3(31.3 * side, 2.3, z * 9.4), Vector3(2, 4.6, 1), "edge", true)
		# Forward cover doubles as a tuck-jump shortcut from the open deck to the gallery.
		_box(Vector3(10 * side, 1.25, z * 9.4), Vector3(4, 2.5, 3.4), "slab", true)
		_box(Vector3(10 * side, 2.41, z * 9.4), Vector3(4.03, 0.13, 3.43), trim)
		_box(Vector3(10 * side, 0.35, z * 9.4), Vector3(4.03, 0.5, 3.43), "edge")
		_box(Vector3(15.2 * side, 0.85, z * 3.6), Vector3(3.4, 1.7, 2.4), "edge", true)
		_box(Vector3(15.2 * side, 1.6, z * 3.6), Vector3(3.44, 0.18, 2.44), "slab")
	_label(title, Vector3(32.46 * side, 5.74, 0), -side * PI * 0.5, 0.016, WHITE)

func _gallery(side: int) -> void:
	var z := 16.0 * side
	_box(Vector3(0, 4.38, z), Vector3(26, 0.84, 8), "slab", true)
	_box(Vector3(0, 4.08, 11.96 * side), Vector3(26, 0.24, 0.09), "black")
	for x: int in [-1, 1]:
		# Continuous inclined deck; its surface centerline connects exactly to the landing.
		var slope := -x * atan2(4.8, 12)
		var center := Vector3(19 * x, 2.4, z) - Basis(Vector3.BACK, slope).y * 0.25
		_box(center, Vector3(sqrt(12 * 12 + 4.8 * 4.8), 0.5, 5.0), "deck", true, Vector3(0, 0, slope))
		for step in range(1, 12):
			var height := (12 - step) * 0.4
			for lane: int in [-1, 1]:
				_box(Vector3((13 + step) * x, height + 0.02, z + lane * 2.22), Vector3(0.55, 0.03, 0.12), "amber", false, Vector3(0, 0, slope))
		_box(Vector3(8.8 * x, 1.96, z), Vector3(1.35, 3.92, 4.0), "edge", true)
		_box(Vector3(8 * x, 5.42, z + side * 2.6), Vector3(3.8, 1.24, 1.1), "edge", true)
		# Two ordinary jumps or a direct crouch jump reach the weapon perch.
		_box(Vector3(4.7 * x, 5.40, z), Vector3(2.4, 1.20, 3.0), "edge", true)
	_box(Vector3(0, 6.05, z), Vector3(6, 2.5, 5), "deck", true)
	_box(Vector3(0, 7.22, z), Vector3(6.04, 0.14, 5.04), "white")
	_box(Vector3(0, 4.47, 10.0 * side), Vector3(3.6, 0.66, 4.0), "edge", true)
	for x: int in [-1, 1]:
		_box(Vector3(1.52 * x, 4.81, 10.0 * side), Vector3(0.1, 0.03, 3.9), "amber")
	var marker := "N   /   OVERLOOK" if side == -1 else "S   /   FORGE"
	_label(marker, Vector3(0, 6.3, 13.46 * side), PI if side == 1 else 0.0, 0.009, WHITE)

func _center() -> void:
	_box(Vector3(0, 4.38, 0), Vector3(7.0, 0.84, 7.0), "edge", true)
	_box(Vector3(0, 4.80, 0), Vector3(6.7, 0.02, 6.7), "slab")
	for side: int in [-1, 1]:
		_box(Vector3(0, 4.46, side * 3.51), Vector3(5.4, 0.12, 0.08), "amber")
		_box(Vector3(side * 3.51, 4.46, 0), Vector3(0.08, 0.12, 5.4), "amber")
		# Socket for the gravity suspension, leaving the shotgun lane open under the platform.
		_box(Vector3(side * 3.1, 0.8, 0), Vector3(0.88, 1.6, 3), "edge", true)
		_box(Vector3(side * 3.1, 1.62, 0), Vector3(0.75, 0.05, 2.6), "mint")
		_box(Vector3(side * 3.1, 3.91, 0), Vector3(0.75, 0.08, 2.6), "mint")
	for y in [0.02, 4.83]:
		for i in 16:
			var a := i * TAU / 16.0
			_box(Vector3(1.25 * sin(a), y, 1.25 * cos(a)), Vector3(0.39, 0.026, 0.10), "amber", false, Vector3(0, a, 0))

func _scenery() -> void:
	# Broken orbital ribs frame the skyline. All distant scenery shares the static mesh batches.
	for side: int in [-1, 1]:
		for i in range(5, 30):
			var a := PI * i / 34.0
			var rib_center := Vector3(61.0 * cos(a), -15 + 61.0 * sin(a), 76 * side)
			_box(rib_center, Vector3(2.7, 5.7, 2.3), "far", false, Vector3(0, 0, a))
			if i % 4 == 0:
				_box(rib_center + Vector3(0, 0, -1.19 * side), Vector3(2.0, 0.8, 0.1), "white", false, Vector3(0, 0, a))
	var rng := RandomNumberGenerator.new()
	rng.seed = 70591
	for i in 95:
		var a := i * TAU / 95.0
		var radius := rng.randf_range(65, 113)
		var height := rng.randf_range(15, 47)
		var width := rng.randf_range(4.0, 13.0)
		var pos := Vector3(radius * sin(a), height * 0.5 - 20, radius * cos(a))
		_box(pos, Vector3(width, height, width), "hills" if radius < 80 else "far", false, Vector3(0.06, a * 2, -0.1))
	for x: int in [-1, 1]:
		for z: int in [-1, 1]:
			var pos := Vector3(29 * x, 5, 22 * z)
			_box(pos, Vector3(3.4, 15, 2), "edge")
			_box(pos + Vector3(0, 0.3, -1.02 * z), Vector3(1.5, 13.7, 0.10), "slab")
			_box(pos + Vector3(0, 3.5, -1.08 * z), Vector3(0.36, 5.7, 0.04), "amber")

func _label(caption: String, pos: Vector3, yaw: float, scale_per_pixel: float, tint: Color) -> void:
	var label := Label3D.new()
	label.text = caption
	label.font_size = 52
	label.outline_size = 0
	label.pixel_size = scale_per_pixel
	label.modulate = Color(tint.lerp(Color("#9fb3a8"), .45), .8)
	label.position = pos
	label.rotation.y = yaw
	add_child(label)

func _pickup(id: String, pos: Vector3) -> void:
	var anchor := Node3D.new()
	anchor.name = id.capitalize()
	anchor.position = pos
	anchor.set_meta("weapon", id)
	add_child(anchor)
	pickup_nodes[id] = anchor
	var display := Node3D.new()
	display.name = "Display"
	anchor.add_child(display)
	match id:
		"rocket":
			for offset in [-0.18, 0.18]:
				_item_part(display, Vector3(0, offset, 0), Vector3(1.75, 0.29, 0.32), "deck")
				_item_part(display, Vector3(0.71, offset, 0), Vector3(0.17, 0.32, 0.35), "amber")
			_item_part(display, Vector3(-0.35, -0.43, 0), Vector3(0.20, 0.30, 0.18), "black")
		"sword":
			_item_part(display, Vector3(-0.52, -0.24, 0), Vector3(0.45, 0.13, 0.14), "slab")
			for side: int in [-1, 1]:
				var blade := _item_part(display, Vector3(0.26, -0.06, side * 0.11), Vector3(1.35, 0.14, 0.08), "mint")
				blade.rotation.z = 0.22
		"sniper", "shotgun":
			var sniper := id == "sniper"
			_item_part(display, Vector3(-0.16, 0, 0), Vector3(0.95, 0.24, 0.24), "deck")
			_item_part(display, Vector3(-0.72, -0.07, 0), Vector3(0.40, 0.27, 0.22), "edge")
			_item_part(display, Vector3(0.67, 0.06, 0), Vector3(0.98 if sniper else 0.67, 0.12, 0.13), "black")
			_item_part(display, Vector3(-0.33, -0.19, 0), Vector3(0.16, 0.29, 0.15), "black")
			if sniper:
				_item_part(display, Vector3(-0.12, 0.21, 0), Vector3(0.48, 0.16, 0.14), "black")
				_item_part(display, Vector3(0.13, 0.21, 0), Vector3(0.04, 0.13, 0.12), "azure")
			else:
				_item_part(display, Vector3(0.34, -0.07, 0), Vector3(0.35, 0.16, 0.22), "amber")

func _item_part(parent: Node3D, pos: Vector3, size: Vector3, surface: String) -> MeshInstance3D:
	var box := BoxMesh.new()
	box.size = size
	if PROPS.has(surface):
		var matte := StandardMaterial3D.new()
		matte.albedo_color = PROPS[surface]
		matte.roughness = .78
		matte.metallic = .35
		box.material = matte
	else:
		box.material = _materials[surface]
	var mesh := MeshInstance3D.new()
	mesh.mesh = box
	mesh.position = pos
	parent.add_child(mesh)
	return mesh

func _process(delta: float) -> void:
	_clock = fmod(_clock + delta, TAU * 100)
	for id: String in pickup_nodes:
		var anchor: Node3D = pickup_nodes[id]
		if anchor.visible:
			var display := anchor.get_node("Display") as Node3D
			display.rotation.y = _clock * 0.9
			display.position.y = 0.12 * sin(_clock * 2)
