extends Node3D

# Coordinates are in metres. A spawn transform places a player's feet above the deck.
var pickup_nodes: Dictionary = {}
## Set before entering the tree to change what the weapon spots hold: [kind, seconds to refill] by key.
## A spot that is not in here keeps what `armory()` gives it.
var layout := {}
## Where King of the Hill can put its ring: [floor position, radius, name]. The first one opens every round.
var hills := []
var _materials: Dictionary = {}
var _batches: Dictionary = {}
var _static_body := StaticBody3D.new()
var _clock := 0.0

const Look = preload("res://look/look.gd")
const Vista = preload("res://look/vista.gd")
const Models = preload("res://player/models.gd")
const Matches = preload("res://match_options.gd")
const UI = preload("res://look/ui.gd")
const WHITE := Color("#eef4f2")
const RED := Color("#ff5a38")
const AZURE := Color("#3f9dff")

## Every weapon spot on the map, without building it: its key, what it holds, where, and the seconds it takes to refill.
static func armory() -> Array:
	var spots := []
	for item: Array in [["shotgun","shotgun",Vector3(0,1.1,0)],["rocket","rocket",Vector3(0,6.05,0)],
			["sniper","sniper",Vector3(0,8.40,-16)],["sword","sword",Vector3(0,8.40,16)],
			["stickies_-1","stickies",Vector3(-19,1.1,8)],["stickies_1","stickies",Vector3(19,1.1,-8)]]:
		spots.append({"key": item[0],"kind": item[1],"at": item[2],"seconds": 18})
	return spots

func _ready() -> void:
	_static_body.name = "Architecture"
	add_child(_static_body)
	_materials = {
		# Floors are mid grey, structure is pale, cover is dark: armour colours stay readable against all three.
		"deck": Look.surface(Color("#6d6d69"), 5, {"alt": Color("#565d61"), "moss_amount": .12, "rough": .72, "stains": .9}),
		"wall": Look.surface(Color("#8f8b80"), 4, {"alt": Color("#767975"), "moss_amount": .16, "rough": .74, "scale": 1.15}),
		"slab": Look.surface(Color("#a39c8d"), 4, {"alt": Color("#88867e"), "moss_amount": .14, "rough": .70}),
		"edge": Look.surface(Color("#59656d"), 4, {"alt": Color("#46525b"), "moss_amount": .10, "rough": .58, "metal": .35}),
		"black": Look.surface(Color("#30363b"), 3, {"metal": .75, "rough": .46, "moss_amount": .0}),
		"white": Look.surface(Color("#c4bfae"), 2, {"moss_amount": .08, "bevel": .02, "metal": .4, "rough": .45}),
		"red_paint": Look.surface(Color("#a83a24"), 4, {"alt": Color("#8a3122"), "moss_amount": .08, "rough": .55}),
		"azure_paint": Look.surface(Color("#2c5f9e"), 4, {"alt": Color("#284f80"), "moss_amount": .08, "rough": .55}),
		"tower": Look.surface(Color("#8f959a"), 4, {"alt": Color("#7a828a"), "scale": 6.0, "bevel": .5, "moss_amount": .1}),
		"amber": Look.glow(Color("#ffb347"), 1.1),
		"azure": Look.glow(AZURE, 1.8),
		"red": Look.glow(RED, 1.5),
		"mint": Look.glow(Look.ENERGY, 2.0),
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
	_debris(Rect2(-32, -22, 64, 44), 150, ["wall", "slab"])
	_flush_geometry()
	for spot: Dictionary in armory(): _pickup(spot)
	_arena_lights()
	hills = [[Vector3.ZERO,4.2,"Under the center platform"],[Vector3(0,0,-16),4.5,"Under the Overlook"],[Vector3(0,0,16),4.5,"Under the Forge"],
		[Vector3(-10.5,0,0),4.2,"West deck"],[Vector3(10.5,0,0),4.2,"East deck"]]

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

## Changes what a spot holds, for the ones that hold something different every time.
func set_pickup_kind(id: String, kind: String) -> void:
	if pickup_nodes.has(id) and pickup_nodes[id].get_meta("weapon") != kind: _set_out(pickup_nodes[id],kind)

## The keys of the spots that hold a random gun.
func random_spots() -> Array:
	return pickup_nodes.keys().filter(func(id): return pickup_nodes[id].has_meta("random"))

## A gun someone let go of. It lies where it landed until it is picked up again.
func add_dropped(key: String, kind: String, at: Vector3, normal: Vector3, yaw: float, fall: float) -> void:
	if pickup_nodes.has(key): return
	var anchor := Node3D.new()
	anchor.name = key
	anchor.position = at+normal*.10
	anchor.set_meta("weapon",kind)
	anchor.set_meta("dropped",true)
	add_child(anchor)
	pickup_nodes[key] = anchor
	if DisplayServer.get_name() == "headless": return
	var display := Node3D.new()
	display.name = "Display"
	anchor.add_child(display)
	var gun := Models.gun(kind,false)
	gun.scale *= 1.25
	display.add_child(gun)
	for part: MeshInstance3D in gun.find_children("*","MeshInstance3D",true,false):
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.visibility_range_end = 45.0
	Look.glow_pool(anchor,-normal*.07,.62,Look.ENERGY,.22,1.0).quaternion = Quaternion(Vector3.UP,normal)
	# On its side, flat against the slope, after dropping from hand height.
	var flat := Quaternion(Vector3.UP,normal)*Quaternion(Vector3.UP,yaw)*Quaternion(Vector3.BACK,PI/2)
	display.quaternion = flat
	if fall > .05:
		display.position.y = fall
		display.quaternion = Quaternion(Vector3.UP,yaw+1.2)*Quaternion(Vector3.BACK,.5)
		var tween := display.create_tween().set_parallel()
		tween.tween_property(display,"position:y",0.0,sqrt(fall*.25)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tween.tween_property(display,"quaternion",flat,sqrt(fall*.25))

func remove_dropped(key: String) -> void:
	if not pickup_nodes.has(key): return
	pickup_nodes[key].queue_free()
	pickup_nodes.erase(key)

func _sky() -> void:
	# Late sun over the sea: long shadows, warm faces and cool shade.
	Look.world(self, Vector3(-40, -34, 0), {"key": Color("#ffd9a6"), "key_energy": 2.3,
		"ambient": Color("#a9b4c0"), "ambient_energy": .9, "fog": Color("#a8b8c6"), "fog_density": .0022, "air": .0045,
		"sky": {"cover": .40, "ring_yaw": 1.05}})
	Vista.coast(self)
	Look.motes(self, Vector3(0, 4, 0), Vector3(30, 4, 21), 140, Color(1, .92, .74, .45))

func _arena_lights() -> void:
	# Team bases glow in their colour; the central lift spills white-cyan light.
	for spot: Array in [[Vector3(-27.5, 3.4, 0), RED, 10.0, 2.6], [Vector3(27.5, 3.4, 0), AZURE, 10.0, 2.6],
			[Vector3(0, 2.4, 0), Look.ENERGY, 6.5, 3.0], [Vector3(0, 6.6, 0), Look.ENERGY, 4.0, 1.2],
			[Vector3(0, 2.6, -16), Color("#ffc98a"), 9.0, 2.2], [Vector3(0, 2.6, 16), Color("#ffc98a"), 9.0, 2.2]]:
		_lamp(spot[0], spot[1], spot[2], spot[3])
	for side: int in [-1, 1]:
		Look.glow_pool(self, Vector3(side * 3.1, .02, 0), 2.2, Look.ENERGY, .22, 1.0)
	_probe(Vector3(0, 6, 0), Vector3(68, 16, 48))

func _lamp(at: Vector3, tint: Color, reach: float, energy: float) -> void:
	var lamp := OmniLight3D.new()
	lamp.position = at
	lamp.light_color = tint
	lamp.light_energy = energy
	lamp.omni_range = reach
	lamp.omni_attenuation = 1.4
	add_child(lamp)

## One captured reflection of the room, so metal and wet stone mirror the map instead of open sky.
func _probe(at: Vector3, size: Vector3) -> void:
	if DisplayServer.get_name() == "headless": return
	var probe := ReflectionProbe.new()
	probe.position = at
	probe.size = size
	probe.max_distance = 600
	probe.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	add_child(probe)

## Scatter loose rubble along wall feet and around cover. Purely visual, never solid.
## Runs after the first physics frame so the floor can be ray-cast.
func _debris(area: Rect2, count: int, surfaces: Array) -> void:
	if DisplayServer.get_name() == "headless":
		return
	# A connection, not an await: a map torn down before that frame would leave a suspended call behind,
	# and the engine crashes on exit when one is still pending.
	get_tree().physics_frame.connect(_scatter.bind(area, count, surfaces), CONNECT_ONE_SHOT)

func _scatter(area: Rect2, count: int, surfaces: Array) -> void:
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
		Look.boxes(self, transforms, _materials[surface], "Rubble_" + surface)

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
		# Thin overlays and distant scenery should not stamp shadows onto the deck.
		Look.boxes(self, transforms, _materials[surface.trim_suffix("_detail")], surface, not surface.ends_with("_detail"))
	_batches.clear()

func _ground() -> void:
	_box(Vector3(0, -1, 0), Vector3(66, 2, 46), "deck", true)
	for z: int in [-1, 1]:
		_box(Vector3(0, 3.3, z * 23), Vector3(66, 6.6, 1), "edge", true)
		_box(Vector3(0, 6.62, z * 22.95), Vector3(66, 0.24, 1.3), "white")
		for x in range(-30, 31, 5):
			_box(Vector3(x, 3.15, 22.55 * z), Vector3(4.8, 5.8, 0.35), "wall", true)
			_box(Vector3(x, 4.72, 22.36 * z), Vector3(3.2, 0.10, 0.06), "mint" if x % 10 == 0 else "black")
			_box(Vector3(x, 0.30, 22.40 * z), Vector3(4.82, 0.5, 0.12), "black")
			_box(Vector3(x + 2.5, 3.2, 22.60 * z), Vector3(0.36, 6.4, 0.5), "black")
	for x: int in [-1, 1]:
		_box(Vector3(x * 33, 4, 0), Vector3(1, 8, 46), "edge", true)
		_box(Vector3(x * 32.95, 8.04, 0), Vector3(1.3, 0.24, 46), "white")
		for z in range(-20, 21, 4):
			_box(Vector3(x * 32.46, 2.2, z), Vector3(0.10, 4.2, 3.7), "wall")
			_box(Vector3(x * 32.44, 6.6, z), Vector3(0.14, 2.5, 3.7), "red_paint" if x < 0 else "azure_paint")
			_box(Vector3(x * 32.42, 4, z + 2), Vector3(0.22, 8, 0.26), "black")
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
		_box(Vector3(28.0 * side, 4.41, z), Vector3(5.6, 0.09, 0.16), trim)
		# Painted bunker faces mark each base from across the map.
		for face: int in [-1, 1]:
			_box(Vector3((22.65 + face * .605) * side, 1.35, z), Vector3(0.03, 1.5, 3.1), trim + "_paint")
	for z: int in [-10, 10]:
		_box(Vector3(x, 4.86, z), Vector3(9.44, 0.16, 0.06), trim)
	_box(Vector3(23.28 * side, 4.86, 0), Vector3(0.06, 0.16, 20.04), trim)
	for z: int in [-1, 1]:
		_box(Vector3(31.3 * side, 2.3, z * 9.4), Vector3(2, 4.6, 1), "edge", true)
		# Forward cover doubles as a tuck-jump shortcut from the open deck to the gallery.
		_box(Vector3(10 * side, 1.25, z * 9.4), Vector3(4, 2.5, 3.4), "slab", true)
		_box(Vector3(10 * side, 2.41, z * 9.4), Vector3(4.03, 0.13, 3.43), trim)
		_box(Vector3(10 * side, 0.25, z * 9.4), Vector3(4.04, 0.5, 3.44), "black")
		_box(Vector3(15.2 * side, 0.85, z * 3.6), Vector3(3.4, 1.7, 2.4), "edge", true)
		_box(Vector3(15.2 * side, 1.6, z * 3.6), Vector3(3.44, 0.18, 2.44), "white")
		_box(Vector3(15.2 * side, 0.12, z * 3.6), Vector3(3.43, 0.24, 2.43), "black")
	_label(title, Vector3(32.46 * side, 5.74, 0), -side * PI * 0.5, 0.016, WHITE)

func _gallery(side: int) -> void:
	var z := 16.0 * side
	_box(Vector3(0, 4.38, z), Vector3(26, 0.84, 8), "slab", true)
	_box(Vector3(0, 4.08, 11.96 * side), Vector3(26, 0.24, 0.09), "black")
	_box(Vector3(0, 4.50, 11.985 * side), Vector3(25.6, 0.07, 0.04), "amber")
	for x in range(-10, 11, 4):
		_box(Vector3(x, 3.95, z), Vector3(0.5, 0.05, 6.6), "black")
	for x: int in [-1, 1]:
		_box(Vector3(5.4 * x, 3.95, z), Vector3(2.4, 0.05, 0.22), "amber")
	for x: int in [-1, 1]:
		# Continuous inclined deck; its surface centerline connects exactly to the landing.
		var slope := -x * atan2(4.8, 12)
		var center := Vector3(19 * x, 2.4, z) - Basis(Vector3.BACK, slope).y * 0.25
		_box(center, Vector3(sqrt(12 * 12 + 4.8 * 4.8), 0.5, 5.0), "deck", true, Vector3(0, 0, slope))
		for lane: int in [-1, 1]:
			_box(center + Vector3(0, 0, lane * 2.5), Vector3(sqrt(12 * 12 + 4.8 * 4.8), 0.3, 0.07), "black", false, Vector3(0, 0, slope))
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
	_box(Vector3(0, 5.0, z), Vector3(6.05, 0.3, 5.05), "black")
	_box(Vector3(0, 4.47, 10.0 * side), Vector3(3.6, 0.66, 4.0), "edge", true)
	for x: int in [-1, 1]:
		_box(Vector3(1.52 * x, 4.81, 10.0 * side), Vector3(0.1, 0.03, 3.9), "amber")
	var marker := "N   /   OVERLOOK" if side == -1 else "S   /   FORGE"
	_label(marker, Vector3(0, 6.3, 13.46 * side), PI if side == 1 else 0.0, 0.009, WHITE)

func _center() -> void:
	_box(Vector3(0, 4.38, 0), Vector3(7.0, 0.84, 7.0), "edge", true)
	_box(Vector3(0, 4.80, 0), Vector3(6.7, 0.02, 6.7), "deck")
	_box(Vector3(0, 3.95, 0), Vector3(5.2, 0.06, 5.2), "black")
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
	# Four great blades lean in over the corners, and thinner spires stand out at sea. All of it is out of reach.
	for x: int in [-1, 1]:
		for z: int in [-1, 1]:
			var lean := Vector3(z * -.16, 0, x * .16)
			var foot := Vector3(43 * x, 0, 33 * z)
			var up := Basis.from_euler(lean).y
			_box(foot + up * 6, Vector3(7, 44, 5), "tower", false, lean)
			_box(foot + up * 24 + Vector3(-1.6 * x, 0, -.8 * z), Vector3(4.2, 32, 3.4), "tower", false, lean)
			_box(foot + up * 20 + Vector3(-3.76 * x, 0, -1.1 * z), Vector3(.14, 26, .5), "mint", false, lean)
			_box(foot + up * 28.2, Vector3(7.5, .8, 5.5), "tower", false, lean)
			var pos := Vector3(29 * x, 5, 22 * z)
			_box(pos, Vector3(3.4, 15, 2), "edge")
			_box(pos + Vector3(0, 0.3, -1.02 * z), Vector3(1.5, 13.7, 0.10), "slab")
			_box(pos + Vector3(0, 3.5, -1.08 * z), Vector3(0.36, 5.7, 0.04), "red" if x < 0 else "azure")
			_box(pos + Vector3(0, 7.6, 0), Vector3(3.9, .4, 2.4), "white")
	for spire: Array in [[Vector3(-96, 0, -88), 74.0], [Vector3(-78, 0, -112), 52.0], [Vector3(104, 0, 82), 82.0],
			[Vector3(122, 0, 58), 48.0], [Vector3(38, 0, -128), 60.0], [Vector3(-52, 0, 126), 66.0]]:
		var tall: float = spire[1]
		var turn := Vector3(0, spire[0].x * .02, 0)
		_box(spire[0] + Vector3.UP * (tall * .5 - 14), Vector3(9, tall, 7), "tower", false, turn)
		_box(spire[0] + Vector3.UP * (tall * .72 - 14), Vector3(5, tall * .9, 11), "tower", false, turn)
		_box(spire[0] + Vector3.UP * (tall * .55 - 14), Vector3(9.4, tall * .6, .6), "mint", false, turn)
	# The outer face of the platform drops away to the water.
	_box(Vector3(0, -9, 0), Vector3(67.5, 14, 47.5), "tower")

func _label(caption: String, pos: Vector3, yaw: float, scale_per_pixel: float, tint: Color) -> void:
	var label := Label3D.new()
	label.text = caption
	label.font = UI.font(true)
	label.font_size = 52
	label.shaded = true
	label.outline_size = 0
	label.pixel_size = scale_per_pixel
	label.modulate = Color(tint, .85)
	label.position = pos
	label.rotation.y = yaw
	add_child(label)

## An empty stand for a weapon spot with the item on it, or null where the layout wants nothing.
func _stand(spot: Dictionary) -> Node3D:
	var plan: Array = layout.get(spot.key,[spot.kind,spot.seconds])
	var kind: String = plan[0]
	if kind == Matches.NONE: return null
	var anchor := Node3D.new()
	anchor.name = str(spot.key).capitalize()
	anchor.position = spot.at
	anchor.set_meta("respawn",plan[1])
	var display := Node3D.new()
	display.name = "Display"
	anchor.add_child(display)
	if kind == Matches.RANDOM:
		anchor.set_meta("random",true)
		kind = Matches.GUNS.pick_random()
	add_child(anchor)
	pickup_nodes[spot.key] = anchor
	_set_out(anchor,kind)
	return anchor

func _set_out(anchor: Node3D, kind: String) -> void:
	anchor.set_meta("weapon",kind)
	var display := anchor.get_node("Display") as Node3D
	for old in display.get_children():
		display.remove_child(old)
		old.queue_free()
	if kind == "camo":
		for axis in [0,1]:
			var ring := TorusMesh.new()
			ring.inner_radius = .24
			ring.outer_radius = .29
			Models.part(display,ring,Vector3.ZERO,Look.ENERGY,true).rotation.x = axis*PI/2
	elif kind in ["frags","stickies"]:
		_grenade_pair(display,kind == "stickies")
	else:
		var gun := Models.gun(kind, false)
		gun.rotation.z = -.14
		gun.scale *= _gun_scale()
		display.add_child(gun)

func _gun_scale() -> float:
	return 1.6

func _pickup(spot: Dictionary) -> void:
	var anchor := _stand(spot)
	if not anchor: return
	# Power weapons sit in a column of light that goes out while they respawn.
	Look.beam(anchor, Vector3.DOWN * 1.05, .62, 2.6, Look.ENERGY, .16)
	_pad(spot.at - Vector3.UP * 1.08, .66, Look.ENERGY)

func _grenade_pair(display: Node3D, sticky: bool) -> void:
	for s: int in [-1, 1]:
		var shell := Models.sticky(display) if sticky else Models.frag(display)
		shell.position.x = .16 * s
		shell.rotation.y = s * .42

## A bronze-rimmed weapon pad, flush enough to walk straight over.
func _pad(at: Vector3, radius: float, tint: Color) -> void:
	for ring: Array in [[radius, .030, false], [radius * .80, .036, true], [radius * .70, .040, false]]:
		var disc := MeshInstance3D.new()
		disc.mesh = Look.prism_mesh(ring[0], ring[1], 16, .008)
		disc.material_override = Look.glow(tint, 1.6) if ring[2] else _pad_metal()
		disc.position = at + Vector3.UP * ring[1] * .5
		disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(disc)

static var _metal: ShaderMaterial

static func _pad_metal() -> ShaderMaterial:
	if not _metal:
		_metal = Look.surface(Color("#3a4146"), 0, {"metal": .8, "rough": .42, "moss_amount": 0.0, "boxed": false})
	return _metal

func _process(delta: float) -> void:
	_clock = fmod(_clock + delta, TAU * 100)
	for id: String in pickup_nodes:
		var anchor: Node3D = pickup_nodes[id]
		if anchor.visible and not anchor.has_meta("dropped"):
			var display := anchor.get_node("Display") as Node3D
			display.rotation.y = _clock * 0.9
			display.position.y = 0.12 * sin(_clock * 2)
