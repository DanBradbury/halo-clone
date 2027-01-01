extends "res://temple_kit.gd"
## Copperhead: a box canyon 240 metres long for eight to sixteen players, with room to drive.
##
##   West and east   a blockhouse each: flag below, roof deck above, open yard in front
##   Middle          a low hill under a great stone arch, with the rockets
##   Ledge           a broad shelf up the wall, on the left as you leave your base, with a sniper rifle
##   Slot            a narrow way behind a ridge of rock, on the right as you leave, partly roofed
##
## The ground comes from canyon/terrain.gd. Everything on it is placed for the west and repeated after half a turn.
## +X is east and +Z is south.

const Ground = preload("res://canyon/terrain.gd")
const Jungle = preload("res://overgrowth/jungle.gd")
const BASE := Ground.BASE
## What is parked in front of a base: the kind, and where as [east, south].
const PADS := [["mastiff",[-76.5,3.5]],["wisp",[-76.5,-12.5]],["wisp",[-76.5,-16.5]]]
## The roof deck of a base.
const DECK := 5.0
const RED := Color("#ff6a45")
const BLUE := Color("#4fa4ff")

# Where pilots appear in the west and what they face, as [east, south, height or the ground if missing].
const STARTS := [
	[[-100.5,-1.0,0],[-95,-1.5]], [[-100.5,-11.0,0],[-95,-10.5]], [[-110,-16],[-100,-22]], [[-112,-4],[-112,8]],
	[[-108,8],[-98,14]], [[-96,20],[-84,18]], [[-100,-30],[-88,-27]], [[-84,-34],[-70,-30]], [[-78,-22],[-66,-14]],
	[[-82,31],[-70,26]], [[-91,-6,DECK],[-80,-6]], [[-69.5,31],[-58,31]], [[-64,-36],[-54,-30]], [[-72,8],[-60,4]]]
## Loose boulders: east, south, size. They break up long views, and each has a twin in the other half.
const BOULDERS := [[-71,-4,2.6],[-69,-7.4,1.7],[-62,8,2.2],[-52,-7,3.1],[-49.4,-3.6,1.9],[-44,12.5,2.8],[-40,-16,2.0],[-36,-1,2.9],
	[-33.4,2.6,1.8],[-27,-12,2.5],[-27,11.5,2.6],[-23.6,13.4,1.6],[-17,5,2.2],[-12,-26,3.0],[-9,-29.4,2.0],[-58,-27,2.3],[-84,-24,2.4],
	[-86,19,2.5],[-106,14,2.9],[-109,-22,3.2],[-5,20,2.3],[-73,24,2.1],[-29,-28,2.0],[-7,37,2.6],[-77,28,2.2]]
## Slabs fallen across the Slot, as how far along it they lie, and how wide and long they are.
const ROOFS := [[-29.0,6.0,13.0],[-41.0,7.5,13.5],[-54.0,5.0,13.0]]

func _init() -> void:
	nav_cell = .375

func _build() -> void:
	_static_body.name = "Canyon"
	add_child(_static_body)
	_materials = {
		"wall": Look.surface(Color("#8d8577"),4,{"alt": Color("#6f6a61"),"moss_amount": 0.0,"rough": .74,"metal": .1,"bevel": .07,"stains": 1.4}),
		"deck": Look.surface(Color("#6d6a63"),5,{"alt": Color("#55534e"),"moss_amount": 0.0,"rough": .78,"scale": .8}),
		"monolith": Look.surface(Color("#3c3b39"),1,{"alt": Color("#2f3031"),"moss_amount": 0.0,"rough": .62,"bevel": .12,"scale": 2.0}),
		"bronze": Look.surface(Look.BRONZE,2,{"metal": .85,"rough": .42,"moss_amount": 0.0,"bevel": .015,"carve": .7}),
		"stone": Look.surface(Color("#8d8577"),4,{"alt": Color("#6f6a61"),"moss_amount": 0.0,"rough": .74,"bevel": .05}),
		"rubble": Look.surface(Color("#9a5f3f"),0,{"alt": Color("#6d3f2b"),"moss_amount": 0.0,"rough": .9}),
		"gate": Look.glow(Look.ENERGY,2.4), "lamp": Look.glow(Color("#ffe3b8"),2.2), "red": Look.glow(RED,1.9), "blue": Look.glow(BLUE,1.9),
	}
	for key: String in _materials:
		_batches[key] = []
		_batches[key+"_detail"] = []
	_sky()
	_ground()
	for half in 2:
		_quarter = half*2
		_blockhouse("red" if half == 0 else "blue")
		for start: Array in STARTS: _start(_spot(start[0]),_spot(start[1]))
		for pad: Array in PADS: vehicle_spots.append([pad[0],turn(_spot(pad[1]),half*2),-PI*.5+half*PI])
	_quarter = 0
	_arch()
	_rocks()
	_arms(armory())
	flag_homes = [BASE+Vector3(-3.5,0,0),turn(BASE+Vector3(-3.5,0,0),2)]
	skull_home = Ground.on(0,0)
	skull_place = "Back under the arch"
	var ledge := Ground.on(-30,Ground.bend(-30)-45)
	var slot := Ground.on(-46,Ground.bend(-46)+41.5)
	hills = [[Ground.on(0,0),6.5,"The Arch"],[ledge,4.2,"North ledge"],[turn(ledge,2),4.2,"South ledge"],[slot,3.6,"South slot"],[turn(slot,2),3.6,"North slot"]]
	_wire_bots()
	_flush_geometry()
	_finish_atmosphere()

## [east, south] on the ground, or with a height of its own.
static func _spot(at: Array) -> Vector3:
	return Vector3(at[0],at[2],at[1]) if at.size() > 2 else Ground.on(at[0],at[1])

# ---- The land ----------------------------------------------------------------

func _ground() -> void:
	var floor_shape := CollisionShape3D.new()
	floor_shape.shape = Ground.shape()
	_static_body.add_child(floor_shape)
	# The rim cannot be climbed. These stop anything that flies.
	for s: int in [-1,1]:
		_fence(Vector3(s*(Ground.LENGTH+9.0),60,0),Vector3(1,160,190))
		_fence(Vector3(0,60,s*79.0),Vector3(270,160,1))
	_fence(Vector3(0,75,0),Vector3(270,1,190))
	# And this one, all the way around just inside the rock, keeps grenade jumpers off the rim.
	var line := []
	for i in 97:
		var out := Vector3(sin(TAU*i/96),0,cos(TAU*i/96))
		var reach := 30.0
		while Ground.depth(out.x*reach,out.z*reach) > -4.0: reach += .5
		line.append(out*reach)
	for i in 96:
		var a: Vector3 = line[i]
		var b: Vector3 = line[i+1]
		_fence((a+b)*.5+Vector3.UP*46,Vector3(a.distance_to(b)+.6,64,1),Vector3(0,atan2(a.z-b.z,b.x-a.x),0))
	if DisplayServer.get_name() == "headless": return
	for sheet: Array in [["Ground",Ground.mesh()],["Country",Ground.far_mesh()]]:
		var land := MeshInstance3D.new()
		land.name = sheet[0]
		land.mesh = sheet[1]
		land.material_override = _sandstone()
		if sheet[0] == "Country": land.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(land)

var _sand: ShaderMaterial

## Loose rock is cut from the same bands as the walls.
func _sandstone() -> ShaderMaterial:
	if not _sand:
		_sand = ShaderMaterial.new()
		_sand.shader = preload("res://canyon/ground.gdshader")
		_sand.set_shader_parameter("detail",Look.DETAIL)
		_sand.set_shader_parameter("detail_normal",Look.DETAIL_NORMAL)
	return _sand

## Puts a rock in both halves, solid and drawn. `basis` carries its size.
func _rock(number: int, at: Vector3, lie: Basis, spots: Dictionary, twin := true) -> void:
	var model := _rock_mesh(number)
	for half in (2 if twin else 1):
		var pose := Transform3D(Basis(Vector3.UP,half*PI)*lie,turn(at,half*2))
		if not spots.has(number): spots[number] = []
		spots[number].append(pose)
		# The size goes into the points, since shapes should not be stretched.
		var points := model.get_faces()
		for i in points.size(): points[i] = pose.basis*points[i]
		var hull := ConvexPolygonShape3D.new()
		hull.points = points
		var collider := CollisionShape3D.new()
		collider.shape = hull
		collider.position = pose.origin
		_static_body.add_child(collider)

static var _models := {}

static func _rock_mesh(number: int) -> ArrayMesh:
	if not _models.has(number): _models[number] = Jungle.rock(number)
	return _models[number]

func _rocks() -> void:
	var spots := {}
	var rng := RandomNumberGenerator.new()
	rng.seed = 1848
	for i in BOULDERS.size():
		var boulder: Array = BOULDERS[i]
		var size: float = boulder[2]
		var lie := Basis.from_euler(Vector3(rng.randf_range(-.25,.25),rng.randf()*TAU,rng.randf_range(-.25,.25)))*Basis.from_scale(Vector3(size*rng.randf_range(.9,1.25),size*rng.randf_range(.65,1.25),size*rng.randf_range(.85,1.1)))
		_rock(20+i%5,Ground.on(boulder[0],boulder[1])+Vector3.UP*size*.28,lie,spots)
	# The slabs that roof the Slot rest on the ridge and run back into the wall.
	for roof: Array in ROOFS:
		var x: float = roof[0]
		var middle := Vector3(x,Ground.RIDGE_TOP+.4,Ground.bend(x)+_wall_at(x)-7.5)
		var lie := Basis.from_euler(Vector3(.06,x*.05,.05))*Basis.from_scale(Vector3(roof[1]*.7,2.0,roof[2]*.8))
		_rock(31,middle,lie,spots)
	for number: int in spots: Jungle.spread(self,_rock_mesh(number),_sandstone(),spots[number],"Rocks%d" % number,true)

## How far the south wall is from the middle of the canyon.
static func _wall_at(x: float) -> float:
	var out := 30.0
	while Ground.depth(x,Ground.bend(x)+out) > 0: out += .25
	return out

## The landmark: a span of weathered stone over the hill in the middle, tall enough to drive under.
func _arch() -> void:
	const STEPS := 30
	const SIDES := 12
	var noise := FastNoiseLite.new()
	noise.seed = 61
	noise.frequency = .16
	noise.fractal_octaves = 3
	var out := Vector3(sin(.5),0,cos(.5))*17.0
	var rows := []
	for i in STEPS+1:
		var t := float(i)/STEPS
		var a := PI*t
		var middle := out*cos(a)+Vector3.UP*(Ground.height(0,0)-3.5+17.0*pow(sin(a),.72))
		var way := (out.normalized()*-sin(a)+Vector3.UP*cos(a)*1.0).normalized()
		var side := out.normalized().cross(Vector3.UP)
		var up := side.cross(way).normalized()
		var thick := lerpf(4.3,2.1,pow(sin(a),.8))
		var row := []
		for n in SIDES:
			var turned := TAU*n/SIDES
			var spoke := side*cos(turned)*1.25+up*sin(turned)
			var at := middle+spoke*thick
			# Even noise keeps the arch the same after half a turn.
			row.append(middle+spoke*thick*(1.0+(noise.get_noise_3dv(at)+noise.get_noise_3dv(Vector3(-at.x,at.y,-at.z)))*.32))
		rows.append(row)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for i in STEPS:
		for n in SIDES:
			var m := (n+1)%SIDES
			for corner: Vector3 in [rows[i][n],rows[i][m],rows[i+1][m],rows[i][n],rows[i+1][m],rows[i+1][n]]: st.add_vertex(corner)
	st.generate_normals()
	var span := MeshInstance3D.new()
	span.name = "Arch"
	span.mesh = st.commit()
	span.material_override = _sandstone()
	add_child(span)
	var collider := CollisionShape3D.new()
	collider.shape = span.mesh.create_trimesh_shape()
	collider.shape.backface_collision = true
	_static_body.add_child(collider)

# ---- The bases ---------------------------------------------------------------

## Built for the west, with its front to the east.
func _blockhouse(team: String) -> void:
	var x := BASE.x
	var z := BASE.z
	_slab(x-12,x+12,z-11,z+11,0,"deck",1.2)
	# A wide door in front, one on each side at the back, and a slit to shoot from beside the front door.
	_wall("z",x+9.6,z-9.6,z+9.6,0,DECK-.5,"wall",[[z-8.0,z-5.0,1.2,2.5,team],[z-3.2,z+3.2,0,3.7,team],[z+5.0,z+8.0,1.2,2.5,team]])
	_wall("z",x-9.6,z-9.6,z+9.6,0,DECK-.5,"wall",[[z-1.6,z+1.6,1.4,2.8,team]])
	for s: int in [-1,1]: _wall("x",z+s*9.2,x-9.2,x+9.2,0,DECK-.5,"wall",[[x-7.6,x-4.4,0,3.2,team]])
	# A screen hides the flag from the front door.
	_panel("z",x+1.6,z-3.4,z+3.4,0,DECK-.5,"wall",.6)
	_place("z",x+1.6,z,2.5,Vector3(4.6,.14,.66),team)
	for s: int in [-1,1]:
		_pier(x+1.6,z+s*6.3,0,DECK-.5,.9,"wall")
		_cover(x+6.0,z+s*6.2,0,Vector3(1.3,1.2,2.6),"wall")
	_slab(x-10.4,x+10.4,z-10,z+10,DECK,"deck")
	# Ramps climb both sides to the roof, from the front to the back.
	for s: int in [-1,1]:
		_incline(Vector3(x+11.6,0,z+s*11.7),Vector3(x-3.4,DECK,z+s*11.7),3.4,"deck")
		_slab(x-8.0,x-3.4,z+s*11.7-1.7,z+s*11.7+1.7,DECK,"deck")
		for leg: float in [-7.2,-3.8]: _pier(x+leg,z+s*12.9,0,DECK-.5,.6,"wall")
		_rail("x",z+s*9.87,x-3.0,x+10.3,DECK)
		_rail("x",z+s*9.87,x-10.3,x-8.3,DECK)
		_rail("x",z+s*13.27,x-8.0,x-3.5,DECK)
		_rail("z",x-7.87,z+s*11.7-1.5,z+s*11.7+1.5,DECK)
	_rail("z",x+10.27,z-9.7,z-2.4,DECK)
	_rail("z",x+10.27,z+2.4,z+9.7,DECK)
	_rail("z",x-10.27,z-9.7,z+9.7,DECK)
	_cover(x+5.6,z-5.0,DECK,Vector3(1.1,1.2,3.0),"wall")
	_cover(x+5.6,z+5.0,DECK,Vector3(1.1,1.2,3.0),"wall")
	_cover(x-4.8,z,DECK,Vector3(1.2,1.9,3.6),"wall")
	# Buttresses and a lit band, so that each base reads from the far end of the canyon.
	for s: int in [-1,1]:
		for e: int in [-1,1]:
			_box(Vector3(x+e*10.5,2.3,z+s*8.9),Vector3(1.5,5.0,1.9),"monolith",true,Vector3(0,0,e*.10))
		_box(Vector3(x+10.52,DECK-.25,z+s*5.9),Vector3(.1,.16,5.6),team)
		_box(Vector3(x-10.52,DECK-.25,z+s*5.0),Vector3(.1,.16,7.4),team)
		_box(Vector3(x-9.2,DECK+2.4,z+s*8.7),Vector3(.8,5.2,.8),"monolith",true)
		_box(Vector3(x-9.2,DECK+3.1,z+s*8.7),Vector3(.86,3.0,.2),team)
	_box(Vector3(x-9.2,DECK+5.1,z),Vector3(1.0,.8,18.4),"monolith",true)
	_box(Vector3(x-9.2,DECK+5.1,z),Vector3(1.06,.16,16.0),team)
	for s: int in [-1,1]: _box(Vector3(x-4.6,DECK-.56,z+s*4.6),Vector3(3.4,.10,.5),"lamp")
	_box(Vector3(x+5.6,DECK-.56,z),Vector3(.5,.10,5.0),"lamp")

# ---- Gameplay ------------------------------------------------------------------

static func armory() -> Array:
	var items := [["rocket",Ground.on(0,0),120]]
	for half in 2:
		for item: Array in [["sniper",[-32,Ground.bend(-32)-44.5],90],["shotgun",[-41,Ground.bend(-41)+41.5],60],
				["br",[-97,-6.0,DECK],25],["br",[-60,-13],25],["smg",[-97,-13.0,0],25],["repeater",[-97,1.0,0],35],
				["crystal",[-66,17],40],["pistol",[-24,16],20],["stickies",[-91.0,-6.0,0],40],["stickies",[-16,-13],40],
				["frags",[-88.0,-13.6,0],30],["frags",[-44,-9],30],["frags",[-14,Ground.bend(-14)+36],30]]:
			var at := _spot(item[1])
			# Off the whole metres, where a line straight down can slip between two triangles of the ground.
			if item[1].size() == 2: at = Ground.on(at.x+.3,at.z+.2)
			items.append([item[0],turn(at,half*2),item[2]])
	return spots_of(items)

func _wire_bots() -> void:
	for spot: Array in [[-94,-6,0],[-96,-6,DECK],[-80,-6],[-70,-18],[-66,30],[-58,0],[-46,Ground.bend(-46)+41.5],[-30,Ground.bend(-30)-45],
			[-50,-26],[-38,10],[-24,-8],[-18,30],[-10,14],[-104,18]]:
		for half in 2: patrol_points.append(turn(_spot(spot),half*2)+Vector3.UP*.1)
	patrol_points.append(Ground.on(0,0)+Vector3.UP*.1)

## In Team Death Match red opens in the west and blue in the east.
func _opening_side(team: int, at: Vector3) -> bool:
	return (at.x < 0) == (team == 0)

## Rolling ground would break into thousands of slivers, and a search gives up after a few thousand pieces.
func tune_bake(mesh: NavigationMesh) -> void:
	mesh.edge_max_error = 1.6
	mesh.detail_sample_distance = 24.0
	mesh.detail_sample_max_error = 2.0
	mesh.region_min_size = 8.0

# ---- Light and air ---------------------------------------------------------------

func _sky() -> void:
	# A clear, dry afternoon: a low sun from the south-west and dust in the distance.
	var sun := Look.world(self,Vector3(-38,-52,0),{"key": Color("#ffdfb4"),"key_energy": 2.5,"shafts": .7,
		"ambient": Color("#a99f9c"),"ambient_energy": .85,"fog": Color("#d9b593"),"fog_density": .00085,"fog_sun": .16,"air": .0016,"air_tint": Color("#f2dcc2"),
		"saturation": 1.04,
		"sky": {"cover": .34,"ring": .0,"brightness": 1.0,"zenith": Color("#3f78b4"),"horizon": Color("#e3c8a8"),"ground": Color("#a5765a"),
			"cloud_dark": Color("#a08f8c"),"cloud_light": Color("#fff1dc"),"sun_tint": Color("#ffdca6")}})
	sun.directional_shadow_max_distance = 170
	sun.light_angular_distance = .2
	sun.shadow_bias = .09
	sun.shadow_normal_bias = 2.4

func _finish_atmosphere() -> void:
	if DisplayServer.get_name() == "headless": return
	_scrub()
	Look.motes(self,Vector3(0,7,0),Vector3(110,7,45),260,Color(1,.86,.62,.40),.03)
	for half in 2:
		_quarter = half*2
		var tint := RED if half == 0 else BLUE
		# A pillar of light over each base shows the way home.
		Look.beam(self,_at(BASE+Vector3(-9.2,DECK+5.4,0)),.55,90.0,tint,.30)
		for lamp: Array in [[Vector3(-4.6,3.6,-4.6),12.0,2.6],[Vector3(-4.6,3.6,4.6),12.0,2.6],[Vector3(5.6,3.6,0),11.0,2.2]]:
			_light(BASE+lamp[0],tint.lerp(Color("#ffe3b8"),.7),lamp[1],lamp[2])
		_probe(_at(BASE+Vector3(0,2.3,0)),Vector3(20,4.6,20))
	_quarter = 0
	_glow_items()

## Dry grass and low scrub, thickest where the ground is green. All of it is below knee height.
func _scrub() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	# In plots, so that far ones are not drawn at all.
	var plots := {}
	var clumps := FastNoiseLite.new()
	clumps.seed = 5
	clumps.frequency = .07
	for tries in 16000:
		var at := Vector2(rng.randf_range(-118,118),rng.randf_range(-62,62))
		if clumps.get_noise_2dv(at) < rng.randf_range(-.35,.45): continue
		if Ground.depth(at.x,at.y) < 1.0 or Ground.track(at.x,at.y) > .1: continue
		var base := Vector2(absf(at.x)-absf(BASE.x),at.y-BASE.z*signf(-at.x))
		if absf(base.x) < 13 and absf(base.y) < 15: continue
		var spot := Ground.on(at.x,at.y)
		if Ground.normal(at.x,at.y).y < .84: continue
		if rng.randf() < .12:
			var size := rng.randf_range(.10,.34)
			_sow(plots,2,Transform3D(Basis.from_euler(Vector3(rng.randf(),rng.randf()*TAU,rng.randf())).scaled(Vector3.ONE*size),spot))
			continue
		var wide := rng.randf_range(.34,.72)
		_sow(plots,rng.randi()%2,Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3(wide,wide*rng.randf_range(.45,.8),wide)),spot-Vector3.UP*.03))
	var blades := ShaderMaterial.new()
	blades.shader = preload("res://canyon/scrub.gdshader")
	var meshes := [_tuft(0),_tuft(1),_rock_mesh(20)]
	for plot: Vector3i in plots:
		Jungle.spread(self,meshes[plot.z],blades if plot.z < 2 else _sandstone(),plots[plot],"Scrub",false).visibility_range_end = 110.0

static func _sow(plots: Dictionary, kind: int, spot: Transform3D) -> void:
	var plot := Vector3i(floori(spot.origin.x/30.0),floori(spot.origin.z/30.0),kind)
	if not plots.has(plot): plots[plot] = []
	plots[plot].append(spot)

static func _tuft(number: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 300+number
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 26:
		var a := rng.randf()*TAU
		var out := Vector3(sin(a),0,cos(a))
		var side := Vector3(out.z,0,-out.x)*rng.randf_range(.018,.035)
		var foot := out*rng.randf_range(.0,.28)
		var knee := foot+out*rng.randf_range(.08,.22)+Vector3.UP*rng.randf_range(.30,.55)
		var tip := knee+out*rng.randf_range(.10,.34)+Vector3.UP*rng.randf_range(.10,.40)
		for corner: Array in [[foot-side,0.0],[foot+side,0.0],[knee+side*.7,.6],[foot-side,0.0],[knee+side*.7,.6],[knee-side*.7,.6],[knee-side*.7,.6],[knee+side*.7,.6],[tip,1.0]]:
			st.set_color(Color(corner[1],0,0))
			st.set_normal((Vector3.UP+out*.35).normalized())
			st.add_vertex(corner[0])
	return st.commit()
