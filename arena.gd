extends Node3D
## What every map shares: weapon spots and dropped guns, boxes drawn in batches, lamps, signs and loose rubble.

# Coordinates are in metres. A spawn transform places a player's feet above the deck.
var pickup_nodes: Dictionary = {}
## Set before entering the tree to change what the weapon spots hold: [kind, seconds to refill] by key.
## A spot that is not in here keeps what `armory()` gives it.
var layout := {}
## Where King of the Hill can put its ring: [floor position, radius, name]. The first one opens every round.
var hills := []
## Vehicles and where they are parked: a kind, a spot on the ground and a heading.
var vehicle_spots := []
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
	return 1.45

func _grenade_pair(display: Node3D, sticky: bool) -> void:
	for s: int in [-1, 1]:
		var shell := Models.sticky(display) if sticky else Models.frag(display)
		shell.position.x = .16 * s
		shell.rotation.y = s * .42

## The last word on how the bots' map is worked out, for a map that is not made of boxes.
func tune_bake(_mesh: NavigationMesh) -> void:
	pass

func _process(delta: float) -> void:
	_clock = fmod(_clock + delta, TAU * 100)
	for id: String in pickup_nodes:
		var anchor: Node3D = pickup_nodes[id]
		if anchor.visible and not anchor.has_meta("dropped"):
			var display := anchor.get_node("Display") as Node3D
			display.rotation.y = _clock * 0.9
			display.position.y = 0.12 * sin(_clock * 2)
