extends SceneTree
## Takes the pictures behind the README, straight from the game. tools/readme_art.py runs this and draws the labels.
##   godot --path . --script res://tools/readme_art.gd -- pictures <folder>     map views and guns, needs a screen
##   godot --headless --path . --script res://tools/readme_art.gd -- plans <folder>     floor heights and item positions
## Add map names after the folder, such as overgrowth, to do only those. "guns" does only the guns.

const Models = preload("res://player/models.gd")
const Pilot = preload("res://player.gd")
const Hud = preload("res://player/hud.gd")
const MAPS := {"the_arena": "res://the_arena.gd", "four_shrines": "res://four_shrines.gd",
	"overgrowth": "res://overgrowth/overgrowth.gd", "slipstream": "res://slipstream.gd", "copperhead": "res://canyon/canyon.gd"}
# Where the camera stands, what it looks at and its field of view. Slipstream already has menu/slipstream.jpg.
# That one is taken from (-68,58,96) toward (-1,-6,6) at 43 degrees.
const VIEWS := {
	"the_arena": [Vector3(-26,66,52),Vector3(0,0,2.5),45.0],
	"four_shrines": [Vector3(-66,64,66),Vector3(0,2,4),45.0],
	"overgrowth": [Vector3(-22,78,80),Vector3(0,0,3),43.0],
	"copperhead": [Vector3(-74,96,74),Vector3(2,0,-3),52.0]}
# Half the size of each plan in metres, and the height each floor is cut at. Everything above a cut is left out.
const PLANS := {
	"the_arena": [Vector2(41.4,31.4),[4.4,9.0]],
	"four_shrines": [Vector2(49.4,49.4),[4.6,11.5]],
	"overgrowth": [Vector2(43.4,38.4),[4.6,11.4,16.5]],
	"slipstream": [Vector2(73,67.5),[4.3,10.4,16.0]],
	"copperhead": [Vector2(125,70),[14.0]]}
## Heights sampled per metre.
const DETAIL := 10
const VOID := -100.0
const SOLID := 100.0

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var args := OS.get_cmdline_user_args()
	var only := args.slice(2)
	if args[0] == "plans":
		for id: String in PLANS:
			if only.is_empty() or id in only: await plan(id,args[1])
	else:
		# Frames are only worth drawing right before a picture is taken.
		RenderingServer.render_loop_enabled = false
		for id: String in VIEWS:
			if only.is_empty() or id in only: await view(id,args[1])
		if only.is_empty() or "guns" in only: await guns(args[1])
		RenderingServer.render_loop_enabled = true
	quit()

func snap(from: Viewport, path: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 6: await process_frame
	from.get_texture().get_image().save_png(path)
	RenderingServer.render_loop_enabled = false

func view(id: String, folder: String) -> void:
	var arena: Node3D = load(MAPS[id]).new()
	root.add_child(arena)
	var camera := Camera3D.new()
	root.add_child(camera)
	var setup: Array = VIEWS[id]
	camera.look_at_from_position(setup[0],setup[1])
	camera.fov = setup[2]
	camera.far = 3000
	camera.make_current()
	# Loose rubble lands after the first physics frame.
	for i in 4: await physics_frame
	if id == "overgrowth": clear_forest(arena,setup[0])
	if id == "the_arena": lift_roofs(arena)
	await snap(root,"%s/%s.png" % [folder,id])
	camera.free()
	arena.free()

## The jungle would hide the ruins from above, so the plants outside the walls on the camera's side are left out.
func clear_forest(arena: Node3D, eye: Vector3) -> void:
	for plants: MultiMeshInstance3D in arena.find_children("*","MultiMeshInstance3D",true,false):
		if plants.material_override not in [load("res://overgrowth/jungle.gd").leaf(),load("res://overgrowth/jungle.gd").bark()]: continue
		for i in plants.multimesh.instance_count:
			var at := plants.multimesh.get_instance_transform(i)
			if at.origin.z > 38 or (at.origin.x*signf(eye.x) > 43 and at.origin.z > -20): plants.multimesh.set_instance_transform(i,Transform3D(Basis.from_scale(Vector3.ONE*.0001),at.origin))

## The Arena's roofs cover the Forge, the stairs and the back of both bases, so its picture is taken without them.
func lift_roofs(arena: Node3D) -> void:
	for boxes: MultiMeshInstance3D in arena.find_children("*","MultiMeshInstance3D",true,false):
		for i in boxes.multimesh.instance_count:
			var at := boxes.multimesh.get_instance_transform(i)
			var size := at.basis.get_scale()
			# Roof slabs, and the beams, lights and edges fixed to them.
			if at.origin.y > 9.0 and at.origin.y < 12.4 and size.y < 1.0 and at.origin.length() > 14 and absf(at.origin.x) < 40 and absf(at.origin.z) < 30:
				boxes.multimesh.set_instance_transform(i,Transform3D(Basis.from_scale(Vector3.ONE*.0001),at.origin))

## Side views of what players carry, on a transparent background.
func guns(folder: String) -> void:
	var stage := SubViewport.new()
	stage.size = Vector2i(960,480)
	stage.own_world_3d = true
	stage.transparent_bg = true
	stage.msaa_3d = Viewport.MSAA_8X
	stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(stage)
	var surroundings := WorldEnvironment.new()
	surroundings.environment = Environment.new()
	surroundings.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	surroundings.environment.ambient_light_color = Color("#c9d4e0")
	surroundings.environment.ambient_light_energy = 1.6
	stage.add_child(surroundings)
	for lamp: Array in [[Vector3(-45,60,0),2.6],[Vector3(-20,130,0),1.4],[Vector3(30,80,0),.8]]:
		var light := DirectionalLight3D.new()
		light.rotation_degrees = lamp[0]
		light.light_energy = lamp[1]
		stage.add_child(light)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	stage.add_child(camera)
	for id: String in Pilot.CAPACITY.keys()+["frag","sticky"]:
		var item := Node3D.new()
		stage.add_child(item)
		if id == "frag": Models.frag(item)
		elif id == "sticky": Models.sticky(item)
		else: item.add_child(Models.gun(id,false))
		# The sword's two blades lie flat, so it is turned to show both.
		if id == "sword": item.rotation.z = PI/2
		var bounds := AABB()
		for part: GeometryInstance3D in item.find_children("*","GeometryInstance3D",true,false):
			var box := part.global_transform*part.get_aabb()
			bounds = box if bounds.size == Vector3.ZERO else bounds.merge(box)
		var middle := bounds.get_center()
		camera.look_at_from_position(middle+Vector3(5,0 if id == "sword" else 1,0),middle)
		camera.size = maxf(bounds.size.y+.05,bounds.size.z*.5)*1.12
		await snap(stage,"%s/gun_%s.png" % [folder,id])
		item.free()
	stage.free()

## Drops a line onto every spot of each floor and writes down the height it lands at, as 32-bit floats in rows from the north.
func plan(id: String, folder: String) -> void:
	var arena: Node3D = load(MAPS[id]).new()
	root.add_child(arena)
	for i in 3: await physics_frame
	var half: Vector2 = PLANS[id][0]
	var cuts: Array = PLANS[id][1]
	var size := Vector2i(half*2*DETAIL)
	var space := arena.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.new()
	query.collision_mask = 1
	query.hit_from_inside = true
	for n in cuts.size():
		var heights := PackedFloat32Array()
		heights.resize(size.x*size.y)
		for row in size.y:
			for column in size.x:
				var at := Vector3((column+.5)/DETAIL-half.x,cuts[n],(row+.5)/DETAIL-half.y)
				query.from = at
				query.to = Vector3(at.x,-3.5,at.z)
				var hit := space.intersect_ray(query)
				var height := VOID
				if not hit.is_empty(): height = SOLID if hit.normal == Vector3.ZERO else float(hit.position.y)
				heights[row*size.x+column] = height
		var file := FileAccess.open("%s/%s_%d.heights" % [folder,id,n],FileAccess.WRITE)
		file.store_buffer(heights.to_byte_array())
	var items := []
	for key: String in arena.pickup_nodes:
		var node: Node3D = arena.pickup_nodes[key]
		items.append({"kind": node.get_meta("weapon"), "at": spot(node.position), "seconds": node.get_meta("respawn",18)})
	var facts := {"width": size.x, "height": size.y, "detail": DETAIL, "cuts": cuts, "items": items,
		"lifts": [], "gates": [], "cannons": [], "flags": [], "skull": null}
	if "lifts" in arena:
		facts.lifts = arena.lifts.map(spot)
		facts.gates = arena.gates.map(spot)
		facts.cannons = arena.cannons.map(func(cannon): return [spot(cannon.at),spot(cannon.to)])
		facts.flags = arena.flag_homes.map(spot)
		facts.skull = spot(arena.skull_home)
	FileAccess.open("%s/%s.json" % [folder,id],FileAccess.WRITE).store_string(JSON.stringify(facts))
	arena.free()

func spot(at: Vector3) -> Array:
	return [snappedf(at.x,.01),snappedf(at.y,.01),snappedf(at.z,.01)]
