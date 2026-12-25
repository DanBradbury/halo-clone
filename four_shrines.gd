extends "res://arena.gd"

const TINTS := [Color("#ff5b2e"),Color("#7fd04a"),Color("#38b4ff"),Color("#ffc244")]
const SHRINES := ["EMBER","ROOT","TIDE","DAWN"]
var spawns: Array[Transform3D] = []
var gates: Array[Vector3] = []
var lifts: Array[Vector3] = []
var turrets: Array[Node3D] = []
var patrol_points: Array[Vector3] = []
var travel_links: Array[Dictionary] = []
var gate_sheet := ShaderMaterial.new()
var gate_sound: AudioStreamWAV
var transit_locks := {}
var rain: CPUParticles3D
var age := 0.0
var nav_map: RID
var old_nav_merge_scale := 1.0
var old_nav_cell := Vector2.ZERO

func _ready() -> void:
	_tune_navigation()
	_build()

## Both temple maps use a finer navigation grid than The Arena.
var nav_cell := .125
func _tune_navigation() -> void:
	nav_map = get_world_3d().navigation_map
	old_nav_merge_scale = NavigationServer3D.map_get_merge_rasterizer_cell_scale(nav_map)
	# Keep close edges of the flag alcoves distinct when stitching the enlarged navigation mesh.
	NavigationServer3D.map_set_merge_rasterizer_cell_scale(nav_map,.1)
	old_nav_cell = Vector2(NavigationServer3D.map_get_cell_size(nav_map),NavigationServer3D.map_get_cell_height(nav_map))
	NavigationServer3D.map_set_cell_size(nav_map,nav_cell)
	NavigationServer3D.map_set_cell_height(nav_map,.125)

func _build() -> void:
	_static_body.name = "TempleStone"
	add_child(_static_body)
	_materials = {
		"stone": Look.surface(Look.STONE, 1, {"alt": Look.STONE_ALT, "wetness": .85, "rough": .74}),
		"basalt": Look.surface(Look.SLATE, 1, {"alt": Look.SLATE_ALT, "moss_amount": .35, "wetness": .5, "rough": .62}),
		"bronze": Look.surface(Look.BRONZE, 2, {"metal": .85, "rough": .42, "moss_amount": .18, "bevel": .015, "carve": .7}),
		"gold": Look.surface(Look.BRASS, 2, {"metal": .95, "rough": .30, "moss_amount": .05, "bevel": .012, "carve": .6}),
		"moss": Look.surface(Look.MOSS, 0, {"moss": Color("#4a6a2c"), "moss_amount": .9, "bevel": .03}),
		"gate": Look.glow(Look.ENERGY, 3.0),
	}
	for i in 4:
		_materials[SHRINES[i]] = Look.glow(TINTS[i], .75)
		# Painted stone in the shrine colour for large heraldic surfaces: colour without glare.
		_materials[SHRINES[i]+"_paint"] = Look.surface(TINTS[i].darkened(.35).lerp(Look.SLATE,.2),4,{"moss_amount": .15,"stains": .6,"bevel": .02,"rough": .6})
	var water := ShaderMaterial.new()
	water.shader = preload("res://shrines/water.gdshader")
	water.set_shader_parameter("detail_normal",Look.DETAIL_NORMAL)
	_materials["water"] = water
	for key: String in _materials:
		_batches[key] = []
		_batches[key+"_detail"] = []
	gate_sheet.shader = preload("res://shrines/gate.gdshader")
	_sky()
	_box(Vector3(0,-.5,0),Vector3(60,1,60),"stone",true)
	_cylinder(Vector3(0,2.8,0),8,.4,"stone",true)
	_cylinder(Vector3(0,2.68,0),8.014,.075,"bronze",false)
	_cylinder(Vector3(0,1.30,0),1.5,2.60,"basalt",true)
	_cylinder(Vector3(0,7.64,0),1.50,4.72,"stone",true)
	for side in [-1,1]:
		_box(Vector3(side*1.12,4.14,0),Vector3(.74,2.28,1.94),"basalt",true)
	for y in [5.33,7.9,9.65]:
		_cylinder(Vector3(0,y,0),1.58,.14,"bronze",false)
	_cylinder(Vector3(0,9.99,0),1.21,.15,"gate",false)
	# A faceted sunstone suspended in a broken copper orrery crowns the spire.
	var core := MeshInstance3D.new()
	var crystal := SphereMesh.new()
	crystal.radius = .49
	crystal.height = 1.7
	crystal.radial_segments = 6
	crystal.rings = 1
	core.mesh = crystal
	core.material_override = _materials["gate"]
	core.position.y = 10.85
	add_child(core)
	for i in 2:
		var ring := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = .86 + i*.19
		torus.outer_radius = .96 + i*.19
		torus.rings = 36
		torus.ring_segments = 6
		ring.mesh = torus
		ring.material_override = _solid_material("gold" if i == 0 else "bronze")
		ring.position.y = 10.84
		ring.rotation = Vector3(.68, i*PI*.5, .65)
		add_child(ring)
	for q in 4:
		_quadrant(q)
		_install_items(q)
	_item("camo",0,Vector3(0,3.78,0),120)
	_flush_geometry()
	_debris(Rect2(-30,-30,60,60),340,["stone","basalt","stone"])
	_finish_atmosphere()
	gate_sound = _chime()

func turn(p: Vector3, q: int) -> Vector3:
	return p.rotated(Vector3.UP,q*PI/2)

func block(q: int,p: Vector3,size: Vector3,surface: String,solid := true,yaw := 0.0) -> void:
	_box(turn(p,q),size,surface,solid,Vector3(0,q*PI/2+yaw,0))

var _unboxed := {}

## Batched boxes get the face-aware surface shader; free-standing meshes need the unboxed variant.
func _solid_material(surface: String) -> Material:
	var mat: Material = _materials[surface]
	if mat is ShaderMaterial and mat.shader == Look.SURFACE:
		if not _unboxed.has(surface):
			_unboxed[surface] = Look.unboxed(mat)
		return _unboxed[surface]
	return mat

## Round forms become chamfered prisms; flat sides sit on the original radius so footing is unchanged.
func _cylinder(pos: Vector3, radius: float, h: float, surface: String, solid: bool) -> void:
	var sides := 12 if radius >= 4.0 else 8
	var inst := MeshInstance3D.new()
	inst.mesh = Look.prism_mesh(radius,h,sides,.08 if radius >= 1.0 else .02)
	inst.material_override = _solid_material(surface)
	inst.position = pos
	add_child(inst)
	if solid:
		var col := CollisionShape3D.new()
		col.shape = Look.prism_shape(radius,h,sides)
		col.position = pos
		_static_body.add_child(col)

func _ramp(q: int, foot: Vector3, lip: Vector3, width: float) -> void:
	var rise := turn(lip-foot,q)
	var side := rise.cross(Vector3.UP).normalized()
	var along := rise.normalized()
	var basis_ramp := Basis(side,side.cross(along),-along)
	var mid := turn((lip+foot)*.5,q)-basis_ramp.y*.10
	_box(mid,Vector3(width,.2,rise.length()),"stone",true,basis_ramp.get_euler())
	for s in [-1,1]:
		_box(mid+side*s*(width*.5-.10)+basis_ramp.y*.107,Vector3(.12,.012,rise.length()),"bronze",false,basis_ramp.get_euler())

func _quadrant(q: int) -> void:
	var ink: String = SHRINES[q]
	for n in 12:
		var angle := (n+.5)*PI/24
		var radial := Vector3(cos(angle),0,-sin(angle))
		block(q,radial*7.74+Vector3.UP*3.011,Vector3(.09,.016,1.01),"bronze",false,angle)
		if n%3 == 0:
			block(q,radial*7.45+Vector3.UP*3.011,Vector3(.36,.018,.058),"gold",false,angle)
	for n in 3:
		var radial := Vector3(1,0,0).rotated(Vector3.UP,n*PI/6)
		block(q,radial*1.49+Vector3.UP*7.55,Vector3(.12,3.94,.16),"bronze",false,n*PI/6)
		block(q,radial*1.51+Vector3.UP*8.78,Vector3(.13,.75,.10),"gold",false,n*PI/6)
	block(q,Vector3(1.14,10.06,0),Vector3(.42,.82,.55),"basalt",false)
	block(q,Vector3(1.14,10.46,0),Vector3(.41,.06,.54),"gold",false)
	var boundary := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(.75,68,60.8)
	boundary.shape = shape
	boundary.position = turn(Vector3(30.42,46,0),q)
	boundary.rotation.y = q*PI/2
	_static_body.add_child(boundary)
	block(q,Vector3(30.4,6,0),Vector3(.8,12,60.8),"stone")
	# The roof's open central eye admits light. Four fractured galleries share a profile.
	block(q,Vector3(28,11.84,0),Vector3(4,.38,60),"basalt")
	for z in [-26,-18,-10,-2,6,14,22,28]:
		block(q,Vector3(25.8,12.15,z),Vector3(5.1,.63,6.8),"stone")
		block(q,Vector3(23.2,11.96,z),Vector3(.20,.41,6.83),"bronze",false)
	for z in [-26,-19,-12,-5,2,9,16,23,29]:
		block(q,Vector3(29.75,6,z),Vector3(.52,12,.78),"basalt")
		block(q,Vector3(27.40,11.4,z),Vector3(4.8,.86,.76),"stone")
		block(q,Vector3(24.50,11.77,z),Vector3(2.05,.50,.56),"stone",true,.09)
	block(q,Vector3(29.84,1.02,0),Vector3(.24,.19,59.8),"bronze",false)
	block(q,Vector3(29.50,5.45,-29.5),Vector3(3.6,10.8,.35),"basalt",false,PI/4)
	block(q,Vector3(4.25,1.30,-4.25),Vector3(1.2,2.6,1.2),"stone",true,PI/4)
	# Rings and four shallow channels are flush with the walkable floor.
	block(q,Vector3(10.0,.008,0),Vector3(.86,.014,20),"water",false)
	for x in [9.54,10.46]:
		block(q,Vector3(x,.012,0),Vector3(.065,.022,20),"bronze",false)
	block(q,Vector3(16.5,1.80,0),Vector3(11,.40,7),"stone")
	block(q,Vector3(16.5,1.61,0),Vector3(11.04,.11,7.02),"bronze",false)
	_ramp(q,Vector3(17,0,-9.5),Vector3(17,2,-3.48),4.8)
	block(q,Vector3(20,1.0,9.75),Vector3(3.2,2,7.5),"basalt")
	block(q,Vector3(20,1.93,9.75),Vector3(3.24,.15,7.54),"stone",false)
	block(q,Vector3(20,1,-20),Vector3(7,2,7),"stone")
	block(q,Vector3(17.28,4.22,-20.06),Vector3(.43,4.44,1.82),"stone")
	block(q,Vector3(17.28,6.36,-20.06),Vector3(.51,.16,1.93),"bronze",false)
	var inward := Vector3(-1,0,1).normalized()
	var lip := Vector3(16.51,2,-16.51)
	_ramp(q,lip+inward*4-Vector3.UP*2,lip,3)
	block(q,Vector3(18.63,2.76,-18.63),Vector3(2.50,1.52,.55),"stone",true,-PI/4)
	block(q,Vector3(18.63,3.49,-18.63),Vector3(2.53,.11,.58),"bronze",false,-PI/4)
	# The bronze-backed standard screens distant elevated perches.
	block(q,Vector3(18.63,4.55,-18.63),Vector3(1.70,1.94,.19),"basalt",true,-PI/4)
	block(q,Vector3(18.54,4.56,-18.54),Vector3(1.25,1.56,.06),ink+"_paint",false,-PI/4)
	block(q,Vector3(18.63,5.53,-18.63),Vector3(1.82,.10,.28),"bronze",false,-PI/4)
	_cylinder(turn(Vector3(20,2.04,-20),q),.79,.08,"bronze",false)
	block(q,Vector3(24.8,4.31,-21.8),Vector3(2.40,.38,8.4),"stone")
	block(q,Vector3(20.65,4.31,-24.8),Vector3(5.9,.38,2.40),"stone")
	block(q,Vector3(23.46,4.31,-18.56),Vector3(.85,.38,2.04),"stone")
	var pad := turn(Vector3(22.5,2,-22.5),q)
	lifts.append(pad)
	_cylinder(pad+Vector3.UP*.035,.72,.07,"bronze",false)
	_cylinder(pad+Vector3.UP*.075,.56,.025,ink,false)
	# Shrines have a recessed illuminated relief, visible above the parapet.
	block(q,Vector3(29.46,6.9,-22.0),Vector3(.33,4.6,3.9),"basalt",false)
	for z in [-24.02,-19.98]:
		block(q,Vector3(29.22,6.9,z),Vector3(.16,4.85,.12),"bronze",false)
	_glyph(q, Vector3(29.20,7.15,-22),ink)
	_label(ink,turn(Vector3(29.11,5.36,-22),q),-PI/2+q*PI/2,.008,TINTS[q])
	_light(turn(Vector3(27.6,6.6,-22),q),TINTS[q],9.0,4.2)
	_turret(q)
	var gate := turn(Vector3(29,0,0),q)
	gates.append(gate)
	for z in [-1.07,1.07]:
		block(q,Vector3(29.16,1.5,z),Vector3(.61,3.0,.42),"basalt")
		block(q,Vector3(28.84,1.44,z),Vector3(.06,2.4,.115),"gate",false)
	block(q,Vector3(29.16,2.91,0),Vector3(.70,.35,2.56),"bronze")
	block(q,Vector3(29,.025,0),Vector3(1.45,.05,1.8),"gate",false)
	var threshold := MeshInstance3D.new()
	var surface := QuadMesh.new()
	surface.size = Vector2(1.78,2.78)
	threshold.mesh = surface
	threshold.material_override = gate_sheet
	threshold.transform = Transform3D(Basis(Vector3.UP,q*PI/2-PI/2),turn(Vector3(29.37,1.39,0),q))
	threshold.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(threshold)
	_light(gate-gate.normalized()*1.1+Vector3.UP*1.6,Color("#7ff0ff"),5.5,2.6)
	# Offset buttresses screen the flags and split the circular ground lane.
	block(q,Vector3(8.5,3.65,-12.6),Vector3(1.0,7.3,3.5),"stone")
	block(q,Vector3(22.2,3.12,-15.80),Vector3(2.1,6.24,.64),"basalt")
	block(q,Vector3(5.8,4.9,-18.5),Vector3(.84,9.8,1.72),"stone")
	block(q,Vector3(11.5,4.35,-21.6),Vector3(1.05,8.7,2.1),"stone")
	# Low fallen lintels offer cover on the outer ambulatory, with space on both sides.
	block(q,Vector3(26.55,.76,-16.1),Vector3(1.12,1.52,3.65),"stone")
	block(q,Vector3(26.55,1.52,-16.1),Vector3(1.15,.09,3.69),"bronze",false)
	block(q,Vector3(24.0,1.15,5.7),Vector3(1.4,2.3,2.3),"basalt")
	# Small cantilevered spawn shelters open onto the perimeter route.
	_spawn_shelter(q,Vector3(26,0,-10.5),0)
	_spawn_shelter(q,Vector3(12.9,0,-18.1),PI/2)
	_spawn_shelter(q,Vector3(21.90,2,-20.3),0)
	_spawn_shelter(q,Vector3(27.40,0,2.75),0)
	for local in [Vector3(10.2,.1,4.7),Vector3(27.5,.1,0),Vector3(20,2.1,-20),Vector3(14,2.1,0),Vector3(6.65,3.1,0),Vector3(24.3,4.6,-22.7),Vector3(27,.1,-23),Vector3(12,.1,-11),Vector3(4,.1,-15)]:
		patrol_points.append(turn(local,q))
	_link(q,"jump",Vector3(11.5,2,0),Vector3(7.2,3,0),true)
	_link(q,"walk",Vector3(16.06,1.72,-16.06),Vector3(17.18,2,-17.18),true)
	_link(q,"walk",Vector3(20.22,2,-17.25),Vector3(20,2,-19.85),true)
	_link(q,"jump",Vector3(20,2,3.1),Vector3(20,2,6.6),true)
	_link(q,"jump",Vector3(20,2,13.05),Vector3(20,2,17.22),true)
	_link(q,"lift",Vector3(22.35,2,-22.35),Vector3(24.55,4.5,-24.55),false)
	_link(q,"gate",Vector3(28.6,0,0),Vector3(-27.5,0,0),false)
	_vines(q)
	# Cut-stone cornices outline the freestanding temple piers.
	for design in [Vector4(8.5,-12.6,7.3,3.5),Vector4(5.8,-18.5,9.8,1.72),Vector4(11.5,-21.6,8.7,2.1)]:
		for h in [.20,design.z-.22]:
			block(q,Vector3(design.x,h,design.y),Vector3(1.20,.36,design.w+.16),"basalt",false)
		block(q,Vector3(design.x,design.z-.48,design.y),Vector3(1.09,.11,design.w+.09),"bronze",false)
	block(q,Vector3(16.5,1.90,-.03),Vector3(11.02,.085,7.08),ink,false)
	block(q,Vector3(20,1.78,-20),Vector3(7.035,.15,7.035),ink,false)
	block(q,Vector3(20,2.015,-17.18),Vector3(5.50,.022,.13),ink,false)
	# Each inner pier carries the same heraldry as its sanctuary wall.
	var standard := MeshInstance3D.new()
	var cloth := QuadMesh.new()
	cloth.size = Vector2(1.47,3.1)
	cloth.subdivide_width = 10
	cloth.subdivide_depth = 10
	standard.mesh = cloth
	var weave := ShaderMaterial.new()
	weave.shader = preload("res://shrines/standard.gdshader")
	weave.set_shader_parameter("dye",TINTS[q].darkened(.25).lerp(Color("#3a3d33"),.15))
	weave.set_shader_parameter("element",q)
	standard.material_override = weave
	standard.transform = Transform3D(Basis(Vector3.UP,q*PI/2-PI/2),turn(Vector3(7.88,5.19,-12.6),q))
	add_child(standard)
	block(q,Vector3(7.89,6.78,-12.6),Vector3(.17,.14,1.74),"bronze",false)
	# Slender temple pennants read across the room above the roofline of cover.
	block(q,Vector3(28.68,8.3,-19.18),Vector3(.08,3.1,.95),ink+"_paint",false)
	block(q,Vector3(28.69,9.89,-19.18),Vector3(.15,.13,1.22),"bronze",false)
	block(q,Vector3(28.61,7.36,-19.18),Vector3(.024,.13,.91),"gold",false)

func _spawn_shelter(q: int,p: Vector3,angle: float) -> void:
	# A hood and a screen prevent high-angle shots into the spawn pocket.
	var inward := Vector3.LEFT.rotated(Vector3.UP,angle)
	var side := Vector3.BACK.rotated(Vector3.UP,angle)
	block(q,p+inward*.85+Vector3.UP*1.25,Vector3(.28,2.5,1.90),"stone",true,angle)
	block(q,p+Vector3.UP*2.50,Vector3(2.05,.23,2.1),"basalt",true,angle)
	block(q,p-inward*.94+Vector3.UP*1.25,Vector3(.28,2.5,1.90),"stone",true,angle)
	block(q,p-side*.95+Vector3.UP*1.25,Vector3(1.80,2.5,.28),"basalt",true,angle)
	block(q,p+side*2.64+Vector3.UP*1.30,Vector3(2.50,2.60,.24),"stone",true,angle)
	var pos := turn(p+Vector3.UP*.055,q)
	spawns.append(Transform3D(Basis.looking_at(turn(side,q),Vector3.UP),pos))

func spawn_transform(team: int, slot: int) -> Transform3D:
	var best := -INF
	var chosen := spawns[posmod(slot,16)]
	for n in 16:
		var index := posmod(n+slot,16)
		if team >= 0 and floori(index/4.0) != team*2:
			continue
		var candidate := spawns[index]
		var enemy_distance := 10000.0
		var clear := true
		for actor in get_tree().get_nodes_in_group("arena_players"):
			if not actor.alive:
				continue
			var d := candidate.origin.distance_squared_to(actor.global_position)
			if d < 1.0:
				clear = false
			if team < 0 or team != actor.team:
				enemy_distance = minf(enemy_distance,d)
		var score := enemy_distance if clear else -10000.0 + enemy_distance*.001
		if score > best:
			best = score
			chosen = candidate
	return chosen

func _link(q: int, kind: String, a: Vector3, b: Vector3, both: bool) -> void:
	var link := NavigationLink3D.new()
	link.start_position = turn(a,q)
	link.end_position = turn(b,q)
	link.bidirectional = both
	link.navigation_layers = 2 if kind == "gate" else 1
	link.travel_cost = .08 if kind == "gate" else 1
	add_child(link)
	travel_links.append({"from":link.start_position,"to":link.end_position,"kind":kind})
	if both:
		travel_links.append({"from":link.end_position,"to":link.start_position,"kind":kind})

func _install_items(q: int) -> void:
	_item("br",q,Vector3(18.5,2.64,-20.5),20)
	_item("smg",q,Vector3(15.35,.64,-13.7),20)
	_item("repeater",q,Vector3(13.0,2.68,-1.25),20)
	_item("crystal",q,Vector3(19.05,2.68,1.25),30)
	_item("pistol",q,Vector3(23.22,2.65,-18.48),20)
	_item("shotgun",q,Vector3(28.55,.68,-2),60)
	_item("frags",q,Vector3(16.4,.62,6.65),30)

func _item(kind: String, q: int, pos: Vector3, seconds: int) -> void:
	_stock("%s_%d" % [kind,q],kind,turn(pos,q),floorf(pos.y),seconds)

func _stock(key: String, kind: String, at: Vector3, floor_y: float, seconds: int) -> void:
	var anchor := Node3D.new()
	anchor.name = key
	anchor.position = at
	anchor.set_meta("weapon",kind)
	anchor.set_meta("respawn",seconds)
	add_child(anchor)
	pickup_nodes[key] = anchor
	var display := Node3D.new()
	display.name = "Display"
	anchor.add_child(display)
	if kind == "camo":
		for axis in [0,1]:
			var ring := TorusMesh.new()
			ring.inner_radius = .24
			ring.outer_radius = .29
			Models.part(display,ring,Vector3.ZERO,Look.ENERGY,true).rotation.x = axis*PI/2
	elif kind == "frags":
		for s in [-1,1]:
			var orb := SphereMesh.new()
			orb.radius = .115
			orb.height = .23
			Models.part(display,orb,Vector3(.16*s,0,0),Color("#3c4636"))
			Models.box(display,Vector3(.16*s,.116,0),Vector3(.12,.048,.06),Color("#5d5b4e"))
	else:
		var gun := Models.gun(kind,false)
		gun.rotation.z = -.14
		gun.scale *= 1.45
		display.add_child(gun)
	_cylinder(Vector3(at.x,floor_y+.025,at.z),.42,.045,"bronze",false)

func _glyph(q: int, origin: Vector3, ink: String) -> void:
	var paths := [
		[Vector2(-.89,-.72),Vector2(-.98,-.1),Vector2(-.35,.66),Vector2(-.28,.15),Vector2(.23,.92),Vector2(.89,-.16),Vector2(.62,-.72),Vector2(-.89,-.72)],
		[Vector2(-1,-.58),Vector2(0,.9),Vector2(.97,-.58),Vector2(-1,-.58),Vector2(-.42,-.58),Vector2(0,.08),Vector2(.42,-.58)],
		[Vector2(-1,.03),Vector2(-.55,.36),Vector2(.06,.04),Vector2(.61,.37),Vector2(.99,.10)],
		[Vector2(0,-.85),Vector2(.85,0),Vector2(0,.85),Vector2(-.85,0),Vector2(0,-.85)]]
	var line: Array = paths[q]
	for i in range(1,line.size()):
		var a: Vector2 = line[i-1]
		var b: Vector2 = line[i]
		var delta := b-a
		var repeats := 2 if q == 2 else 1
		for j in repeats:
			var center := origin+Vector3(0,(a.y+b.y)*.5-j*.53,(a.x+b.x)*.5)
			var basis_glyph := Basis(Vector3.UP,q*PI/2)*Basis(Vector3.RIGHT,-atan2(delta.y,delta.x))
			_box(turn(center,q),Vector3(.09,.11,delta.length()+.05),ink,false,basis_glyph.get_euler())

func _vines(q: int) -> void:
	for i in 23:
		var z := -29.0+i*2.51
		var y := 11.63
		for j in 2 + i%5:
			block(q,Vector3(29.58-.06*sin(i+j),y,z),Vector3(.09,.52,.13),"moss",false)
			block(q,Vector3(29.55,y-.14,z+.12*cos(i+j)),Vector3(.13,.19,.27),"moss",false,.28)
			y -= .42
			z += .16*sin(i*.9+j)

func _light(at: Vector3, tint: Color, reach: float, energy: float) -> void:
	var lamp := OmniLight3D.new()
	lamp.position = at
	lamp.light_color = tint
	lamp.light_energy = energy
	lamp.omni_attenuation = 1.3
	lamp.omni_range = reach
	add_child(lamp)

func _sky() -> void:
	# A storm is breaking: cold light falls through the central eye while each shrine burns in its own colour.
	Look.world(self,Vector3(-58,-28,0),{"key": Color("#dbe8ff"),"key_energy": 1.7,"shafts": 1.8,
		"ambient": Color("#8d9ca4"),"ambient_energy": 1.23,"fog": Color("#6f8490"),"fog_density": .0045,"air": .010,
		"sky": {"cover": .92,"ring": .35,"ring_yaw": 2.4,"brightness": .62,
			"zenith": Color("#25364a"),"horizon": Color("#8fa0a6"),"cloud_dark": Color("#3c4854"),"cloud_light": Color("#aebcc4"),"sun_tint": Color("#e8efff")}})

func _finish_atmosphere() -> void:
	if DisplayServer.get_name() == "headless":
		return
	Look.motes(self,Vector3(0,5,0),Vector3(27,5,27),200)
	_light(Vector3(0,9.6,0),Look.ENERGY,14.0,2.4)
	_probe(Vector3(0,6,0),Vector3(61,15,61))
	# A few cyan sparks drift up from each gate.
	for gate in gates:
		Look.motes(self,gate+Vector3.UP*1.4-gate.normalized()*.4,Vector3(.5,1.2,.5),14,Color(.7,1,1,.9),.03,.35)
		Look.glow_pool(self,gate-gate.normalized()*.9+Vector3.UP*.03,1.9,Look.ENERGY,.3,1.0)
	for q in 4:
		Look.glow_pool(self,lifts[q]+Vector3.UP*.1,1.3,TINTS[q],.28,1.0)
		Look.glow_pool(self,turn(Vector3(28.6,.03,-22),q),2.6,TINTS[q],.16)
	for key: String in pickup_nodes:
		var anchor: Node3D = pickup_nodes[key]
		var floor_y := anchor.position.y-(anchor.position.y-floorf(anchor.position.y))+.055
		Look.glow_pool(self,Vector3(anchor.position.x,floor_y,anchor.position.z),.95,Look.ENERGY,.22,1.0)
	Look.glow_pool(self,Vector3(0,3.03,0),2.4,Look.ENERGY,.18,1.0)
	rain = CPUParticles3D.new()
	rain.amount = 180
	rain.lifetime = .95
	rain.local_coords = false
	rain.position = Vector3(0,11.5,0)
	rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	rain.emission_box_extents = Vector3(21,.1,21)
	rain.direction = Vector3(.1,-1,.05)
	rain.spread = 3
	rain.initial_velocity_min = 9
	rain.initial_velocity_max = 12
	var drop := BoxMesh.new()
	drop.size = Vector3(.012,.17,.012)
	var wet := StandardMaterial3D.new()
	wet.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wet.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	wet.albedo_color = Color(.55,.66,.62,.28)
	drop.material = wet
	rain.mesh = drop
	add_child(rain)
	rain.emitting = true

func _process(delta: float) -> void:
	super(delta)
	age += delta
	if rain and age >= 30.0 and rain.emitting:
		rain.emitting = false
	for p in get_tree().get_nodes_in_group("arena_players"):
		if p.alive and p.station >= 0:
			turrets[p.station].rotation = Vector3(p.pitch,p.rotation.y,0)
	for cradle in turrets:
		# The barrels slam back on each shot and ride forward again.
		var kick := move_toward(float(cradle.get_meta("kick",0.0)),0.0,delta*7.0)
		cradle.set_meta("kick",kick)
		cradle.get_node("Barrels").position.z = kick*kick*.17

func _chime() -> AudioStreamWAV:
	var sound := AudioStreamWAV.new()
	sound.mix_rate = 22050
	sound.format = AudioStreamWAV.FORMAT_16_BITS
	var samples := PackedByteArray()
	var count := int(sound.mix_rate*.46)
	samples.resize(count*2)
	for i in count:
		var t := float(i)/sound.mix_rate
		var envelope := sin(PI*i/count)*exp(-3*t)
		var wave := sin(TAU*(270*t+520*t*t))+.35*sin(TAU*640*t)
		samples.encode_s16(2*i,int(10500*wave*envelope))
	sound.data = samples
	return sound

@rpc("authority","call_local","reliable")
func gate_cue(a: Vector3,b: Vector3) -> void:
	if DisplayServer.get_name() == "headless":
		return
	for pos: Vector3 in [a,b]:
		var player := AudioStreamPlayer3D.new()
		player.stream = gate_sound
		player.unit_size = 5
		add_child(player)
		player.position = pos+Vector3.UP
		player.finished.connect(player.queue_free)
		player.play()

func _turret(q: int) -> void:
	var pos := turn(Vector3(24.80,4.5,-20),q)
	_cylinder(pos+Vector3.UP*.37,.31,.74,"basalt",false)
	_cylinder(pos+Vector3.UP*.80,.20,.21,"bronze",false)
	var cradle := Node3D.new()
	cradle.position = pos+Vector3.UP*1.15
	cradle.rotation.y = atan2(pos.x,pos.z)
	add_child(cradle)
	turrets.append(cradle)
	cradle.add_to_group("shrine_turrets")
	var barrels := Node3D.new()
	barrels.name = "Barrels"
	cradle.add_child(barrels)
	Models.shell(cradle,Vector3.ZERO,Vector3(.52,.42,.77),Color("#3f3d33"))
	for s in [-1,1]:
		Models.tube(barrels,Vector3(.18*s,.02,-.49),.089,.80,Color("#232827"))
		Models.tube(barrels,Vector3(.18*s,.02,-.90),.075,.034,TINTS[q],true)
		Models.marker(barrels,"Muzzle%d" % ((s+1)/2),Vector3(.18*s,.02,-.95))

func interact_station(p) -> bool:
	if p.station >= 0:
		p.set_station.rpc(-1,p.global_position,p.rotation.y,p.travel_revision+1)
		return true
	for index in turrets.size():
		var pivot := turrets[index]
		var base := pivot.position-Vector3.UP*1.15
		if p.global_position.distance_to(base) > 1.45:
			continue
		for other in get_tree().get_nodes_in_group("arena_players"):
			if other.alive and other.station == index:
				return false
		var inward := Vector3(-base.x,0,-base.z).normalized()
		p.set_station.rpc(index,base-inward*.55+Vector3.UP*.04,atan2(-inward.x,-inward.z),p.travel_revision+1,pivot.global_position)
		return true
	return false

func transit_tick(players: Array, now: int) -> void:
	for p in players:
		if not p.alive or p.station >= 0 or now < transit_locks.get(p.peer_id,0):
			continue
		for q in 4:
			var pad := lifts[q]
			var flat := Vector2(p.position.x-pad.x,p.position.z-pad.z)
			if flat.length() < .68 and absf(p.position.y-pad.y) < .26 and p.velocity.y <= .1:
				transit_locks[p.peer_id] = now+1300
				p.launch_jet.rpc(pad+Vector3.UP*.04,Vector3(pad.x,0,pad.z).normalized(),p.travel_revision+1)
				break
			var gate := gates[q]
			if absf(p.position.y) > .58 or Vector2(p.position.x-gate.x,p.position.z-gate.z).length() > .90:
				continue
			var dest := gates[(q+2)%4]
			var facing := -dest.normalized()
			var exit_pos := dest+facing*1.5+Vector3.UP*.05
			for other in players:
				if other == p or not other.alive: continue
				var offset: Vector3 = other.position-exit_pos
				if Vector2(offset.x,offset.z).length() < .75 and offset.y < p.capsule.height and offset.y > -other.capsule.height:
					other.hurt(1000,p.peer_id,"gate",gate)
			p.gate_warp.rpc(exit_pos,atan2(-facing.x,-facing.z),p.travel_revision+1)
			gate_cue.rpc(gate,dest)
			transit_locks[p.peer_id] = now+1000
			break

func _exit_tree() -> void:
	if nav_map.is_valid():
		NavigationServer3D.map_set_merge_rasterizer_cell_scale(nav_map,old_nav_merge_scale)
		NavigationServer3D.map_set_cell_size(nav_map,old_nav_cell.x)
		NavigationServer3D.map_set_cell_height(nav_map,old_nav_cell.y)

func station_prompt(p) -> String:
	if p.station >= 0: return "LEAVE SHRINE TURRET"
	for pivot in turrets:
		if p.position.distance_to(pivot.position-Vector3.UP*1.15)<1.45:
			return "USE SHRINE TURRET"
	return ""
