extends "res://four_shrines.gd"
## Overgrowth: a ruined complex deep in the rainforest, for six to eight players, with room for sixteen.
##
##   NW Sunspire   three-floor tower, sniper            North: Processional   long windowed gallery
##   NE Archive    enclosed stacks on two floors        East:  Conduit        tunnel under an open walkway
##   SE Cistern    flooded hall with a lift             South: Sluice         tunnel under a broken gallery
##   SW Rootworks  open garden around a giant tree      West:  Rootway        overgrown double corridor
##
## Every corridor has a lower and an upper level, and four different bridges lead from the corners to the Heart.
## Floors are at 0, 6 and 12 metres: too far apart to jump, so every climb is a ramp or a lift.
## +X is east and +Z is south. Only pickups, lifts and bot links are shared with Four Shrines.

const Jungle = preload("res://overgrowth/jungle.gd")
const HALF := Vector2(42.8,37.8)
const L1 := 6.0
const L2 := 12.0
const ROOF := 12.4
const TREE := Vector3(-29.8,0,24.8)
const T := .8
const THEME := {"sun": Color("#ffbf52"), "archive": Color("#58a8ff"), "water": Color("#3fe0c4"), "root": Color("#a4e05a"), "heart": Color("#d8f6ff")}
# Lift rise speed that carries a player one full floor up.
const CLIMB := 15.0

# Where each pilot appears, and the point they face.
const STARTS := [
	[Vector3(-31.4,0,-25),Vector3(-24,0,-25)], [Vector3(-27.4,6,-24.4),Vector3(-21.4,6,-16.4)],
	[Vector3(-34.5,6,-34.8),Vector3(-26,6,-33.4)], [Vector3(-39.8,0,-35),Vector3(-31,0,-35)],
	[Vector3(-39.6,0,-6),Vector3(-34.5,0,-10)], [Vector3(-38.4,6,-10),Vector3(-36,6,0)],
	[Vector3(-36.8,6,11),Vector3(-38,6,22)], [Vector3(-39.4,0,9.8),Vector3(-34.5,0,10.2)],
	[Vector3(-39.6,0,34.6),Vector3(-34,0,27)], [Vector3(-41,6,33),Vector3(-31,6,31.4)],
	[Vector3(-27,0,17.2),Vector3(-26.6,0,24)], [Vector3(-18.4,6,34.6),Vector3(-8,6,32)],
	[Vector3(-17.6,0,35.6),Vector3(-13.2,0,29)], [Vector3(-17.8,0,-35.4),Vector3(-13.2,0,-29)],
	[Vector3(17.6,0,-35.6),Vector3(13.2,0,-29)], [Vector3(39.4,0,-23.8),Vector3(33,0,-22.4)],
	[Vector3(24.8,6,-34.8),Vector3(22,6,-28)], [Vector3(40.2,6,-28.6),Vector3(38.9,6,-24)],
	[Vector3(39.6,0,-6.6),Vector3(34.5,0,-9)], [Vector3(37.2,0,3.2),Vector3(37.4,0,14)],
	[Vector3(39.6,0,34.8),Vector3(33,0,32)], [Vector3(22.6,6,34.8),Vector3(23,6,25)],
	[Vector3(40,6,18),Vector3(29,6,18)], [Vector3(13,0,35.4),Vector3(13,0,28)],
	[Vector3(7.6,6,31.8),Vector3(0,6,33)], [Vector3(40.2,0,-35),Vector3(39.6,0,-28)],
	[Vector3(22.2,0,18),Vector3(27.5,0,23)], [Vector3(8,6,-31),Vector3(0,6,-31.6)],
]

var jets: Array[Dictionary] = []

func _tune_navigation() -> void:
	# This map is large; a slightly coarser grid keeps hosting it quick.
	nav_cell = .1875
	super._tune_navigation()

func _build() -> void:
	_static_body.name = "Ruins"
	add_child(_static_body)
	_materials = {
		"stone": Look.surface(Color("#8a7f6b"),1,{"alt": Color("#666657"),"moss_amount": .62,"rough": .80,"bevel": .07}),
		"pale": Look.surface(Color("#a99872"),1,{"alt": Color("#857b62"),"moss_amount": .34,"rough": .72,"bevel": .07,"scale": 1.15}),
		"slate": Look.surface(Color("#48535f"),4,{"alt": Color("#394550"),"moss_amount": .22,"rough": .55,"metal": .25,"bevel": .06}),
		"wet": Look.surface(Color("#55706a"),1,{"alt": Color("#3e5651"),"moss_amount": .50,"wetness": .9,"rough": .60,"bevel": .06}),
		"mossy": Look.surface(Color("#716c52"),1,{"alt": Color("#515a3c"),"moss_amount": .95,"moss": Color("#4b6a28"),"rough": .86,"bevel": .08}),
		"floor": Look.surface(Color("#77705f"),5,{"alt": Color("#5b6051"),"moss_amount": .55,"rough": .78,"wetness": .35,"scale": .8}),
		"yard": Look.surface(Color("#5c5a40"),1,{"alt": Color("#444c2c"),"moss_amount": 1.0,"moss": Color("#46601f"),"rough": .92,"wetness": .5,"scale": 1.2}),
		"monolith": Look.surface(Color("#4e4741"),1,{"alt": Color("#3b3d3a"),"moss_amount": .45,"rough": .66,"bevel": .18,"scale": 2.0}),
		"bronze": Look.surface(Look.BRONZE,2,{"metal": .85,"rough": .42,"moss_amount": .25,"bevel": .015,"carve": .7}),
		"rock": Look.surface(Color("#6f6a5a"),0,{"alt": Color("#4c5142"),"moss_amount": .85,"moss": Color("#4b6a28"),"rough": .9}),
		"moss": Look.surface(Color("#3f5a22"),0,{"moss_amount": .9,"moss": Color("#5c7f2c"),"bevel": .03}),
		"gate": Look.glow(Look.ENERGY,2.4),
	}
	for id: String in THEME: _materials[id] = Look.glow(THEME[id],1.5)
	var water := ShaderMaterial.new()
	water.shader = preload("res://shrines/water.gdshader")
	water.set_shader_parameter("detail_normal",Look.DETAIL_NORMAL)
	_materials["pool"] = water
	for key: String in _materials:
		_batches[key] = []
		_batches[key+"_detail"] = []
	_sky()
	_grounds()
	_shell()
	_sunspire()
	_archive()
	_cistern()
	_rootworks()
	_processional()
	_conduit()
	_sluice()
	_rootway()
	_heart()
	_yards()
	_monoliths()
	_arm()
	_wire_bots()
	for start: Array in STARTS:
		var facing: Vector3 = start[1]-start[0]
		facing.y = 0
		spawns.append(Transform3D(Basis.looking_at(facing,Vector3.UP),start[0]+Vector3.UP*.06))
	_flush_geometry()
	_debris(Rect2(-42,-37,84,74),520,["stone","mossy","slate"])
	_finish_atmosphere()
	gate_sound = _chime()

# ---- Building blocks -------------------------------------------------------

## A floor slab given by its edges and walking height, with a bronze lip.
func _slab(x0: float, x1: float, z0: float, z1: float, top: float, surface: String, thick := .5) -> void:
	_box(Vector3((x0+x1)*.5,top-thick*.5,(z0+z1)*.5),Vector3(x1-x0,thick,z1-z0),surface,true)

## A wall along X ("x") or Z ("z") centred on `at`. Holes are [from, to, bottom, top, theme]; each gets a frame.
func _wall(axis: String, at: float, from: float, to: float, y0: float, y1: float, surface: String, holes := []) -> void:
	var cursor := from
	for hole: Array in holes:
		_panel(axis,at,cursor,hole[0],y0,y1,surface)
		_panel(axis,at,hole[0],hole[1],y0,hole[2],surface)
		_panel(axis,at,hole[0],hole[1],hole[3],y1,surface)
		_frame(axis,at,hole)
		cursor = hole[1]
	_panel(axis,at,cursor,to,y0,y1,surface)

func _panel(axis: String, at: float, a: float, b: float, y0: float, y1: float, surface: String, thick := T) -> void:
	if b-a < .02 or y1-y0 < .02: return
	_place(axis,at,(a+b)*.5,(y0+y1)*.5,Vector3(b-a,y1-y0,thick),surface,true)

## `size` is given as length along the wall, height, thickness through it.
func _place(axis: String, at: float, along: float, y: float, size: Vector3, surface: String, solid := false, roll := 0.0) -> void:
	if axis == "x": _box(Vector3(along,y,at),size,surface,solid,Vector3(0,0,roll))
	else: _box(Vector3(at,y,along),size,surface,solid,Vector3(0,-PI/2,roll))

## Jambs, a lintel, angled shoulders and a light line. Trim only: the clear opening is exactly the hole.
func _frame(axis: String, at: float, hole: Array) -> void:
	var a: float = hole[0]
	var b: float = hole[1]
	var low: float = hole[2]
	var high: float = hole[3]
	var glow: String = hole[4] if hole.size() > 4 else "gate"
	var door: bool = high-low > 2.6
	# Trim grows with the opening, so a great door reads as one.
	var bulk := clampf((high-low)/4.4,.8,1.25)*.5
	for s: int in [-1,1]:
		var edge := a if s < 0 else b
		_place(axis,at,edge+s*bulk*.5,(low+high)*.5,Vector3(bulk,high-low+.3,T+.30),"monolith")
		_place(axis,at,edge+s*.01,(low+high)*.5,Vector3(.05,high-low,T+.02),"monolith")
		for f: int in [-1,1]: _place(axis,at+f*(T*.5+.13),edge+s*.07,(low+high)*.5,Vector3(.07,high-low,.07),"bronze")
		_place(axis,at,edge-s*bulk*.5,high-bulk*.38,Vector3(bulk*1.7,bulk*.44,T+.16),"monolith",false,s*PI/4)
	_place(axis,at,(a+b)*.5,high+bulk*.46,Vector3(b-a+bulk*2,bulk,T+.34),"monolith")
	for f: int in [-1,1]: _place(axis,at+f*(T*.5+.18),(a+b)*.5,high+bulk*.40,Vector3((b-a)*.62,.06,.03),glow)
	_place(axis,at,(a+b)*.5,high-.02,Vector3((b-a)*.40,.03,.12),glow)
	if not door or low > .5: _place(axis,at,(a+b)*.5,low-.045,Vector3(b-a+.7,.12,T+.30),"monolith")

func _pier(x: float, z: float, y0: float, y1: float, width: float, surface: String, depth := 0.0) -> void:
	var d := depth if depth > 0 else width
	_box(Vector3(x,(y0+y1)*.5,z),Vector3(width,y1-y0,d),surface,true)
	for end: Array in [[y0+.16,.32],[y1-.16,.32]]: _box(Vector3(x,end[0],z),Vector3(width+.16,end[1],d+.16),"monolith")
	_box(Vector3(x,y1-.42,z),Vector3(width+.07,.09,d+.07),"bronze")

## Low cover: chest-high, with a dark plinth and cap.
func _cover(x: float, z: float, y: float, size: Vector3, surface: String, yaw := 0.0) -> void:
	_box(Vector3(x,y+size.y*.5,z),size,surface,true,Vector3(0,yaw,0))
	_box(Vector3(x,y+.10,z),Vector3(size.x+.08,.2,size.z+.08),"monolith",false,Vector3(0,yaw,0))
	_box(Vector3(x,y+size.y-.05,z),Vector3(size.x+.05,.11,size.z+.05),"monolith",false,Vector3(0,yaw,0))
	_box(Vector3(x,y+size.y-.17,z),Vector3(size.x+.02,.05,size.z+.02),"bronze",false,Vector3(0,yaw,0))

func _rail(axis: String, at: float, a: float, b: float, y: float) -> void:
	_panel(axis,at,a,b,y,y+.90,"stone",.26)
	_place(axis,at,(a+b)*.5,y+.92,Vector3(b-a+.08,.09,.36),"monolith")
	_place(axis,at,(a+b)*.5,y+.80,Vector3(b-a+.02,.05,.29),"bronze")

## A straight incline whose surface meets both floors exactly.
func _incline(foot: Vector3, lip: Vector3, width: float, surface: String, thick := .3) -> void:
	var rise := lip-foot
	var side := rise.cross(Vector3.UP).normalized()
	var along := rise.normalized()
	var frame := Basis(side,side.cross(along),-along)
	var mid := (foot+lip)*.5-frame.y*thick*.5
	_box(mid,Vector3(width,thick,rise.length()),surface,true,frame.get_euler())
	for s: int in [-1,1]:
		_box(mid+side*s*(width*.5-.09)+frame.y*(thick*.5+.004),Vector3(.13,.016,rise.length()),"bronze",false,frame.get_euler())
	for i in int(rise.length()/1.1):
		var at := foot.lerp(lip,(i+.6)*1.1/rise.length())
		_box(at+frame.y*.004,Vector3(width-.5,.014,.07),"monolith",false,frame.get_euler())

## Pilasters, a skirting course and a cornice along one face of a long wall. `face` is which side they stand on.
func _dress(axis: String, at: float, a: float, b: float, y0: float, y1: float, face: int, gaps := []) -> void:
	var plane := at+face*(T*.5)
	_place(axis,plane,(a+b)*.5,y1-.22,Vector3(b-a,.42,.34),"monolith")
	_place(axis,plane,(a+b)*.5,y1-.52,Vector3(b-a,.09,.24),"bronze")
	var steps := maxi(1,roundi((b-a)/4.8))
	for i in steps+1:
		var along := lerpf(a+.2,b-.2,float(i)/steps)
		var blocked := false
		for gap: Array in gaps:
			if along > gap[0]-.7 and along < gap[1]+.7: blocked = true
		if blocked: continue
		_place(axis,plane,along,(y0+y1)*.5,Vector3(.72,y1-y0,.24),"monolith")
		_place(axis,plane,along,y0+.35,Vector3(.92,.7,.34),"monolith")
		_place(axis,plane+face*.13,along,(y0+y1)*.5+.2,Vector3(.14,(y1-y0)*.55,.04),"bronze")

## Creeper hanging from an edge. Kept above head height so it never hides a player.
var _creepers := [[],[]]

func _creep(axis: String, at: float, a: float, b: float, y: float, face: int, drop := .9, density := .7) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([axis,at,a,b,y,face])
	var along := a+.3
	while along < b:
		if rng.randf() < density:
			var length := drop*rng.randf_range(.55,1.15)
			var width := rng.randf_range(1.0,2.0)
			var yaw := (0.0 if face > 0 else PI) if axis == "x" else (PI/2 if face > 0 else -PI/2)
			var pos := Vector3(along,y,at+face*.04) if axis == "x" else Vector3(at+face*.04,y,along)
			_creepers[rng.randi()%2].append(Transform3D(Basis(Vector3.UP,yaw)*Basis.from_scale(Vector3(width,length,1)),pos))
		along += rng.randf_range(.7,1.3)

# ---- The site ----------------------------------------------------------------

func _grounds() -> void:
	# One floor for each district, so footing tells you where you are.
	_slab(-42.8,-20,-37.8,-15,0,"pale",1)
	_slab(20,42.8,-37.8,-15,0,"slate",1)
	_slab(20,42.8,15,37.8,0,"wet",1)
	_slab(-42.8,-20,15,37.8,0,"yard",1)
	_slab(-20,20,-37.8,-29.5,0,"floor",1)
	_slab(-20,20,29.5,37.8,0,"wet",1)
	_slab(-42.8,-34.5,-15,15,0,"mossy",1)
	_slab(34.5,42.8,-15,15,0,"slate",1)
	_slab(-20,20,-29.5,29.5,0,"yard",1)
	_slab(-34.5,-20,-15,15,0,"yard",1)
	_slab(20,34.5,-15,15,0,"yard",1)
	# Foundations, seen from the windows.
	_box(Vector3(0,-3.5,0),Vector3(86.6,5,76.6),"monolith")

func _shell() -> void:
	# Outer walls. Their openings look out into the forest.
	_wall("x",-37.4,-42.8,-20,0,L1,"stone")
	_wall("x",-37.4,20,42.8,0,L1,"stone")
	_wall("x",-37.4,-42.8,-20,L1,L2,"pale",[[-37.5,-30,7.0,10.3,"sun"]])
	_wall("x",-37.4,-42.8,-20.6,L2,17.6,"pale",[[-39,-29.4,12.9,16.8,"sun"]])
	# The nave windows run through both floors.
	_wall("x",-37.4,-20,20,0,ROOF,"stone",[[-16.6,-11,6.9,11.0,"heart"],[-5.8,-1.1,1.2,11.2,"heart"],[1.1,5.8,1.2,11.2,"heart"],[11,16.6,6.9,11.0,"heart"]])
	_wall("x",-37.4,20,42.8,L1,ROOF,"slate")
	_wall("x",37.4,-42.8,42.8,0,L1,"stone")
	_wall("x",37.4,-42.8,-20,L1,7.0,"mossy")
	_wall("x",37.4,-20,20,L1,ROOF,"stone",[[-16.8,-9.4,6.9,11.2,"water"],[9.4,16.8,6.9,11.2,"water"]])
	_wall("x",37.4,20,42.8,L1,ROOF,"wet",[[24,34.6,6.9,11.4,"water"]])
	_wall("z",-42.4,-37,37,0,L1,"stone")
	_wall("z",-42.4,-37,-15,L1,L2,"pale",[[-34.6,-31.0,7.0,10.3,"sun"],[-20.2,-16.6,7.0,10.3,"sun"]])
	_wall("z",-42.4,-37,-15,L2,17.6,"pale",[[-35,-23.4,12.9,16.8,"sun"]])
	_wall("z",-42.4,-15,15,L1,ROOF,"mossy",[[-12.4,-5,6.9,11.2,"root"],[5,12.4,6.9,11.2,"root"]])
	_wall("z",-42.4,15,37,L1,7.0,"mossy")
	_wall("z",42.4,-37,37,0,L1,"stone")
	_wall("z",42.4,-37,-15,L1,ROOF,"slate",[[-30,-26.4,7.2,10.4,"archive"]])
	_wall("z",42.4,-15,15,L1,7.0,"slate")
	_wall("z",42.4,15,37,L1,ROOF,"wet",[[19.4,32.6,6.9,11.6,"water"]])
	for edge: Array in [["x",37.4,-42.8,-20],["z",-42.4,15,37.4],["z",42.4,-15,15]]:
		_place(edge[0],edge[1],(edge[2]+edge[3])*.5,7.02,Vector3(edge[3]-edge[2],.16,1.0),"monolith")
	# Invisible walls: the perimeter, and the roofs, which would otherwise be perfect places to hide.
	_fence(Vector3(-43.1,32,0),Vector3(.6,72,78))
	_fence(Vector3(43.1,32,0),Vector3(.6,72,78))
	_fence(Vector3(0,32,-38.1),Vector3(88,72,.6))
	_fence(Vector3(0,32,38.1),Vector3(88,72,.6))
	for roof: Array in [[-19.8,20,-38.3,-28.9],[19.3,43,-38.3,-14.3],[19.3,43,14.3,38.3],[-20,20,28.9,38.3],[-43,-33.8,-14.3,15.2]]:
		_fence(Vector3((roof[0]+roof[1])*.5,40.5,(roof[2]+roof[3])*.5),Vector3(roof[1]-roof[0],55,roof[3]-roof[2]))

var _fences: StaticBody3D

func _fence(center: Vector3, size: Vector3) -> void:
	if not _fences:
		_fences = StaticBody3D.new()
		_fences.name = "Bounds"
		_fences.collision_layer = 4
		_fences.collision_mask = 0
		add_child(_fences)
	var shape := BoxShape3D.new()
	shape.size = size
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.position = center
	_fences.add_child(collider)

func _sunspire() -> void:
	_wall("z",-20,-37,-17,0,L1,"pale",[[-36.2,-30.4,0,4.9,"sun"],[-26.6,-21.2,0,4.4,"sun"]])
	_wall("z",-20,-37,-20.8,L1,L2,"pale",[[-36.2,-30.4,L1,10.9,"sun"],[-27.8,-22.4,7.0,10.4,"sun"]])
	_wall("x",-15,-42,-21.4,0,L1,"pale",[[-41.2,-35.4,0,4.9,"sun"],[-30,-25,0,4.4,"sun"]])
	_wall("x",-15,-42,-24.6,L1,L2,"pale",[[-41.2,-35.8,L1,10.9,"sun"],[-32.4,-27.4,7.0,10.4,"sun"]])
	_pier(-20.7,-16,0,5.5,1.6,"pale")
	# First floor, around an open stairwell.
	_slab(-42,-19.4,-37,-29.6,L1,"pale")
	_slab(-34,-19.4,-29.6,-20.8,L1,"pale")
	_slab(-42,-19.4,-20.8,-14.4,L1,"pale")
	_incline(Vector3(-39.7,0,-18.4),Vector3(-39.7,L1,-29.6),4.6,"pale")
	_rail("z",-33.87,-29.5,-20.9,L1)
	_rail("x",-29.73,-37.2,-34.0,L1)
	_rail("x",-20.67,-41.9,-34.0,L1)
	_pier(-30,-29.4,L1,11.5,3.6,"pale",1.6)
	# Second floor: the sniper's gallery, reached by the upper ramp or the lift.
	_incline(Vector3(-24,L1,-17.9),Vector3(-35.2,L2,-17.9),4.2,"pale")
	_slab(-42,-25,-37,-31.4,L2,"pale")
	_slab(-42,-20.6,-31.4,-20,L2,"pale")
	_slab(-42,-35.2,-20,-14.4,L2,"pale")
	for run: Array in [["x",-20.13,-35.0,-29.1],["x",-20.13,-25.9,-20.7],["z",-20.73,-31.2,-27.8],["z",-20.73,-25.0,-20.2],["x",-14.55,-42,-35.2],["x",-31.27,-24.8,-20.7]]:
		_rail(run[0],run[1],run[2],run[3],L2)
	_cover(-28.6,-26.4,L2,Vector3(3.4,1.2,1.0),"pale",.5)
	_cover(-37.4,-24.6,L2,Vector3(1.1,1.2,3.0),"pale")
	for at: Array in [[-28.2,-21.4],[-28.2,-35.6],[-40.6,-21.4]]: _pier(at[0],at[1],L2,17.6,1.2,"pale")
	_box(Vector3(-35,17.9,-29.2),Vector3(15.7,.6,18.6),"pale",true)
	_box(Vector3(-35,18.32,-29.2),Vector3(16.6,.34,19.5),"monolith")
	_box(Vector3(-35,17.62,-29.2),Vector3(13.0,.06,.16),"sun")
	_box(Vector3(-35,17.62,-29.2),Vector3(.16,.06,15.4),"sun")
	# A partition splits the ground floor so the ramp cannot be watched from the yard door.
	_wall("z",-33,-30.4,-21.4,0,5.5,"pale")
	_cover(-25.6,-31.0,0,Vector3(2.6,1.25,1.4),"pale")
	_cover(-28.4,-19.8,0,Vector3(1.3,1.25,2.6),"pale")
	_jet(Vector3(-22.6,L1,-34.6),Vector3.LEFT,"sun")
	_dress("z",-20,-28.9,-17,0,L1,1,[[-26.6,-21.2]])
	_dress("x",-15,-34.4,-21.4,0,L1,1,[[-30,-25]])
	_dress("x",-15,-34.4,-24.6,L1,L2,1,[[-32.4,-27.4]])
	_dress("z",-42.4,-37,-15,L1,L2-.5,1,[[-34.6,-31.0],[-20.2,-16.6]])
	_creep("x",-19.92,-34.8,-20.8,11.5,1,1.5)
	_creep("z",-20.52,-31.2,-20.2,11.5,1,1.4)
	_label("SUNSPIRE",Vector3(-19.30,5.28,-23.9),PI/2,.012,THEME.sun)

func _archive() -> void:
	_wall("z",20,-37,-17,0,L1,"slate",[[-36.2,-30.4,0,4.9,"archive"],[-24.4,-19.2,0,4.4,"archive"]])
	_wall("z",20,-37,-20.8,L1,ROOF,"slate",[[-36.2,-30.4,L1,10.9,"archive"],[-27.2,-22.8,7.0,10.4,"archive"]])
	_wall("x",-15,21.4,42,0,L1,"slate",[[25,30,0,4.4,"archive"],[35.2,41,0,4.9,"archive"]])
	_wall("x",-15,24.6,42,L1,ROOF,"slate",[[26.6,32.3,7.0,10.4,"archive"],[35.2,41,L1,10.9,"archive"]])
	_pier(20.7,-16,0,5.5,1.6,"slate")
	_slab(19.4,29.6,-37,-32,L1,"slate")
	_slab(38.4,42,-37,-32,L1,"slate")
	_slab(19.4,42,-32,-14.4,L1,"slate")
	_incline(Vector3(27.2,0,-34.6),Vector3(38.4,L1,-34.6),4.6,"slate")
	_rail("x",-31.87,29.7,38.3,L1)
	_rail("z",29.47,-36.9,-32.0,L1)
	# Lower stacks: a dividing wall and tall record towers break up every line through the room.
	_wall("x",-26.2,27.4,42,0,5.5,"slate",[[32.4,36.6,0,4.4,"archive"]])
	for stack: Array in [[23.8,-27.4,1.6,2.8,0,5.5],[31.2,-20.8,1.8,3.8,0,5.5],[37.8,-21.4,1.8,1.8,0,5.5],[24.2,-26.6,1.6,2.8,L1,ROOF]]:
		_pier(stack[0],stack[1],stack[4],stack[5],stack[2],"slate",stack[3])
		for h in [1.0,1.7,2.4,3.1]: _box(Vector3(stack[0],stack[4]+h,stack[1]),Vector3(stack[2]+.05,.045,stack[3]*.72),"archive")
	_cover(30.6,-29.6,0,Vector3(3.0,1.25,1.2),"slate")
	# Upper reading room.
	_wall("x",-24.3,27.2,42,L1,ROOF,"slate",[[29.1,33.1,L1,10.4,"archive"],[37.0,40.8,L1,10.4,"archive"]])
	_cover(29.4,-19.4,L1,Vector3(3.8,1.2,1.3),"slate")
	_cover(35.2,-28.2,L1,Vector3(1.4,1.2,3.0),"slate")
	_box(Vector3(29.4,7.26,-19.4),Vector3(3.2,.05,.7),"archive")
	# Roof with a long skylight.
	_slab(19.4,42.8,-37.8,-22.8,12.9,"slate")
	_slab(19.4,42.8,-19.8,-14.4,12.9,"slate")
	for x in [22.4,27.2,32.0,36.8]: _box(Vector3(x,12.6,-21.3),Vector3(.5,.6,3.3),"monolith")
	_dress("z",20,-28.9,-17,0,L1,-1,[[-24.4,-19.2]])
	_dress("z",20,-29.4,-20.8,L1,ROOF,-1,[[-27.2,-22.8]])
	_dress("x",-15,21.4,34.4,0,L1,1,[[25,30]])
	_dress("x",-15,24.6,34.4,L1,ROOF,1,[[26.6,32.3]])
	_dress("z",42.4,-31.8,-26.8,0,5.5,-1)
	_creep("z",19.36,-28.8,-17.6,ROOF,-1,2.2)
	_creep("x",-14.36,21.6,34.2,ROOF,1,1.8)
	_label("ARCHIVE",Vector3(19.30,5.28,-21.8),-PI/2,.012,THEME.archive)

func _cistern() -> void:
	_wall("z",20,17,37,0,L1,"wet",[[19.2,24.4,0,4.4,"water"],[30.4,36.2,0,4.9,"water"]])
	_wall("z",20,20.8,37,L1,ROOF,"wet",[[22.7,27.5,7.0,10.4,"water"],[30.4,36.2,L1,10.9,"water"]])
	_wall("x",15,21.4,42,0,L1,"wet",[[25,30,0,4.4,"water"],[35.2,41,0,4.9,"water"]])
	_wall("x",15,24.6,42,L1,ROOF,"wet",[[26.6,32.3,7.0,10.4,"water"],[35.2,41,L1,10.9,"water"]])
	_pier(20.7,16,0,5.5,1.6,"wet")
	# A gallery rings the pool on all four sides.
	_slab(19.4,42,14.4,21.6,L1,"wet")
	_slab(19.4,42,30.4,37,L1,"wet")
	_slab(19.4,26.4,21.6,30.4,L1,"wet")
	_slab(35.2,42,21.6,30.4,L1,"wet")
	_rail("x",21.47,26.6,35.0,L1)
	_rail("z",26.27,24.0,30.2,L1)
	for at: Array in [[25.8,21.0],[35.8,21.0],[25.8,31.0],[35.8,31.0]]: _pier(at[0],at[1],0,ROOF,1.2,"wet")
	_box(Vector3(30.8,.02,26),Vector3(8.8,.03,8.8),"pool")
	for s: int in [-1,1]:
		_box(Vector3(30.8,.03,26+s*4.55),Vector3(9.5,.06,.36),"bronze")
		_box(Vector3(30.8+s*4.55,.03,26),Vector3(.36,.06,8.8),"bronze")
	_cover(23.2,27.4,0,Vector3(1.4,1.25,3.0),"wet")
	_cover(39.2,24.2,0,Vector3(1.4,1.25,3.2),"wet")
	_cover(30.8,34.4,0,Vector3(3.6,1.25,1.3),"wet")
	_cover(31.0,34.0,L1,Vector3(3.6,1.2,1.1),"wet")
	_cover(39.0,27.8,L1,Vector3(1.1,1.2,2.8),"wet")
	_jet(Vector3(33.0,0,26),Vector3.RIGHT,"water")
	# The oculus lets the sky onto the pool.
	_slab(19.4,42.8,14.4,20.8,12.9,"wet")
	_slab(19.4,42.8,31.2,37.8,12.9,"wet")
	_slab(19.4,25.6,20.8,31.2,12.9,"wet")
	_slab(36,42.8,20.8,31.2,12.9,"wet")
	_dress("z",20,17,29.2,0,L1,-1,[[19.2,24.4]])
	_dress("z",20,20.8,29.2,L1,ROOF,-1,[[22.7,27.5]])
	_dress("x",15,21.4,34.4,0,L1,-1,[[25,30]])
	_dress("x",15,24.6,34.4,L1,ROOF,-1,[[26.6,32.3]])
	_creep("x",20.78,25.6,36,ROOF,1,2.2,.8)
	_creep("x",31.22,25.6,36,ROOF,-1,2.2,.8)
	_creep("z",25.58,21,31,ROOF,1,1.8,.7)
	_creep("z",19.36,17.6,28.8,ROOF,-1,2.0)
	_label("CISTERN",Vector3(19.30,5.28,21.8),-PI/2,.012,THEME.water)

func _rootworks() -> void:
	# Open to the sky: terraces around a garden, with a rainforest giant growing through the middle.
	_wall("x",15,-42,-21.4,0,L1,"mossy",[[-41.2,-35.4,0,4.9,"root"],[-31.8,-23.4,0,4.9,"root"]])
	_wall("z",-20,17,37,0,L1,"mossy",[[19.6,27.8,0,4.9,"root"],[30.4,36.2,0,4.9,"root"]])
	_pier(-20.7,16,0,5.5,1.6,"mossy")
	_slab(-42,-34.4,14.4,37,L1,"mossy")
	_slab(-34.4,-19.4,29.6,37,L1,"mossy")
	_slab(-34.4,-19.4,14.4,20,L1,"mossy")
	for at: Array in [[-35,19.4],[-35,30.2],[-26.6,30.2]]: _pier(at[0],at[1],0,5.5,1.1,"mossy")
	_incline(Vector3(-23,0,18.4),Vector3(-23,L1,29.6),4.4,"mossy")
	_rail("x",14.6,-34.0,-26.0,L1)
	_rail("x",19.87,-34.2,-27.8,L1)
	_cover(-38.2,26.2,L1,Vector3(1.4,1.2,3.0),"mossy")
	_cover(-28.0,34.0,L1,Vector3(3.2,1.2,1.0),"mossy")
	_cover(-37.8,22.6,0,Vector3(1.8,1.3,2.8),"mossy",.4)
	_cover(-29.4,33.8,0,Vector3(3.2,1.3,1.2),"mossy",-.2)
	# The tree. Its trunk is solid, and a shelf of old stonework caught in it holds the rocket launcher.
	var trunk := CollisionShape3D.new()
	trunk.shape = Look.prism_shape(1.65,22,8)
	trunk.position = TREE+Vector3.UP*11
	_static_body.add_child(trunk)
	_cylinder(TREE+Vector3.UP*7.55,3.6,.5,"mossy",true)
	_cylinder(TREE+Vector3.UP*7.56,3.65,.12,"bronze",false)
	_creep("x",15.44,-34.2,-21,5.95,1,.9)
	_creep("x",29.56,-34.2,-25.4,5.5,-1,1.4,.9)
	_creep("z",-34.36,20,29.4,5.5,1,1.4,.9)
	_dress("x",15,-34.4,-21.4,0,L1,-1,[[-31.8,-23.4]])
	_dress("z",-20,17,29.2,0,L1,1,[[19.6,27.8]])
	_label("ROOTWORKS",Vector3(-19.30,5.50,23.7),PI/2,.011,THEME.root)

func _processional() -> void:
	var yard_doors := [[-15.8,-10.6,0,4.4,"heart"],[-3.0,3.0,0,4.9,"heart"],[10.6,15.8,0,4.4,"heart"]]
	var upper := [[-16.4,-10.2,7.0,10.8,"heart"],[-3.8,3.8,L1,11.2,"heart"],[10.2,16.4,7.0,10.8,"heart"]]
	_wall("x",-29.5,-20,20,0,L1,"stone",yard_doors)
	_wall("x",-29.5,-20,20,L1,ROOF,"stone",upper)
	# The middle is a nave, open from floor to roof, with the upper way narrowing to a gallery beside it.
	_slab(-20,-7,-37,-28.9,L1,"floor")
	_slab(7,20,-37,-28.9,L1,"floor")
	_slab(-7,7,-33.6,-28.9,L1,"floor")
	_rail("x",-33.47,-6.9,6.9,L1)
	for s: int in [-1,1]: _rail("z",s*7.13,-36.9,-33.5,L1)
	_slab(-20,20,-37.8,-28.9,12.9,"stone")
	# Staggered piers stop anyone from holding the whole 40 metres from one end.
	_pier(-9.4,-35.2,0,5.5,1.6,"stone",3.4)
	_pier(9.4,-31.5,0,5.5,1.6,"stone",3.0)
	_pier(-9.4,-31.5,L1,ROOF,1.6,"stone",3.0)
	_pier(9.4,-35.2,L1,ROOF,1.6,"stone",3.4)
	_cover(0,-34.0,0,Vector3(3.6,1.25,1.3),"stone")
	for x in [-18.0,-13.2,13.2,18.0]:
		_box(Vector3(x,5.30,-33.45),Vector3(.7,.42,7.1),"monolith")
	for x in [-18.0,-13.2,-7.1,0.0,7.1,13.2,18.0]:
		_box(Vector3(x,12.12,-33.45),Vector3(.7,.60,7.1),"monolith")
		for s: int in [-1,1]: _box(Vector3(x,11.45,-33.45+s*3.1),Vector3(.62,.42,1.9),"monolith",false,Vector3(-s*.75,0,0))
	for x in [-15.6,15.6]: _box(Vector3(x,5.46,-33.45),Vector3(2.6,.06,.2),"heart")
	for x in [-15.6,-3.6,3.6,15.6]: _box(Vector3(x,12.36,-33.45),Vector3(2.6,.06,.2),"heart")
	# A balcony, then one stepping stone, for those who would rather jump than walk round.
	_slab(-4.2,4.2,-28.9,-26.4,L1,"stone",.5)
	for s: int in [-1,1]: _box(Vector3(s*2.6,4.9,-27.6),Vector3(1.0,.9,2.6),"monolith",false,Vector3(.55,0,0))
	_stone(0,-18.2,4.4,"pale")
	_dress("x",-29.5,-19.4,19.4,0,L1,1,yard_doors)
	_dress("x",-29.5,-19.4,19.4,L1,ROOF,1,upper)
	_dress("x",-37.4,-19.4,-7.6,0,5.5,1)
	_dress("x",-37.4,7.6,19.4,0,5.5,1)
	_creep("x",-28.86,-19.4,19.4,ROOF,1,2.1,.75)
	_creep("x",-26.38,-4.1,4.1,5.5,1,.8,.8)

func _conduit() -> void:
	var doors := [[-11.6,-6.4,0,4.4,"archive"],[5.8,11.0,0,4.4,"water"]]
	_wall("z",34.5,-14.6,14.6,0,L1,"slate",doors)
	_slab(33.9,42,-14.4,14.4,L1,"slate")
	_pier(38.4,-1,0,5.5,1.9,"slate",3.8)
	for z in [-12.6,-4.8,4.8,12.6]:
		_box(Vector3(38.45,5.28,z),Vector3(7.1,.44,.7),"monolith")
		# Ribs of a vanished roof arch over the walkway.
		_box(Vector3(42.2,10.2,z),Vector3(1.0,6.4,1.1),"monolith",false,Vector3(0,0,.12))
		_box(Vector3(39.4,13.4,z),Vector3(5.8,.85,1.0),"monolith",false,Vector3(0,0,-.16))
	for z in [-8.7,0.0,8.7]: _box(Vector3(41.95,3.6,z),Vector3(.06,.14,4.4),"archive")
	_rail("z",34.05,-14.2,-3.1,L1)
	_rail("z",34.05,3.1,14.2,L1)
	_cover(39.8,-6.8,L1,Vector3(2.8,1.25,1.3),"slate")
	_cover(36.4,6.0,L1,Vector3(2.6,1.25,1.3),"slate")
	# From the balcony, two pillars lead across the yard to the Heart.
	_slab(31.4,33.9,-3.2,3.2,L1,"slate",.5)
	_stone(24.9,0,4.0,"slate")
	_stone(16.45,0,4.0,"slate")
	_dress("z",34.5,-14.6,14.6,0,L1,-1,doors)
	_dress("z",42.4,-14.6,14.6,0,5.5,-1)
	_creep("z",33.86,-14,14,5.95,-1,1.4,.6)

func _sluice() -> void:
	var yard_doors := [[-15.8,-10.6,0,4.4,"root"],[-3.0,3.0,0,4.9,"water"],[10.6,15.8,0,4.4,"water"]]
	var upper := [[-16.6,-10.0,7.0,10.8,"root"],[-4.4,4.4,L1,11.2,"heart"],[10.0,16.6,7.0,10.8,"water"]]
	_wall("x",29.5,-20,20,0,L1,"stone",yard_doors)
	_wall("x",29.5,-20,20,L1,ROOF,"stone",upper)
	# The upper gallery collapsed in the middle: jump the gap or drop into the channel.
	_slab(-20,-3.0,28.9,37,L1,"floor")
	_slab(3.0,20,28.9,37,L1,"floor")
	_slab(-20,-6.4,28.9,37.8,12.9,"stone")
	_slab(7.0,20,28.9,37.8,12.9,"stone")
	_box(Vector3(-3.5,5.45,32.6),Vector3(2.2,.6,5.2),"monolith",false,Vector3(0,.2,-.30))
	_box(Vector3(3.6,5.45,33.8),Vector3(2.2,.6,4.4),"monolith",false,Vector3(0,-.2,.32))
	_pier(-9.4,31.5,0,5.5,1.6,"stone",3.0)
	_pier(9.4,35.2,0,5.5,1.6,"stone",3.4)
	_pier(-9.6,35.2,L1,ROOF,1.6,"stone",3.4)
	_pier(9.6,31.5,L1,ROOF,1.6,"stone",3.0)
	_box(Vector3(0,.012,33.4),Vector3(39.4,.02,2.0),"pool")
	for z in [32.3,34.5]: _box(Vector3(0,.02,z),Vector3(39.4,.05,.24),"bronze")
	for x in [-18.0,-13.2,13.2,18.0]:
		_box(Vector3(x,5.30,33.45),Vector3(.7,.42,7.1),"monolith")
		_box(Vector3(x,12.12,33.45),Vector3(.7,.60,7.1),"monolith")
		for s: int in [-1,1]: _box(Vector3(x,11.45,33.45+s*3.1),Vector3(.62,.42,1.9),"monolith",false,Vector3(-s*.75,0,0))
	for x in [-15.6,15.6]:
		_box(Vector3(x,5.46,33.45),Vector3(2.6,.06,.2),"water")
		_box(Vector3(x,12.36,33.45),Vector3(2.6,.06,.2),"water")
	_dress("x",29.5,-19.4,19.4,0,L1,-1,yard_doors)
	_dress("x",29.5,-19.4,19.4,L1,ROOF,-1,upper)
	_dress("x",37.4,-19.4,19.4,0,5.5,-1)
	_creep("x",28.86,-19.4,19.4,ROOF,-1,2.1,.8)

func _rootway() -> void:
	var arches := [[-12.8,-7.6,0,4.7,"root"],[-2.6,2.6,0,4.7,"root"],[7.6,12.8,0,4.7,"root"]]
	var upper := [[-12.0,-6.0,7.0,10.8,"root"],[-2.6,2.6,L1,11.0,"root"],[6.0,12.0,7.0,10.8,"root"]]
	_wall("z",-34.5,-14.6,14.6,0,L1,"mossy",arches)
	_wall("z",-34.5,-14.6,14.6,L1,ROOF,"mossy",upper)
	_slab(-42,-33.9,-14.4,14.4,L1,"mossy")
	_slab(-33.9,-31.6,-3.2,3.2,L1,"mossy",.5)
	_slab(-42.8,-33.9,-14.4,-3.6,12.9,"mossy")
	_slab(-42.8,-33.9,2.4,15.2,12.9,"mossy")
	_pier(-38.0,-.5,L1,ROOF,1.9,"mossy",3.4)
	_pier(-39.8,2.4,0,5.5,2.6,"mossy",1.6)
	_cover(-36.6,-4.4,0,Vector3(2.2,1.25,1.4),"mossy")
	for z in [-12.6,-5.2,5.2,12.6]:
		_box(Vector3(-38.45,5.28,z),Vector3(7.1,.44,.7),"monolith")
		_box(Vector3(-38.45,12.12,z),Vector3(7.1,.60,.7),"monolith")
		for s: int in [-1,1]: _box(Vector3(-38.45+s*3.1,11.45,z),Vector3(1.9,.42,.62),"monolith",false,Vector3(0,0,s*.75))
	_dress("z",-34.5,-14.6,14.6,0,L1,1,arches)
	_dress("z",-34.5,-14.6,14.6,L1,ROOF,1,upper)
	_dress("z",-42.4,-14.6,14.6,0,5.5,1)
	_creep("z",-33.86,-14.4,14.4,ROOF,1,2.3,.85)

## A free-standing pillar with a walkable top at the height of the upper floor.
func _stone(x: float, z: float, width: float, surface: String) -> void:
	_pier(x,z,0,L1,width,"monolith")
	_box(Vector3(x,L1-.05,z),Vector3(width-.5,.12,width-.5),surface)

func _heart() -> void:
	_cylinder(Vector3(0,5.6,0),10.0,.8,"floor",true)
	_cylinder(Vector3(0,5.80,0),10.08,.22,"bronze",false)
	_cylinder(Vector3(0,5.16,0),8.8,.12,"monolith",false)
	for ring: Array in [[7.2,.012,"bronze"],[7.0,.018,"floor"],[2.8,.024,"bronze"],[2.6,.03,"monolith"]]:
		_cylinder(Vector3(0,L1+ring[1]-.02,0),ring[0],.04,ring[2],false)
	for i in 12:
		var spoke := Vector3(sin(TAU*i/12),0,cos(TAU*i/12))
		_box(spoke*4.9+Vector3.UP*(L1+.012),Vector3(.14,.024,4.1),"heart" if i%3 == 0 else "bronze",false,Vector3(0,TAU*i/12,0))
	# The chamber underneath: four thick walls under the bridges, open on the other four sides.
	for i in 4:
		var a := PI/4+i*PI/2
		var out := Vector3(sin(a),0,cos(a))
		_box(out*7.8+Vector3.UP*2.6,Vector3(5.4,5.2,1.6),"monolith",true,Vector3(0,a,0))
		_box(out*6.96+Vector3.UP*2.9,Vector3(2.6,.12,.06),"heart",false,Vector3(0,a,0))
		_box(out*7.8+Vector3.UP*.24,Vector3(5.7,.48,1.9),"stone",false,Vector3(0,a,0))
		_box(out*8.68+Vector3.UP*3.2,Vector3(1.6,3.8,.4),"bronze",false,Vector3(0,a,0))
	# Two shields give the crossing some cover without closing it off.
	for s: int in [-1,1]:
		_cover(s*5.0,s*-2.7,L1,Vector3(3.6,1.2,1.0),"monolith",s*.35+.5)
	_incline(Vector3(0,0,21.4),Vector3(0,L1,10.02),5.0,"stone")
	_bridge(-1,-1,4.6,"pale",0,0)
	_bridge(1,-1,4.0,"slate",0,0)
	_bridge(1,1,4.2,"wet",.38,.70)
	_bridge(-1,1,3.4,"",0,0)
	# Four carved shards hang over the disc, far out of reach.
	for i in 4:
		var a := i*PI/2+.3
		var out := Vector3(sin(a),0,cos(a))
		var lean := Basis(Vector3.UP,a)*Basis(Vector3.RIGHT,.20)
		_box(out*3.9+Vector3.UP*22.5,Vector3(2.9,14.0,1.4),"monolith",false,lean.get_euler())
		_box(out*3.15+Vector3.UP*21.4,Vector3(.24,10.2,1.4),"heart",false,lean.get_euler())
	_cylinder(Vector3(0,20.0,0),.62,5.4,"gate",false)

## From a corner terrace to the disc. `from`..`to` is a missing stretch, as a fraction of the span.
func _bridge(sx: int, sz: int, width: float, surface: String, from: float, to: float) -> void:
	var start := _on_bridge(sx,sz,0)
	var finish := _on_bridge(sx,sz,1)
	var direction := Vector3(start.x,0,start.z).normalized()
	var yaw := atan2(direction.x,direction.z)
	var side := Vector3(direction.z,0,-direction.x)
	var spans := [[0.0,1.0]] if to <= from else [[0.0,from],[to,1.0]]
	for span: Array in spans:
		var a := start.lerp(finish,span[0])
		var b := start.lerp(finish,span[1])
		var length := a.distance_to(b)
		var mid := (a+b)*.5
		if surface.is_empty():
			# A fallen trunk, worn flat along the top.
			var shape := BoxShape3D.new()
			shape.size = Vector3(width,1.2,length)
			var collider := CollisionShape3D.new()
			collider.shape = shape
			collider.transform = Transform3D(Basis(Vector3.UP,yaw),mid-Vector3.UP*.62)
			_static_body.add_child(collider)
			_box(mid-Vector3.UP*.045,Vector3(width*.80,.05,length),"moss",false,Vector3(0,yaw,0))
			continue
		_box(mid-Vector3.UP*.265,Vector3(width,.50,length),surface,true,Vector3(0,yaw,0))
		_box(mid-Vector3.UP*.72,Vector3(width*.55,.46,length),"monolith",false,Vector3(0,yaw,0))
		for s: int in [-1,1]:
			_box(mid+side*s*(width*.5)-Vector3.UP*.17,Vector3(.14,.26,length+.02),"bronze",false,Vector3(0,yaw,0))
			if surface == "slate": _box(mid+side*s*(width*.5-.24)-Vector3.UP*.008,Vector3(.10,.02,length),"archive",false,Vector3(0,yaw,0))
	if surface in ["pale","slate"]:
		# One great pillar carries the middle of the span, and gives the ground below some cover.
		var foot := start.lerp(finish,.42)
		_box(Vector3(foot.x,2.7,foot.z),Vector3(2.0,5.4,1.6),"monolith",true,Vector3(0,yaw,0))
		_box(Vector3(foot.x,.25,foot.z),Vector3(2.4,.5,2.0),"stone",false,Vector3(0,yaw,0))
		_box(Vector3(foot.x,4.9,foot.z),Vector3(2.8,.5,2.2),"stone",false,Vector3(0,yaw,0))
	if surface == "pale":
		for step: Array in [[.22,-1],[.68,1]]:
			var at: Vector3 = start.lerp(finish,step[0])+side*(step[1]*(width*.5-.25))
			_box(at+Vector3.UP*.5,Vector3(.5,1.0,3.6),"pale",true,Vector3(0,yaw,0))

const BOULDERS := [[Vector3(-27.6,.5,10.4),2.0],[Vector3(-17.0,.45,-8.6),1.5],[Vector3(17.6,.45,-9.4),1.5],[Vector3(16.6,.5,8.4),1.7]]

func _yards() -> void:
	_cover(-12.0,-20.6,0,Vector3(4.2,1.3,1.3),"stone",.25)
	_cover(12.0,-22.2,0,Vector3(4.0,1.3,1.3),"stone",-.35)
	_cover(-7.2,-24.6,0,Vector3(1.6,2.8,3.0),"stone",.15)
	_cover(-10.8,21.6,0,Vector3(4.2,1.3,1.3),"mossy",-.3)
	_cover(10.4,19.6,0,Vector3(1.7,2.8,3.6),"stone",.3)
	_cover(7.4,25.6,0,Vector3(3.2,1.3,1.2),"stone",.1)
	_cover(28.4,-8.6,0,Vector3(1.4,1.3,4.2),"slate",.2)
	_cover(28.2,8.8,0,Vector3(4.2,1.3,1.3),"wet",.4)
	_cover(-28.6,-7.4,0,Vector3(1.6,2.8,3.8),"mossy",.3)
	_cover(-28.6,3.2,0,Vector3(1.3,1.3,3.6),"mossy",-.15)
	# A toppled obelisk makes a second, narrower way up from the west yard.
	_incline(Vector3(-21.4,0,1.2),Vector3(-10.03,L1,.4),2.8,"monolith",1.3)
	for spot: Array in BOULDERS:
		var ball := SphereShape3D.new()
		ball.radius = spot[1]*1.02
		var collider := CollisionShape3D.new()
		collider.shape = ball
		collider.position = spot[0]
		_static_body.add_child(collider)

func _monoliths() -> void:
	# Leaning blades crown the ruin and stand in the trees beyond it. All of it is scenery.
	for blade: Array in [[Vector3(-39.5,23.6,-34.4),Vector3(4.0,16,2.5),.10,.12],[Vector3(-31.2,21.8,-36.0),Vector3(2.8,12,2.2),.08,-.14],
			[Vector3(39.6,19.4,-34.6),Vector3(5.0,14,3.2),.10,-.16],[Vector3(40.3,18.6,34.6),Vector3(3.7,12.5,4.0),-.12,-.12]]:
		_box(blade[0],blade[1],"monolith",false,Vector3(blade[2],0,blade[3]))
		_box(blade[0]+Vector3.UP*.6,blade[1]*Vector3(.12,.82,1.06),"sun" if blade[0].x < 0 else "archive",false,Vector3(blade[2],0,blade[3]))
	for giant: Array in [[Vector3(-10,18,-62),Vector3(11,52,6),.12,.10],[Vector3(11,14,-67),Vector3(8,42,6),.05,-.18],
			[Vector3(-71,15,-3),Vector3(6,50,12),0.0,.14],[Vector3(13,12,69),Vector3(12,40,6),-.13,-.08],[Vector3(-47,18,-67),Vector3(8,50,8),.12,.10],
			[Vector3(73,21,-27),Vector3(6,56,11),0.0,-.12]]:
		_box(giant[0],giant[1],"monolith",false,Vector3(giant[2],0,giant[3]))
		_box(giant[0]+Vector3.UP*5,giant[1]*Vector3(.06,.62,1.03),"heart",false,Vector3(giant[2],0,giant[3]))
	# The cliff behind the waterfall.
	for block: Array in [[Vector3(68.5,8,26),Vector3(15,30,25),.10],[Vector3(65.5,5,8.5),Vector3(13,21,14),-.25],[Vector3(65.5,5,45),Vector3(13,22,15),.30],[Vector3(71.5,20,27),Vector3(14,12,34),-.05]]:
		_box(block[0],block[1],"rock",false,Vector3(0,block[2],0))

# ---- Gameplay --------------------------------------------------------------

func _jet(at: Vector3, heading: Vector3, tint: String) -> void:
	jets.append({"at": at, "heading": heading})
	lifts.append(at)
	_cylinder(at+Vector3.UP*.03,.78,.06,"bronze",false)
	_cylinder(at+Vector3.UP*.065,.60,.03,tint,false)
	if DisplayServer.get_name() != "headless":
		Look.beam(self,at+Vector3.UP*.05,.58,4.6,THEME[tint],.30)

func _arm() -> void:
	# Heavy weapons sit where taking them is a commitment; rifles are never far from a spawn.
	for item: Array in [
			["sniper",Vector3(-33,L2,-27.4),70],["rocket",TREE+Vector3(2.4,7.8,-1.5),120],["sword",Vector3(0,0,0),100],
			["camo",Vector3(39.4,L1,34.4),120],["shotgun",Vector3(39.8,0,-29.4),60],["shotgun",Vector3(-39.4,0,18.8),60],
			["br",Vector3(0,L1,-31.4),25],["br",Vector3(-31,L1,17.4),25],["br",Vector3(39.8,0,3.0),25],["br",Vector3(23.2,L1,18.4),25],["br",Vector3(-13.0,0,-32.0),25],
			["smg",Vector3(35.0,L1,-21.2),25],["smg",Vector3(-15.6,L1,31.4),25],["repeater",Vector3(23.4,0,34.2),35],
			["crystal",Vector3(-28.8,0,-23.2),40],["crystal",Vector3(13.4,L1,34.8),40],["pistol",Vector3(-39.8,L1,2.9),20],
			["frags",Vector3(24.9,L1,0),35],["frags",Vector3(0,L1,-18.2),35],["frags",Vector3(0,0,35.6),35],["frags",Vector3(-38.0,L1,-13.0),35],["frags",Vector3(39.4,L1,0),35]]:
		var at: Vector3 = item[1]
		var number := 0
		while pickup_nodes.has("%s_%d" % [item[0],number]): number += 1
		_stock("%s_%d" % [item[0],number],item[0],at+Vector3.UP*(.68 if item[0] != "sword" else .95),at.y,item[2])

func _wire_bots() -> void:
	patrol_points.assign([Vector3(-28.8,.1,-28),Vector3(-26,6.1,-26.6),Vector3(-32,12.1,-24),Vector3(0,.1,-31.6),Vector3(0,6.1,-31.2),
		Vector3(30.4,.1,-31.4),Vector3(32,6.1,-22),Vector3(38,.1,7),Vector3(38,6.1,2),Vector3(31,.1,18.2),Vector3(30.6,6.1,32.2),
		Vector3(0,.1,32),Vector3(-14.4,6.1,33.4),Vector3(14.4,6.1,33),Vector3(-28,.1,18.4),Vector3(-37.6,6.1,29.6),Vector3(-38,.1,-1.6),
		Vector3(-37.8,6.1,-5.4),Vector3(0,6.1,4.2),Vector3(0,.1,3.6),Vector3(-24,.1,-3.2),Vector3(24,.1,12.6),Vector3(0,.1,-23.4),
		Vector3(-14.4,.1,-33),Vector3(14.4,6.1,-33),Vector3(38.2,.1,-9),Vector3(-38,6.1,8),Vector3(14.4,.1,32)])
	for hop: Array in [
			[Vector3(0,L1,-26.7),Vector3(0,L1,-19.9),true],[Vector3(0,L1,-16.4),Vector3(0,L1,-9.7),true],
			[Vector3(31.7,L1,0),Vector3(26.4,L1,0),true],[Vector3(23.3,L1,0),Vector3(18.0,L1,0),true],[Vector3(14.8,L1,0),Vector3(9.6,L1,0),true],
			[Vector3(-3.3,L1,34.4),Vector3(3.3,L1,32.4),true],
			[_on_bridge(1,1,.355),_on_bridge(1,1,.73),true],
			[TREE+Vector3(0,L1,5.3),TREE+Vector3(0,7.8,2.8),false]]:
		_link(0,"jump",hop[0],hop[1],hop[2])
	_link(0,"lift",Vector3(-22.65,L1,-34.6),Vector3(-26.6,L2,-34.6),false)
	_link(0,"lift",Vector3(33.05,0,26),Vector3(36.8,L1,26),false)

func _on_bridge(sx: int, sz: int, t: float) -> Vector3:
	var start := Vector3(sx*20.8,0,sz*15.6)
	return start.lerp(start.normalized()*9.4,t)+Vector3.UP*L1

func transit_tick(players: Array, now: int) -> void:
	for p in players:
		if not p.alive or now < transit_locks.get(p.peer_id,0): continue
		for jet in jets:
			var pad: Vector3 = jet.at
			if Vector2(p.position.x-pad.x,p.position.z-pad.z).length() > .70 or absf(p.position.y-pad.y) > .26 or p.velocity.y > .1: continue
			transit_locks[p.peer_id] = now+1500
			p.launch_jet.rpc(pad+Vector3.UP*.04,jet.heading,p.travel_revision+1,CLIMB)
			gate_cue.rpc(pad,pad+Vector3.UP*L1)
			break

## Any corner can fall to either side, so spawns follow the fight rather than a fixed base:
## away from enemies, out of their sight, and near teammates.
func spawn_transform(team: int, slot: int) -> Transform3D:
	var best := -INF
	var chosen := spawns[posmod(slot,spawns.size())]
	var friends := []
	var enemies := []
	for actor in get_tree().get_nodes_in_group("arena_players"):
		if not actor.alive: continue
		if team >= 0 and team == actor.team: friends.append(actor)
		else: enemies.append(actor)
	var space := get_world_3d().direct_space_state
	for n in spawns.size():
		# Eleven shares no factor with twenty-eight, so this visits every spawn in a scattered order.
		var spot := spawns[posmod((n+slot)*11,spawns.size())]
		var score := -n*.02
		for enemy in enemies:
			var away: float = spot.origin.distance_to(enemy.global_position)
			score -= 26.0*pow(maxf(0.0,1.0-away/32.0),1.5)
			if space.intersect_ray(PhysicsRayQueryParameters3D.create(enemy.global_position+Vector3.UP*1.6,spot.origin+Vector3.UP*1.3,1)).is_empty(): score -= 24.0
			if away < 1.2: score -= 1000.0
		for friend in friends:
			var near: float = spot.origin.distance_to(friend.global_position)
			score += 5.0*maxf(0.0,1.0-near/34.0)
			if near < 1.2: score -= 1000.0
		# At the opening whistle teams form up on opposite sides: red in the west, blue in the east.
		if team >= 0 and friends.size()+enemies.size() < 16 and (spot.origin.x < 0) == (team == 0): score += 9.0
		if score > best:
			best = score
			chosen = spot
	return chosen

# ---- Light, air and green ---------------------------------------------------

func _sky() -> void:
	# Mid-morning after rain: warm shafts through wet air, deep green shade.
	var sun := Look.world(self,Vector3(-47,38,0),{"key": Color("#ffe2b0"),"key_energy": 2.5,"shafts": 2.2,
		"ambient": Color("#93a68c"),"ambient_energy": .95,"fog": Color("#86a39a"),"fog_density": .0024,"fog_sun": .10,"air": .0055,"air_tint": Color("#dfeee0"),
		"saturation": 1.03,
		"sky": {"cover": .55,"ring": .0,"brightness": .95,"zenith": Color("#4f86a8"),"horizon": Color("#c3d4c0"),
			"cloud_dark": Color("#8a9a94"),"cloud_light": Color("#fff4dc"),"sun_tint": Color("#ffe9c0")}})
	# Tall trees stretch the shadow range, which needs a little more bias, and a harder sun keeps their distant edges clean.
	sun.light_angular_distance = .12
	sun.directional_shadow_max_distance = 125
	sun.shadow_bias = .11
	sun.shadow_normal_bias = 3.2

func _finish_atmosphere() -> void:
	if DisplayServer.get_name() == "headless": return
	Jungle.surround(self,HALF,[Vector3(63,26,21),Vector3(-10,-62,9),Vector3(11,-67,8),Vector3(-71,-3,9),Vector3(13,69,9),Vector3(-47,-67,8),Vector3(73,-27,9),Vector3(50,26,10)])
	Jungle.waterfall(self,Vector3(60.6,22.4,26),-PI/2-.05,Vector2(11.5,25.5))
	for v in 2: Jungle.spread(self,Jungle.curtain(v),Jungle.leaf(),_creepers[v],"Creepers%d" % v,false)
	_great_tree()
	_boulders()
	get_tree().physics_frame.connect(_plant,CONNECT_ONE_SHOT)
	Look.motes(self,Vector3(0,7,0),Vector3(42,7,37),340,Color(.95,1,.70,.50))
	Look.motes(self,TREE+Vector3.UP*4,Vector3(9,4,9),60,Color(.75,1,.35,.95),.05,.05)
	for lamp: Array in [
			[Vector3(-27,4.4,-27),"sun",14.0,3.4],[Vector3(-37.4,4.6,-24),"sun",13.0,2.6],[Vector3(-27,10.4,-26),"sun",14.0,2.8],[Vector3(-35,16.6,-29),"sun",15.0,2.8],
			[Vector3(34.4,4.4,-20.6),"archive",14.0,4.6],[Vector3(26.4,4.4,-30.4),"archive",13.0,4.0],[Vector3(34.4,11.4,-29.6),"archive",14.0,4.0],[Vector3(30.4,11.4,-18.4),"archive",12.0,2.8],
			[Vector3(30.8,2.0,26),"water",15.0,4.2],[Vector3(38.8,11.0,26),"water",12.0,2.6],[Vector3(24,4.2,33.6),"water",11.0,2.6],
			[Vector3(-14.6,4.6,-33.4),"heart",12.0,2.6],[Vector3(0,7.6,-34.6),"heart",15.0,2.8],[Vector3(14.6,4.6,-33.4),"heart",12.0,2.6],
			[Vector3(-14.6,4.6,33.4),"water",12.0,2.9],[Vector3(14.6,4.6,33.4),"water",12.0,2.9],
			[Vector3(38.4,4.6,-8.7),"archive",12.0,3.4],[Vector3(38.4,4.6,8.7),"water",12.0,3.0],
			[Vector3(-38.4,4.6,-8.6),"root",12.0,2.2],[Vector3(-38.4,4.6,8.6),"root",12.0,2.2],
			[Vector3(0,4.0,0),"heart",13.0,4.6],[Vector3(0,16.5,0),"heart",20.0,2.8]]:
		_light(lamp[0],THEME[lamp[1]].lerp(Color.WHITE,.42),lamp[2],lamp[3])
	_probe(Vector3(0,10,0),Vector3(88,26,78))
	for jet in jets: Look.glow_pool(self,jet.at+Vector3.UP*.10,1.4,Look.ENERGY,.30,1.0)
	for key: String in pickup_nodes:
		var anchor: Node3D = pickup_nodes[key]
		var kind: String = anchor.get_meta("weapon")
		var heavy := kind in ["sniper","rocket","sword","camo"]
		var ground := anchor.position-Vector3.UP*(.95 if kind == "sword" else .68)
		Look.glow_pool(self,ground+Vector3.UP*.06,1.15 if heavy else .85,Look.ENERGY,.34 if heavy else .18,1.0)
		if heavy: Look.beam(anchor,Vector3.DOWN*.60,.50,2.4,Look.ENERGY,.14)

func _great_tree() -> void:
	var parts := Jungle.tree(1,36.0,1.72)
	for i in 2:
		var part := MeshInstance3D.new()
		part.mesh = parts[i]
		part.material_override = Jungle.bark() if i == 0 else Jungle.leaf()
		part.position = TREE
		add_child(part)
	# Roots sprawl over the garden, and one old limb became the south-west bridge.
	var wood := Jungle.Growth.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	for i in 9:
		var a := TAU*i/9.0+rng.randf_range(-.25,.25)
		var out := Vector3(sin(a),0,cos(a))
		var bend := out.cross(Vector3.UP)*rng.randf_range(-.8,.8)
		var base := TREE
		var reach := rng.randf_range(3.6,5.2)
		wood.limb([base+out*1.2+Vector3.UP*1.3,base+out*2.2+Vector3.UP*.42,base+out*reach*.75+bend*.5+Vector3.UP*.08,base+out*reach+bend-Vector3.UP*.12],[.50,.38,.25,.10],8)
	var start := _on_bridge(-1,1,-.10)
	var finish := _on_bridge(-1,1,1.03)
	var path := []
	var thick := []
	for i in 9:
		var t := i/8.0
		path.append(start.lerp(finish,t)+Vector3(0,-1.70+.05*sin(t*9),0))
		thick.append(1.72-.08*sin(t*11))
	wood.limb(path,thick,16)
	var log_mesh := MeshInstance3D.new()
	log_mesh.mesh = wood.mesh(true)
	log_mesh.material_override = Jungle.bark()
	add_child(log_mesh)

func _boulders() -> void:
	var stone := Look.unboxed(_materials["rock"])
	for spot: Array in BOULDERS:
		var boulder := MeshInstance3D.new()
		boulder.mesh = Jungle.rock(int(spot[1]*100))
		boulder.material_override = stone
		boulder.position = spot[0]
		boulder.scale = Vector3.ONE*spot[1]*1.12
		add_child(boulder)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var spots := []
	for i in 34:
		var a := rng.randf()*TAU
		var size := rng.randf_range(1.0,4.0)
		spots.append(Transform3D(Basis.from_euler(Vector3(rng.randf(),rng.randf()*TAU,rng.randf())).scaled(Vector3(size,size*.7,size)),Vector3(57.0+sin(a)*8.0,-.6,26+cos(a)*12)))
	# Crags break up the cliff face on both sides of the falls and along its crest.
	for crag: Array in [[60.4,3.0,14.5,6.9,9.8],[61.0,11.4,15.8,5.4,6.3],[59.8,1.5,5.2,6.3,7.5],[60.4,3.9,37.8,6.6,9.6],[61.3,12.0,36.2,5.1,6.6],
			[60.1,2.4,47.4,7.2,8.4],[63.4,21.6,16.1,5.1,4.8],[63.7,22.2,35.9,5.4,5.1],[67.0,25.5,26.0,9.0,4.5],[60.2,14.4,45.2,4.8,3.9],
			[60.1,13.8,7.7,5.1,4.2]]:
		spots.append(Transform3D(Basis(Vector3.UP,crag[2]*2.3).scaled(Vector3(crag[3],crag[4],crag[3])),Vector3(crag[0],crag[1],crag[2])))
	Jungle.spread(self,Jungle.rock(9),stone,spots,"FallRocks",false)

## Ferns and creepers take root along the foot of walls, away from the middle of any path.
## They stay below knee height: scenery must never hide a crouching player.
func _plant() -> void:
	if not is_inside_tree(): return
	var space := get_world_3d().direct_space_state
	var rng := RandomNumberGenerator.new()
	rng.seed = 88
	var spots := [[],[]]
	var tries := 0
	while spots[0].size()+spots[1].size() < 1000 and tries < 26000:
		tries += 1
		var layer: float = [5.2,11.2][rng.randi()%2]
		var at := Vector3(rng.randf_range(-42,42),layer,rng.randf_range(-37,37))
		# The Archive stays dry and dead.
		if at.x > 20 and at.z < -15 and rng.randf() < .9: continue
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at,at+Vector3.DOWN*5.6,1))
		if hit.is_empty() or hit.normal.y < .95: continue
		var ground: Vector3 = hit.position
		var near := false
		for d: Vector3 in [Vector3.RIGHT,Vector3.LEFT,Vector3.FORWARD,Vector3.BACK]:
			if not space.intersect_ray(PhysicsRayQueryParameters3D.create(ground+Vector3.UP*.2,ground+Vector3.UP*.2+d*.55,1)).is_empty(): near = true
		if not near: continue
		var size := rng.randf_range(.30,.52)
		spots[rng.randi()%2].append(Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3(size,size*.8,size)),ground-Vector3.UP*.02))
	for v in 2: Jungle.spread(self,Jungle.fern(v+2),Jungle.leaf(),spots[v],"Ferns%d" % v,false)
