extends "res://station_kit.gd"
## The Arena: a dueling ground on a sea platform, for one on one, two on two and up to ten players on their own.
##
## East is built below and mirrored for the west, so both teams have the same run to everything. North and south differ:
##   the Core       a round deck three metres up in the middle, under a reactor hung from four pylons. Rockets.
##   the Overlook   the high gallery in the north, open to the whole court. Sniper rifle above, shotgun in the hall below.
##   the Forge      a roofed foundry in the south around a pit three metres down. Sword.
##   the bases      two floors each, with the flag on the lower one under an opening in the upper
## Floors stand at -3, 0, 3 and 6 metres. North is negative Z.

const LOW := -3.0
const MID := 3.0
## Half the inside of the platform, and the top of its walls.
const WIDE := 40.0
const DEEP := 30.0
const TOP := 11.5
const FORGE_TOP := 9.5
const RED := Color("#ff5a38")
const AZURE := Color("#3f9dff")
const EMBER := Color("#ff9a3c")
const SKYLINE := Color("#dcecff")

## Where pilots appear on the east side, and the point they face.
const STARTS := [
	[Vector3(37.6,0,-10),Vector3(36,0,-4)], [Vector3(38,6,12.4),Vector3(37,6,5)],
	[Vector3(24,0,-28.4),Vector3(24,0,-18)], [Vector3(37.6,0,28),Vector3(30,0,25)],
	[Vector3(38,6,-11.6),Vector3(37,6,-5)], [Vector3(17.4,0,28.4),Vector3(16.8,0,21)],
	[Vector3(31,0,-22.6),Vector3(31.4,0,-15)],
	[Vector3(38.4,3,-28.6),Vector3(33,3,-27.2)], [Vector3(37.6,0,10.4),Vector3(36,0,4)],
	[Vector3(23.8,6,-28.6),Vector3(23.8,6,-18)], [Vector3(22.6,0,28.4),Vector3(30,0,22.6)],
	[Vector3(9,0,-28.4),Vector3(14.5,0,-20)]]

var hoops: Array[Node3D] = []

static func armory() -> Array:
	var items := [["rocket",Vector3(0,MID,-3.7),60],["sniper",Vector3(0,L1,-27),60],["sword",Vector3(0,LOW,28),75],["shotgun",Vector3(0,0,-26.4),45]]
	for item: Array in [["br",Vector3(29.8,L1,1.6),25],["smg",Vector3(24.2,0,21.8),25],["crystal",Vector3(36.8,MID,-26.4),40],
			["repeater",Vector3(17,0,21.6),35],["frags",Vector3(24,0,-12),30],["frags",Vector3(38.7,0,0),30],["stickies",Vector3(17,MID,17.6),40]]:
		for side: int in [-1,1]: items.append([item[0],item[1]*Vector3(side,1,1),item[2]])
	return spots_of(items)

func _build() -> void:
	_static_body.name = "Platform"
	add_child(_static_body)
	_materials = {
		# Floors are mid grey, walls pale, cover and trim dark: armour stays readable against all three.
		"deck": _paint("#7b8389",5,{"alt": Color("#697279"),"rough": .60,"wetness": .16}),
		"shell": _paint("#d3d5cf",4,{"alt": Color("#bfc4c1")}),
		"stone": _paint("#d3d5cf",4,{"alt": Color("#bfc4c1")}),
		"monolith": _paint("#2b343d",3,{"alt": Color("#232b33"),"metal": .55,"rough": .46}),
		"bronze": _paint("#c79a50",0,{"metal": .85,"rough": .34,"bevel": .015}),
		"hull": _paint("#8c949b",4,{"scale": 5.0,"bevel": .4}),
		"red_paint": _paint("#b3402a",4,{"alt": Color("#98351f")}),
		"azure_paint": _paint("#2f6cb3",4,{"alt": Color("#275a96")}),
		"forge": _paint("#5a4f49",4,{"alt": Color("#493f3b"),"rough": .62}),
		"forge_floor": _paint("#5e5a58",5,{"alt": Color("#4a4543"),"rough": .58}),
		"lamp": Look.glow(Color("#f3f7ff"),2.0),
		"gate": Look.glow(Look.ENERGY,2.0),
		"amber": Look.glow(EMBER,1.8),
		"red": Look.glow(RED,1.6),
		"azure": Look.glow(AZURE,1.9),
	}
	var water := ShaderMaterial.new()
	water.shader = preload("res://shrines/water.gdshader")
	water.set_shader_parameter("detail_normal",Look.DETAIL_NORMAL)
	_materials.water = water
	for key: String in _materials:
		_batches[key] = []
		_batches[key+"_detail"] = []
	_core()
	_overlook()
	_forge()
	for side: int in [-1,1]:
		_side = side
		var ink := "red" if side < 0 else "azure"
		_court(ink)
		_pylons(ink)
		_base(ink)
		_stairwell(ink)
		_terrace(ink)
		_foundry_side(ink)
		_gallery_side(ink)
		_shell_side(ink)
		_outfit()
	_side = 1
	_shell()
	flag_homes = [Vector3(-35,0,0),Vector3(35,0,0)]
	skull_home = Vector3(0,MID,0)
	skull_place = "Back on the Core"
	hills = [[Vector3(0,MID,0),4.8,"The Core"],[Vector3(0,L1,-22.4),4.6,"The Overlook"],[Vector3(0,LOW,25.4),4.2,"The Forge"],
		[Vector3(-19.6,0,.6),4.0,"West court"],[Vector3(19.6,0,.6),4.0,"East court"]]
	_arms(armory())
	for spot: Dictionary in armory(): patrol_points.append(spot.at)
	for at: Vector3 in [skull_home,Vector3(0,MID,16.5),Vector3(0,L1,-17),Vector3(0,0,9),Vector3(0,0,-10)]: patrol_points.append(at)
	_finish_walls()
	if DisplayServer.get_name() != "headless":
		_sky()
		_lights()
		_scenery()
		_reactor()
		_melt()
		_glow_items()
	_flush_geometry()

func _paint(tint: String, pattern: int, opts := {}) -> Material:
	var all := {"moss_amount": 0.0,"rough": .56,"metal": .18,"bevel": .05,"stains": .28,"carve": .5}
	all.merge(opts,true)
	return Look.surface(Color(tint),pattern,all)

# ---- Building blocks ---------------------------------------------------------

## A floor with a dark fascia under it and a light line along the edges named in `open`: "n", "s", "e" and "w".
func _floor(x0: float, x1: float, z0: float, z1: float, top: float, stripe := "", open := "", surface := "deck") -> void:
	_slab(x0,x1,z0,z1,top,surface)
	for edge in open:
		var along_x := edge in "ns"
		var at: float = {"n": z0,"s": z1,"w": x0,"e": x1}[edge]
		var out := -1.0 if edge in "nw" else 1.0
		var a := x0 if along_x else z0
		var b := x1 if along_x else z1
		var axis := "x" if along_x else "z"
		_place(axis,at+out*.02,(a+b)*.5,top-.29,Vector3(b-a,.46,.16),"monolith")
		_place(axis,at+out*.06,(a+b)*.5,top-.22,Vector3(b-a-.5,.07,.12),stripe)

## A solid ramp whose walking surface is an `_incline`. It is filled down to `base`, and runs along x or z.
func _ramp(foot: Vector3, lip: Vector3, width: float, base: float, surface := "deck", fill := "monolith") -> void:
	_incline(foot,lip,width,surface,.2)
	var across := (lip-foot).cross(Vector3.UP).normalized()*width*.5
	var sink := Vector3.DOWN*.06
	var corners := []
	for s: int in [-1,1]:
		for p: Vector3 in [foot+sink,lip+sink,Vector3(lip.x,base,lip.z),Vector3(foot.x,base,foot.z)]: corners.append(_at(p+across*s*.998))
	var solid := ConvexPolygonShape3D.new()
	solid.points = PackedVector3Array(corners)
	var collider := CollisionShape3D.new()
	collider.shape = solid
	_static_body.add_child(collider)
	if DisplayServer.get_name() == "headless": return
	var middle: Vector3 = corners.reduce(func(sum,p): return sum+p,Vector3.ZERO)/8.0
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	for face: Array in [[0,1,2,3],[4,5,6,7],[1,2,6,5],[0,3,7,4]]:
		var p := face.map(func(i): return corners[i])
		for tri: Array in [[p[0],p[1],p[2]],[p[0],p[2],p[3]]]:
			var normal: Vector3 = (tri[2]-tri[0]).cross(tri[1]-tri[0]).normalized()
			if normal == Vector3.ZERO: continue
			if normal.dot(tri[0]-middle) < 0:
				normal = -normal
				tri = [tri[0],tri[2],tri[1]]
			for corner: Vector3 in tri:
				mesh.set_normal(normal)
				mesh.add_vertex(corner)
	var body := MeshInstance3D.new()
	body.mesh = mesh.commit()
	body.material_override = _solid_material(fill)
	add_child(body)

## A lift, with the bot link that goes with it. It lands about 3.4 metres along `heading`, one floor up.
func _lift(at: Vector3, heading: Vector3, tint: Color) -> void:
	_jet(at,heading,tint)
	_link("lift",at,at+Vector3.UP*L1+heading*3.4,false)

## A rail along a floor's edge: solid below, with a lit cap.
func _guard(axis: String, at: float, a: float, b: float, y: float) -> void:
	var from := Vector3(a,y,at) if axis == "x" else Vector3(at,y,a)
	var to := Vector3(b,y,at) if axis == "x" else Vector3(at,y,b)
	_parapet(from,to,"shell",.95)

## A ceiling light and the lamp that goes with it.
func _fitting(at: Vector3, size: Vector3, tint := SKYLINE, reach := 11.0, energy := 2.0) -> void:
	_strip(at,size)
	_light(at-Vector3.UP*.7,tint,reach,energy)

# ---- The middle --------------------------------------------------------------

func _core() -> void:
	_cylinder(Vector3(0,1.5,0),6.0,3.0,"monolith",true)
	_cylinder(Vector3(0,2.86,0),6.12,.24,"shell",false)
	_cylinder(Vector3(0,2.55,0),6.06,.10,"gate",false)
	_cylinder(Vector3(0,.35,0),6.10,.5,"shell",false)
	for ring: Array in [[5.7,.010,"deck"],[4.72,.020,"bronze"],[4.62,.028,"deck"],[1.70,.036,"gate"],[1.62,.044,"monolith"]]:
		_cylinder(Vector3(0,MID+ring[1]-.02,0),ring[0],.04,ring[2],false)
	for n in 12:
		var a := (n+.5)*TAU/12
		_box(Vector3(sin(a)*6.02,1.45,cos(a)*6.02),Vector3(.5,1.9,.34),"shell",false,Vector3(0,a,0))
		_box(Vector3(sin(a)*6.20,1.45,cos(a)*6.20),Vector3(.10,1.3,.06),"gate",false,Vector3(0,a,0))
		_box(Vector3(sin(a)*3.2,MID+.012,cos(a)*3.2),Vector3(.10,.024,2.2),"monolith",false,Vector3(0,a,0))
	# Four low blocks break up the deck without giving anyone a place to settle.
	for x: int in [-1,1]:
		for z: int in [-1,1]: _cover(x*3.7,z*3.3,MID,Vector3(1.5,1.1,.7),"shell",x*z*.84)
	# A ring of water, flush with the court.
	_cylinder(Vector3(0,-.012,0),9.0,.04,"bronze",false)
	_cylinder(Vector3(0,-.006,0),8.86,.04,"water",false)
	_cylinder(Vector3(0,.002,0),7.5,.04,"bronze",false)
	_cylinder(Vector3(0,.008,0),7.36,.04,"deck",false)
	# The reactor hangs over it, low enough to keep the two upper decks from shooting straight at each other.
	for part: Array in [[7.1,.5,.5,"gate"],[7.7,1.3,.8,"monolith"],[8.5,1.9,.9,"shell"],[10.9,1.25,4.0,"gate"],[13.3,2.0,.9,"shell"],[14.5,2.7,1.6,"monolith"],[15.6,1.7,.7,"shell"]]:
		_cylinder(Vector3(0,part[0],0),part[1],part[2],part[3],true)
	for n in 6:
		var a := n*TAU/6
		_box(Vector3(sin(a)*1.75,10.9,cos(a)*1.75),Vector3(.42,4.2,.5),"shell",true,Vector3(0,a,0))
		_box(Vector3(sin(a)*2.02,10.9,cos(a)*2.02),Vector3(.12,3.4,.06),"bronze",false,Vector3(0,a,0))
	_fence(Vector3(0,41.4,0),Vector3(6.4,52,6.4))
	# The way over from the Forge.
	_box(Vector3(0,MID-.16,9.85),Vector3(3.8,.32,8.4),"deck",true)
	for s: int in [-1,1]:
		_box(Vector3(s*1.93,MID-.20,10.0),Vector3(.14,.34,7.9),"monolith")
		_box(Vector3(s*2.01,MID-.14,10.0),Vector3(.06,.07,7.2),"amber")
	_box(Vector3(0,MID-.46,10.0),Vector3(1.6,.3,7.6),"monolith")

func _court(ink: String) -> void:
	_slab(0,WIDE+.8,-DEEP-.8,19,0,"deck",1.0)
	_ramp(Vector3(13.4,0,0),Vector3(6.0,MID,0),3.8,0)
	for z: float in [-1.98,1.98]: _box(Vector3(9.6,.05,z),Vector3(7.5,.1,.16),ink)
	# Stepping up these two blocks and then to the gallery takes three clean jumps.
	_cover(17.0,-5.2,0,Vector3(2.4,2.0,2.4),"shell")
	_cover(17.4,-9.6,0,Vector3(2.2,4.0,2.2),"shell")
	_box(Vector3(17.4,3.3,-9.6),Vector3(2.25,.12,2.25),ink)
	_link("jump",Vector3(15.4,0,-2.6),Vector3(16.7,2,-4.8),false)
	_link("jump",Vector3(17.0,2,-5.6),Vector3(17.4,4,-9.2),false)
	_link("jump",Vector3(17.6,4,-10.0),Vector3(21.4,L1,-11.0),false)
	_cover(9.8,-6.9,0,Vector3(2.7,1.25,1.1),"shell",.62)
	_cover(14.4,5.8,0,Vector3(1.2,1.25,3.2),"shell")
	_cover(24.0,-1.2,0,Vector3(1.2,1.25,3.4),"shell")
	# Paint on the floor points from each base to the middle.
	for x: float in [16.4,18.2,20.0,21.8]:
		for s: int in [-1,1]: _box(Vector3(x,.012,s*.62),Vector3(1.5,.024,.16),ink,false,Vector3(0,s*.75,0))

## Four leaning pylons carry the reactor. Their feet are the tall cover of the court.
func _pylons(ink: String) -> void:
	for pylon: Array in [[Vector3(12.6,0,-9.4),2.2],[Vector3(8.8,0,12.75),2.4]]:
		var foot: Vector3 = pylon[0]
		var wide: float = pylon[1]
		_box(foot+Vector3.UP*4.2,Vector3(wide,8.4,wide),"shell",true)
		_box(foot+Vector3.UP*.4,Vector3(wide+.2,.8,wide+.2),"monolith")
		for y: float in [3.4,6.2,8.2]: _box(foot+Vector3.UP*y,Vector3(wide+.12,.22,wide+.12),"monolith")
		for s: int in [-1,1]:
			_box(foot+Vector3(s*(wide*.5+.03),4.9,0),Vector3(.06,2.2,.14),ink)
			_box(foot+Vector3(0,4.9,s*(wide*.5+.03)),Vector3(.14,2.2,.06),ink)
		var shoulder := foot+Vector3.UP*8.0
		var hand := Vector3(foot.x*.20,14.6,foot.z*.20)
		var lean := Basis.looking_at(hand-shoulder).get_euler()
		_box((shoulder+hand)*.5,Vector3(1.5,1.5,(hand-shoulder).length()+1.0),"shell",true,lean)
		_box((shoulder+hand)*.5+Vector3.DOWN*.62,Vector3(.9,.9,(hand-shoulder).length()),"monolith",false,lean)
		_box((shoulder+hand)*.5+Vector3.DOWN*1.16,Vector3(.16,.10,(hand-shoulder).length()*.8),ink,false,lean)
		# Nobody stands on the pylons.
		var flat := (hand-shoulder)*Vector3(1,0,1)
		var shape := BoxShape3D.new()
		shape.size = Vector3(2.6,52,flat.length()+3.0)
		_fence((shoulder+hand)*.5*Vector3(1,0,1)+Vector3.UP*34.6,shape.size,Basis.looking_at(flat).get_euler())

# ---- North: the Overlook -----------------------------------------------------

func _overlook() -> void:
	_floor(-4.5,4.5,-15.5,-12.4,L1,"gate","s")
	for s: int in [-1,1]:
		_guard("z",s*4.33,-15.3,-12.5,L1)
		_box(Vector3(s*4.5,L1-.29,-13.95),Vector3(.16,.46,3.1),"monolith")
		_sloped(Vector3(s*4.1,L1-2.2,-15.5),Vector3(s*4.1,L1-.5,-12.8),Vector3.UP*.4,.7,"monolith")
	_panel("x",-15.9,-5.4,5.4,0,5.5,"shell")
	# The hall underneath turns around this block. The shotgun is behind it.
	_panel("x",-21.4,-4.4,4.4,0,5.5,"shell",1.2)
	_box(Vector3(0,3.2,-20.78),Vector3(6.4,.12,.06),"gate")
	_box(Vector3(0,3.2,-22.02),Vector3(6.4,.12,.06),"gate")
	_cover(0,-18.6,L1,Vector3(3.6,1.15,1.0),"shell")
	_label("OVERLOOK",Vector3(0,3.9,-15.46),0,.021,WHITE)
	_link("jump",Vector3(0,L1,-13.0),Vector3(0,MID,-4.9),false)

func _gallery_side(ink: String) -> void:
	_floor(0,20.4,-DEEP,-15.5,L1,"gate")
	for run: Array in [[4.5,20.4]]:
		_place("x",-15.48,(run[0]+run[1])*.5,L1-.29,Vector3(run[1]-run[0],.46,.16),"monolith")
		_place("x",-15.44,(run[0]+run[1])*.5,L1-.22,Vector3(run[1]-run[0]-.6,.07,.12),"gate")
	_guard("x",-15.7,4.4,11.2,L1)
	_guard("x",-15.7,15.4,20.2,L1)
	_wall("x",-15.9,5.4,20.4,0,5.5,"shell",[[5.6,9.8,0,4.5,"gate"],[15.6,19.4,0,4.5,"gate"]])
	_lift(Vector3(13.6,0,-13.2),Vector3.FORWARD,SKYLINE)
	# Both floors are closed off from the corner by a wall with one door, and the doors do not line up.
	_wall("z",20.4,-DEEP,-16.3,0,5.5,"shell",[[-28.6,-24.2,0,4.5,ink]])
	_wall("z",20.4,-DEEP,-15.5,L1,TOP,"shell",[[-23.4,-18.6,L1,10.4,ink]])
	_cover(10.6,-24.6,0,Vector3(1.2,1.25,3.2),"shell")
	_cover(8.6,-21.0,L1,Vector3(1.1,1.2,3.4),"shell")
	_cover(15.6,-26.6,L1,Vector3(3.2,1.2,1.1),"shell")
	for x: float in [6.4,13.4]:
		_pier(x,-23.0 if x > 10 else -28.4,L1,TOP,1.0,"shell")
	_place("x",-23.0,10.2,TOP-.4,Vector3(20.4,.8,1.24),"monolith",true)
	_slab(0,20.7,-DEEP-.7,-22.5,TOP+.4,"shell",.4)
	_place("x",-22.48,10.4,TOP+.2,Vector3(20.8,.10,.10),"gate")
	# Blades reach out from the roof and throw long shadows over the gallery.
	for x: float in [2.6,7.8,13.0,18.2]:
		_sloped(Vector3(x,TOP-.1,-22.6),Vector3(x,TOP+2.2,-14.6),Vector3.UP*.75,.34,"shell")
		_sloped(Vector3(x,TOP-.18,-22.6),Vector3(x,TOP+2.1,-14.7),Vector3.UP*.12,.40,"bronze")
	_beams("z",-DEEP,-16.3,[5.0,15.2],5.5)
	for x: float in [10.2,17.8]: _fitting(Vector3(x,5.34,-22.6),Vector3(.3,.12,5.0))
	_fitting(Vector3(0,5.34,-26.4),Vector3(4.4,.12,.3),Color("#bfe9ff"),9.0,1.2)
	_dress("x",-DEEP-.4,0,WIDE+.1,L1,TOP,1,[[0,7.4],[9.6,18.2],[21.6,26.2],[27.6,33.4]])

# ---- Corner stairs -----------------------------------------------------------

func _stairwell(ink: String) -> void:
	# The upper walk joins the gallery to the base.
	_floor(20.4,27.0,-DEEP,-8.0,L1,ink,"s")
	_floor(20.4,20.6,-15.5,-8.0,L1,ink,"w")
	_guard("z",20.62,-15.3,-12.6,L1)
	_guard("z",20.62,-9.4,-8.2,L1)
	_guard("x",-8.2,20.6,26.8,L1)
	_guard("z",26.85,-24.3,-14.2,L1)
	for at: Array in [[21.2,-8.8],[21.2,-15.3]]: _pier(at[0],at[1],0,5.5,1.1,"shell")
	_wall("z",27.0,-DEEP,-14.0,0,5.5,"shell",[[-21.6,-16.6,0,4.5,ink]])
	# Two flights: along the outer wall to a landing, and back over the door.
	_ramp(Vector3(37.2,0,-15.0),Vector3(37.2,MID,-24.4),5.6,0)
	_box(Vector3(37.2,MID*.5,-27.2),Vector3(5.6,MID,5.6),"deck",true)
	_ramp(Vector3(34.4,MID,-27.2),Vector3(27.0,L1,-27.2),5.6,0)
	_parapet(Vector3(34.3,.3,-15.9),Vector3(34.3,MID,-24.4),ink+"_paint",.9)
	_parapet(Vector3(34.4,MID,-24.5),Vector3(27.0,L1,-24.5),ink+"_paint",.9)
	_slab(20.7,WIDE+.7,-DEEP-.7,-14.4,TOP+.4,"shell",.4)
	_beams("x",20.8,WIDE,[-26.0,-18.6],TOP)
	for at: Vector3 in [Vector3(23.8,TOP-.16,-22.2),Vector3(34.0,TOP-.16,-22.2)]: _fitting(at,Vector3(.34,.12,5.0),SKYLINE,13.0,2.4)
	_fitting(Vector3(23.8,5.34,-24.4),Vector3(.3,.12,4.4))
	_label("UP",Vector3(37.2,3.6,-29.92),0,.034,WHITE)

# ---- The bases ---------------------------------------------------------------

func _base(ink: String) -> void:
	var paint := ink+"_paint"
	var number := "01" if _side < 0 else "02"
	_wall("z",27.4,-14.0,14.0,0,5.5,paint,[[-10.8,-6.4,0,4.5,ink],[3.6,8.6,0,4.5,ink]])
	_wall("x",-13.6,27.8,WIDE,0,5.5,"shell",[[30.4,34.8,0,4.5,ink]])
	_wall("x",13.6,27.8,WIDE,0,5.5,"shell",[[30.4,34.8,0,4.5,ink]])
	# The upper deck, around an opening over the flag.
	_slab(27.0,32.0,-14.0,19.0,L1,"deck")
	_slab(38.0,WIDE,-14.0,19.0,L1,"deck")
	_slab(32.0,38.0,-14.0,-3.0,L1,"deck")
	_slab(32.0,38.0,3.0,19.0,L1,"deck")
	_place("z",26.98,-1.5+4.0,L1-.29,Vector3(21.0,.46,.16),"monolith")
	_place("z",26.94,2.5,L1-.22,Vector3(20.2,.07,.12),ink)
	for z: float in [-3.0,3.0]:
		_place("x",z,35,L1-.29,Vector3(6.0,.46,.16),"monolith")
		_place("x",z-signf(z)*.06,35,L1-.22,Vector3(5.6,.07,.10),ink)
		for x: float in [31.6,38.4]: _pier(x,z*1.13,0,5.5,.9,"shell")
	for x: float in [32.0,38.0]:
		_place("z",x,0,L1-.29,Vector3(6.0,.46,.16),"monolith")
		_place("z",x+signf(35-x)*.06,0,L1-.22,Vector3(5.6,.07,.10),ink)
	_guard("x",-3.2,32.0,38.0,L1)
	_guard("x",3.2,32.0,38.0,L1)
	_guard("z",38.2,-3.0,3.0,L1)
	# The front has a gap to jump from, and the wall behind the flag stops shots from the court.
	_guard("z",27.2,-7.9,-2.2,L1)
	_guard("z",27.2,2.2,13.9,L1)
	_guard("x",-13.8,28.8,WIDE,L1)
	_cover(30.2,-.8,0,Vector3(.9,2.6,3.6),"shell")
	# Screens on both floors. Whoever appears behind one is out of sight of the Core and the Overlook.
	_panel("z",32.4,-10.6,-7.0,0,5.5,paint)
	_panel("z",32.4,6.6,10.0,0,5.5,paint)
	_panel("z",33.0,-13.6,-6.0,L1,TOP,paint)
	_panel("z",33.0,6.0,13.6,L1,TOP,paint)
	_cover(29.9,-5.0,L1,Vector3(1.1,1.2,2.6),"shell")
	_cover(30.2,9.4,L1,Vector3(1.1,1.2,3.0),"shell")
	# A canopy over the back of the deck, held by raked fins.
	_slab(32.5,WIDE+.7,-14.4,19.0,TOP+.4,"shell",.4)
	_place("z",32.48,2.3,TOP+.2,Vector3(33.0,.10,.10),ink)
	for z: float in [-10.6,-3.6,3.6,10.8]:
		_sloped(Vector3(39.8,TOP-.9,z),Vector3(33.6,TOP-.15,z),Vector3.UP*.5,.36,"monolith")
		_place("z",39.94,z,8.75,Vector3(.8,5.5,.36),"monolith")
		_place("z",39.76,z,8.75,Vector3(.12,3.6,.05),ink)
	_fitting(Vector3(36.6,TOP-.16,-7.1),Vector3(.34,.12,4.6),SKYLINE,11.0,1.7)
	_fitting(Vector3(36.6,TOP-.16,7.2),Vector3(.34,.12,4.6),SKYLINE,11.0,1.7)
	for z: float in [-8.6,8.6]: _fitting(Vector3(34.4,5.34,z),Vector3(4.6,.12,.3))
	_beams("x",27.8,WIDE,[-5.6,5.6],5.5)
	# The number and a lit field make each base easy to tell from anywhere.
	_box(Vector3(39.96,2.9,0),Vector3(.10,4.2,6.0),paint)
	_label(number,Vector3(39.88,3.0,0),-PI/2,.050,WHITE)
	_label("WEST  01" if _side < 0 else "EAST  02",Vector3(26.96,4.56,-1.4),-PI/2,.014,WHITE)
	_box(Vector3(26.97,2.6,-1.4),Vector3(.08,3.2,3.4),"monolith")
	_box(Vector3(26.92,2.6,-1.4),Vector3(.06,2.6,.5),ink)
	for s: int in [-1,1]: _box(Vector3(26.92,2.6,-1.4+s*1.0),Vector3(.06,1.5,.2),ink)

# ---- South: the terrace and the Forge ----------------------------------------

func _terrace(ink: String) -> void:
	_box(Vector3(10,MID*.5,16.5),Vector3(20,MID,5),"deck",true)
	_place("x",13.98,10,1.4,Vector3(20,2.3,.10),"shell")
	_place("x",13.96,10,MID-.27,Vector3(20,.36,.14),"monolith")
	_place("x",13.94,12.0,MID-.20,Vector3(15.6,.07,.14),"amber")
	_place("x",13.96,10,.16,Vector3(20,.34,.16),"monolith")
	# Up from the court, and on to the base.
	_box(Vector3(12.0,MID*.5,12.0),Vector3(4,MID,4),"deck",true)
	_place("x",9.98,12.0,MID-.27,Vector3(4,.36,.14),"monolith")
	_place("x",9.94,12.0,MID-.20,Vector3(3.6,.07,.14),"amber")
	_ramp(Vector3(21.2,0,12.0),Vector3(14.0,MID,12.0),4.0,0)
	_ramp(Vector3(20.0,MID,16.5),Vector3(27.0,L1,16.5),5.0,0)
	_parapet(Vector3(21.0,.1,10.17),Vector3(14.0,MID,10.17),"shell",.8)
	_parapet(Vector3(14.0,MID,10.17),Vector3(10.2,MID,10.17),"shell",.8)
	_parapet(Vector3(14.2,MID,14.17),Vector3(20.0,MID,14.17),"shell",.95)
	_parapet(Vector3(20.0,MID,14.17),Vector3(27.0,L1,14.17),"shell",.95)
	_guard("x",14.17,2.2,7.4,MID)
	_cover(8.4,17.2,MID,Vector3(3.0,1.2,1.1),"shell")
	_cover(17.6,15.6,MID,Vector3(1.1,1.2,2.2),"shell")

func _forge() -> void:
	_slab(-7.4,7.4,19.1,DEEP+.7,LOW,"forge_floor",.8)
	_wall("x",19.4,-7.0,7.0,LOW,FORGE_TOP,"forge",[[-2.6,2.6,MID,7.2,"amber"]])
	_floor(-7.0,7.0,19.8,22.8,MID,"amber","s","forge_floor")
	_guard("x",22.65,-3.4,3.4,MID)
	_label("FORGE",Vector3(0,8.35,18.9),PI,.030,Color("#ffd9a8"))
	_cover(0,20.9,LOW,Vector3(2.6,1.2,1.0),"forge")
	# A crucible hangs over the pit. Without it one could shoot from corner room to corner room through both doors.
	for part: Array in [[.55,1.6,.5,"monolith",true],[2.0,2.25,2.5,"forge",true],[3.3,2.4,.3,"monolith",true],[1.5,2.32,.2,"bronze",false],[3.44,2.0,.06,"amber",false]]:
		_cylinder(Vector3(0,part[0],25.9),part[1],part[2],part[3],part[4])
	for s: int in [-1,1]:
		_box(Vector3(s*2.5,2.6,25.9),Vector3(.5,1.0,.9),"monolith",true)
		_box(Vector3(s*2.5,6.4,25.9),Vector3(.16,6.8,.3),"monolith",true)
	_fence(Vector3(0,6.6,25.9),Vector3(4.8,6.2,4.8))

func _foundry_side(ink: String) -> void:
	# The ground floor around the pit, and the ramp down into it.
	_slab(7.0,14.0,19.0,24.2,0,"forge_floor",3.8)
	_slab(14.0,20.0,19.0,DEEP+.8,0,"forge_floor",3.8)
	_slab(20.0,WIDE+.8,19.0,DEEP+.8,0,"deck",1.0)
	_box(Vector3(10.5,-1.9,30.3),Vector3(7.0,3.8,1.0),"forge",true)
	_ramp(Vector3(6.9,LOW,27.0),Vector3(14.0,0,27.0),5.6,LOW,"forge_floor","forge")
	for z: float in [24.24]: _place("x",z,10.5,-.05,Vector3(7.0,.10,.08),"amber")
	_place("z",6.96,22.0,-.18,Vector3(4.4,.36,.16),"monolith")
	_place("z",6.90,22.0,-.14,Vector3(4.0,.07,.16),"amber")
	_guard("x",24.0,9.0,13.9,0)
	# The lift lands on the balcony by the door.
	_lift(Vector3(5.5,LOW,24.7),Vector3.FORWARD,EMBER)
	_wall("x",19.4,7.0,27.0,0,FORGE_TOP,"forge",[[9.6,14.6,4.2,7.2,"amber"]])
	_wall("z",20.4,19.8,DEEP,0,FORGE_TOP,"forge",[[23.6,28.2,0,4.5,"amber"]])
	_cover(17.2,24.6,0,Vector3(1.2,1.25,2.6),"forge")
	# Corner room, below and behind the upper deck of the base. Its lift goes up there.
	_wall("x",19.4,27.0,WIDE,5.5,FORGE_TOP,"shell",[[28.6,38.6,L1,8.9,ink]])
	_guard("x",19.2,28.7,32.2,L1)
	_guard("x",19.2,36.2,38.5,L1)
	_lift(Vector3(34.2,0,21.2),Vector3.FORWARD,SKYLINE)
	_cover(28.6,25.4,0,Vector3(1.2,1.25,3.2),"shell")
	_pier(28.0,18.7,0,5.5,1.1,"shell")
	# The roof, with a skylight over the pit.
	_slab(4.0,WIDE+.7,19.0,DEEP+.7,FORGE_TOP+.4,"shell",.4)
	_slab(0,4.0,19.0,22.6,FORGE_TOP+.4,"shell",.4)
	_slab(0,4.0,27.4,DEEP+.7,FORGE_TOP+.4,"shell",.4)
	_beams("z",19.8,DEEP,[8.0,14.0,26.6,33.6],FORGE_TOP)
	_beams("x",20.8,WIDE,[24.8],FORGE_TOP)
	for x: float in [1.3,3.9]: _box(Vector3(x,FORGE_TOP+.2,25.0),Vector3(.16,.5,4.8),"monolith")
	_fitting(Vector3(30.2,FORGE_TOP-.16,26.6),Vector3(4.6,.12,.34),SKYLINE,13.0,2.2)
	_fitting(Vector3(17.2,FORGE_TOP-.16,24.6),Vector3(.34,.12,4.6),Color("#ffd2a0"),14.0,4.2)
	_fitting(Vector3(33.8,5.34,16.4),Vector3(4.6,.12,.3))

# ---- The walls and what lies beyond ------------------------------------------

func _shell_side(ink: String) -> void:
	_wall("z",40.4,-DEEP-.8,DEEP+.8,0,TOP,"shell",[[-12.6,-5.4,7.2,10.4,ink],[5.4,12.6,7.2,10.4,ink]])
	_wall("x",-30.4,7.0,WIDE,0,TOP,"shell",[[10.2,17.6,7.2,10.6,"gate"],[22.0,25.8,7.2,10.6,ink],[28.0,33.0,7.2,10.6,ink]])
	_wall("x",30.4,14.0,WIDE,0,TOP,"shell",[[23.4,31.4,2.6,7.4,ink]])
	_wall("x",30.4,7.0,14.0,0,TOP,"forge",[])
	_place("z",40.4,0,TOP+.55,Vector3(61.6,.35,1.2),"monolith")
	# Blades outside the windows, and the hull down to the water.
	for z: float in [-22.0,0.0,22.0]:
		_sloped(Vector3(41.0,-10,z),Vector3(43.6,15.5,z),Vector3(1.6,0,0),1.8,"hull")
		_box(Vector3(43.0,3.0,z),Vector3(.12,14.0,.5),ink,false,Vector3(0,0,-.10))
	_fence(Vector3(41.6,26,0),Vector3(1.4,90,70))
	# Nobody stands on a roof either.
	_fence(Vector3(36.7,42.1,2.5),Vector3(8.6,60,35.0))
	_fence(Vector3(30.6,42.1,-22.6),Vector3(21.4,60,16.6))

func _shell() -> void:
	# The great window behind the sniper rifle.
	_wall("x",-30.4,-7.0,7.0,0,TOP,"shell",[[-5.6,5.6,7.0,10.9,"gate"]])
	for x: float in [-2.6,2.6]: _sloped(Vector3(x*1.7,6.9,-30.4),Vector3(x*.55,11.0,-30.4),Vector3(signf(x)*.3,0,0),.3,"monolith",true)
	_wall("x",30.4,-7.0,7.0,LOW,TOP,"forge",[[-5.0,5.0,-1.4,3.4,"amber"]])
	for s: int in [-1,1]:
		_place("x",s*30.4,0,TOP+.55,Vector3(82.0,.35,1.2),"monolith")
		_fence(Vector3(0,26,s*31.6),Vector3(84,90,1.4))
	_fence(Vector3(0,42.1,-26.6),Vector3(42,60,8.0))
	_fence(Vector3(0,40.1,25.0),Vector3(82,60,12.4))
	_box(Vector3(0,-9.4,0),Vector3(81.0,11.8,61.0),"hull")

func _sky() -> void:
	# Late sun over the sea: long shadows, warm faces and cool shade.
	var sun := Look.world(self,Vector3(-38,-52,0),{"key": Color("#ffd8a8"),"key_energy": 2.5,"shafts": 1.6,
		"ambient": Color("#a9bcd0"),"ambient_energy": .98,"fog": Color("#a9bccb"),"fog_density": .0016,"air": .0035,
		"sky": {"cover": .36,"ring_yaw": 1.05,"zenith": Color("#2c5f8f"),"horizon": Color("#f0cda4")}})
	sun.directional_shadow_max_distance = 105
	sun.shadow_bias = .07
	sun.shadow_normal_bias = 2.0
	Vista.coast(self)
	Look.motes(self,Vector3(0,5,0),Vector3(38,5,28),180,Color(1,.92,.74,.45))
	_probe(Vector3(0,5,0),Vector3(84,18,64))

func _lights() -> void:
	for side: int in [-1,1]:
		_side = side
		var tint := (RED if side < 0 else AZURE).lerp(Color.WHITE,.15)
		_light(Vector3(38.2,3.2,0),tint,10.0,3.0)
		_light(Vector3(24.8,3.0,-1.4),tint,8.0,2.2)
		_light(Vector3(30.0,3.0,-19.0),tint.lerp(Color.WHITE,.4),9.0,1.8)
		_light(Vector3(38.6,9.4,0),tint,9.0,1.8)
		_light(Vector3(31,3.4,24),Color("#ffdcb4"),13.0,3.0)
		_light(Vector3(12,3.0,21.8),EMBER.lerp(Color.WHITE,.3),12.0,3.8)
		Look.glow_pool(self,_at(Vector3(35,.05,0)),5.0,tint,.14)
	_side = 1
	_light(Vector3(0,5.6,0),Look.ENERGY,12.0,3.0)
	_light(Vector3(0,3.0,-24.0),Color("#cfeaff"),10.0,1.8)
	_light(Vector3(0,9.6,-25.0),SKYLINE,12.0,1.6)
	_light(Vector3(0,-1.0,28.6),EMBER,13.0,5.0)
	_light(Vector3(0,5.6,24.0),Color("#ffc890"),15.0,3.6)

func _hoop(at: Vector3, radius: float, width: float, surface: String, tilt := Vector3.ZERO) -> Node3D:
	var ring := TorusMesh.new()
	ring.inner_radius = radius-width
	ring.outer_radius = radius
	ring.rings = 64
	ring.ring_segments = 8
	var node := MeshInstance3D.new()
	node.mesh = ring
	node.material_override = _solid_material(surface)
	node.position = at
	node.rotation = tilt
	add_child(node)
	return node

## The moving parts and the glow of the reactor.
func _reactor() -> void:
	for y: Array in [[14.6,4.4]]: _hoop(Vector3(0,y[0],0),y[1],.42,"monolith")
	hoops.append(_hoop(Vector3(0,10.9,0),3.7,.24,"bronze",Vector3(.30,0,.12)))
	hoops.append(_hoop(Vector3(0,10.9,0),4.3,.18,"shell",Vector3(-.36,0,.24)))
	Look.beam(self,Vector3(0,MID,0),1.5,4.2,Look.ENERGY,.10)
	Look.beam(self,Vector3(0,15.8,0),.8,90.0,Look.ENERGY,.30)
	Look.glow_pool(self,Vector3(0,MID+.06,0),3.4,Look.ENERGY,.22,1.0)

## Metal pours past the back window of the pit into a basin that nobody can reach.
func _melt() -> void:
	var molten := ShaderMaterial.new()
	molten.shader = preload("res://look/molten.gdshader")
	molten.set_shader_parameter("detail",Look.DETAIL)
	var pour := molten.duplicate() as ShaderMaterial
	pour.set_shader_parameter("flow",Vector2(0,-9.0))
	pour.set_shader_parameter("crust",.38)
	for part: Array in [[Vector3(0,-2.0,34.2),Vector3(14,.2,6.4),molten],[Vector3(-2.9,2.6,35.6),Vector3(1.5,9.4,.5),pour],[Vector3(3.1,2.6,35.6),Vector3(1.1,9.4,.5),pour]]:
		var node := MeshInstance3D.new()
		node.mesh = BoxMesh.new()
		node.mesh.size = part[1]
		node.material_override = part[2]
		node.position = part[0]
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
	_box(Vector3(0,2.0,37.4),Vector3(16,12,.8),"forge")
	_box(Vector3(0,7.8,34.2),Vector3(16,.6,7.2),"forge")
	_box(Vector3(0,-3.0,34.2),Vector3(16,1.6,7.2),"forge")
	for s: int in [-1,1]:
		_box(Vector3(s*7.6,2.0,34.2),Vector3(.8,12,7.2),"forge")
		_box(Vector3(s*3.0,6.9,35.4),Vector3(2.6,1.2,1.6),"monolith")
	_light(Vector3(0,.6,33.4),EMBER,11.0,5.0)
	Look.motes(self,Vector3(0,0,27),Vector3(6,3,3),110,Color(1.0,.50,.16,1),.045,.5)

## Great blades and spires out at sea. All of it is out of reach.
func _scenery() -> void:
	for x: int in [-1,1]:
		for z: int in [-1,1]:
			var lean := Vector3(z*-.16,0,x*.16)
			var foot := Vector3(56*x,0,45*z)
			var up := Basis.from_euler(lean).y
			_box(foot+up*6,Vector3(8,48,6),"hull",false,lean)
			_box(foot+up*26+Vector3(-1.8*x,0,-.9*z),Vector3(4.6,36,3.8),"hull",false,lean)
			_box(foot+up*22+Vector3(-4.2*x,0,-1.2*z),Vector3(.16,30,.6),"red" if x < 0 else "azure",false,lean)
			_box(foot+up*30.4,Vector3(8.6,.9,6.6),"monolith",false,lean)
	for spire: Array in [[Vector3(-96,0,-88),74.0],[Vector3(-78,0,-112),52.0],[Vector3(104,0,82),82.0],
			[Vector3(122,0,58),48.0],[Vector3(26,0,-128),66.0],[Vector3(-20,0,-150),84.0],[Vector3(-52,0,126),66.0]]:
		var tall: float = spire[1]
		var yaw := Vector3(0,spire[0].x*.02,0)
		_box(spire[0]+Vector3.UP*(tall*.5-14),Vector3(9,tall,7),"hull",false,yaw)
		_box(spire[0]+Vector3.UP*(tall*.72-14),Vector3(5,tall*.9,11),"hull",false,yaw)
		_box(spire[0]+Vector3.UP*(tall*.55-14),Vector3(9.4,tall*.6,.6),"gate",false,yaw)

func _outfit() -> void:
	for start: Array in STARTS: _start(start[0],start[1])
	for at: Vector3 in [Vector3(33,0,-9.6),Vector3(33,0,9.6),Vector3(30,L1,-10.6),Vector3(29.6,L1,10.4),Vector3(24,0,2.6),Vector3(19.4,0,-1),
			Vector3(12.8,L1,-19.4),Vector3(23.6,L1,-13),Vector3(13,0,-19),Vector3(31,0,-20),Vector3(12,MID,16.4),Vector3(16.8,0,27.4),
			Vector3(35,0,26),Vector3(9.6,0,21.8)]: patrol_points.append(_at(at))

func _process(delta: float) -> void:
	super(delta)
	for i in hoops.size(): hoops[i].rotate_object_local(Vector3.UP,delta*(.25 if i else -.35))
