extends "res://temple_kit.gd"
## Four Shrines: a storm-battered temple on a sea cliff, for eight players, with room for sixteen.
##
## One quarter is described below in local coordinates and built four times, so every side is identical:
##   the Court      open ground in the middle, with the round Deck six metres above it
##   the Causeway   a bridge from each side to the Deck, with a ramp up from the Court
##   the Cloister   a wide walk around all four sides, arcade below and colonnade above
##   the Shrine     a walled chamber in the corner, open to the sky, with a terrace on its roof
## Only colours, relics and the two power weapons differ. North-east is Ember, north-west Root,
## south-west Tide and south-east Dawn. Flags stand in Ember and Tide.
## In local coordinates the side is at +X and its corner at +X -Z.

const Jungle = preload("res://overgrowth/jungle.gd")
const TINTS := [Color("#ff6a30"),Color("#8fdc4c"),Color("#38b4ff"),Color("#ffc244")]
const SHRINES := ["EMBER","ROOT","TIDE","DAWN"]
# Half the width of the temple, the inner edge of the Cloister, and the walls of a shrine.
const HALL := 48.0
const EDGE := 39.6
const NEAR := 19.4
const FAR := 33.6
const MID := 26.5
const DECK := 11.0
const EAVES := 17.6

# Per quarter: where pilots appear, and the point they face.
const STARTS := [
	[Vector3(44,6,-40),Vector3(43.6,6,-32)], [Vector3(26,0,-38.6),Vector3(18,0,-38.6)],
	[Vector3(37.0,0,-24.6),Vector3(36.6,0,-16)], [Vector3(43.4,0,40),Vector3(38,0,44.6)],
	[Vector3(46.8,0,-16),Vector3(43.8,0,-8.6)], [Vector3(44,0,21),Vector3(43.4,0,13)],
]

var relics: Array[Node3D] = []
var rain: CPUParticles3D
var age := 0.0

func _build() -> void:
	_static_body.name = "TempleStone"
	add_child(_static_body)
	_materials = {
		"stone": Look.surface(Color("#85847a"),1,{"alt": Color("#676d6e"),"moss_amount": .26,"wetness": .55,"rough": .74,"bevel": .07}),
		"court": Look.surface(Color("#64686a"),5,{"alt": Color("#50575b"),"moss_amount": .30,"wetness": .95,"rough": .66,"scale": .8}),
		"walk": Look.surface(Color("#7a776d"),5,{"alt": Color("#62645f"),"moss_amount": .18,"wetness": .30,"rough": .74,"scale": .8}),
		"monolith": Look.surface(Color("#434a50"),1,{"alt": Color("#343b41"),"moss_amount": .16,"wetness": .5,"rough": .58,"bevel": .14,"scale": 1.8}),
		"bronze": Look.surface(Look.BRONZE,2,{"metal": .85,"rough": .40,"moss_amount": .12,"bevel": .015,"carve": .7}),
		"gold": Look.surface(Look.BRASS,2,{"metal": .95,"rough": .28,"moss_amount": .03,"bevel": .012,"carve": .6}),
		"moss": Look.surface(Look.MOSS,0,{"moss": Color("#4a6a2c"),"moss_amount": .9,"bevel": .03}),
		"gate": Look.glow(Look.ENERGY,2.6),
		# Each shrine is cut from its own stone, so any wall tells you which corner you are in.
		"wall_EMBER": Look.surface(Color("#7d4f40"),1,{"alt": Color("#51393a"),"moss_amount": .04,"stains": 1.0,"rough": .70,"bevel": .07}),
		"wall_ROOT": Look.surface(Color("#6d7351"),1,{"alt": Color("#505c41"),"moss_amount": .95,"moss": Color("#4f7029"),"rough": .86,"bevel": .08}),
		"wall_TIDE": Look.surface(Color("#527088"),1,{"alt": Color("#3c5468"),"moss_amount": .14,"wetness": .9,"rough": .54,"bevel": .07}),
		"wall_DAWN": Look.surface(Color("#b59c6c"),1,{"alt": Color("#93805d"),"moss_amount": .06,"rough": .66,"bevel": .07}),
		"floor_EMBER": Look.surface(Color("#63504a"),5,{"alt": Color("#493f40"),"moss_amount": .03,"wetness": .35,"rough": .68,"scale": .8}),
		"floor_ROOT": Look.surface(Color("#5d6349"),5,{"alt": Color("#485239"),"moss_amount": .85,"moss": Color("#4b6a28"),"wetness": .4,"rough": .82,"scale": .8}),
		"floor_TIDE": Look.surface(Color("#4b6070"),5,{"alt": Color("#3a4d5d"),"moss_amount": .12,"wetness": 1.0,"rough": .56,"scale": .8}),
		"floor_DAWN": Look.surface(Color("#8d7d5d"),5,{"alt": Color("#72694f"),"moss_amount": .05,"wetness": .30,"rough": .68,"scale": .8}),
	}
	for i in 4: _materials[SHRINES[i]] = Look.glow(TINTS[i],1.5)
	var water := ShaderMaterial.new()
	water.shader = preload("res://shrines/water.gdshader")
	water.set_shader_parameter("detail_normal",Look.DETAIL_NORMAL)
	_materials["water"] = water
	for key: String in _materials:
		_batches[key] = []
		_batches[key+"_detail"] = []
	_sky()
	_heart()
	for q in 4:
		_quarter = q
		_court(SHRINES[q])
		_causeway(SHRINES[q])
		_cloister(SHRINES[q])
		_gate(SHRINES[q])
		_shrine(SHRINES[q],q)
		_outfit(q)
	_quarter = 0
	flag_homes = [Vector3(MID,0,-MID),Vector3(-MID,0,MID)]
	skull_home = Vector3(4.8,0,0)
	hills = [[Vector3(0,L1,0),7.0,"The Deck"]]
	for q in 4: hills.append([turn(Vector3(MID,0,-MID),q),5.5,SHRINES[q].capitalize()+" shrine"])
	skull_place = "Back beneath the center deck"
	_arms(armory())
	# Overgrown ledges of the cliff, where the Root trees stand outside the windows.
	_quarter = 1
	for ledge: Array in [[Vector3(55,-9,-44),Vector3(13,11.4,34),.06],[Vector3(38,-9.4,-55.5),Vector3(30,11.4,14),-.05]]: _box(ledge[0],ledge[1],"moss",false,Vector3(0,ledge[2],0))
	_quarter = 0
	_flush_geometry()
	_debris(Rect2(-HALL,-HALL,HALL*2,HALL*2),560,["stone","monolith","stone"])
	_finish_atmosphere()
	gate_sound = _chime()

# ---- The middle --------------------------------------------------------------

func _heart() -> void:
	_box(Vector3(0,-8,0),Vector3(98.6,14,98.6),"monolith")
	_cylinder(Vector3(0,L1-.4,0),DECK,.8,"walk",true)
	_cylinder(Vector3(0,L1-.20,0),DECK+.08,.22,"bronze",false)
	_cylinder(Vector3(0,L1-.86,0),DECK-1.2,.14,"monolith",false)
	for ring: Array in [[9.4,.012,"bronze"],[9.2,.018,"walk"],[4.4,.024,"gold"],[4.2,.030,"monolith"]]:
		_cylinder(Vector3(0,L1+ring[1]-.02,0),ring[0],.04,ring[2],false)
	# The spire. Camouflage waits in the passage through its foot.
	_cylinder(Vector3(0,2.6,0),2.4,5.2,"monolith",true)
	for side: int in [-1,1]:
		_box(Vector3(side*1.75,L1+1.7,0),Vector3(1.1,3.4,3.4),"monolith",true)
		_box(Vector3(side*1.18,L1+1.7,0),Vector3(.06,2.6,2.2),"gate")
	_cylinder(Vector3(0,12.9,0),2.3,7.0,"stone",true)
	for y in [9.6,12.4,16.1]: _cylinder(Vector3(0,y,0),2.42,.24,"bronze",false)
	_cylinder(Vector3(0,17.1,0),1.7,1.4,"monolith",false)
	_cylinder(Vector3(0,17.9,0),1.5,.2,"gate",false)

func _court(ink: String) -> void:
	_slab(0,15,-15,0,0,"court",1)
	_slab(15,48.8,-48.8,-15,0,"floor_"+ink,1)
	_slab(15,48.8,-15,0,0,"walk",1)
	_slab(0,15,-48.8,-15,0,"walk",1)
	# A shallow channel, flush with the paving, runs around the court.
	_box(Vector3(16.2,.012,0),Vector3(1.3,.02,33.7),"water")
	for x in [15.48,16.92]: _box(Vector3(x,.016,0),Vector3(.14,.032,x*2+.1),"bronze")
	# Columns carry the Deck, leaving the chamber beneath open on every side.
	for n in 2:
		var a := PI/8+n*PI/4
		_cylinder(Vector3(cos(a),0,-sin(a))*8.7+Vector3.UP*2.6,.85,5.2,"monolith",true)
		_cylinder(Vector3(cos(a),0,-sin(a))*8.7+Vector3.UP*.22,1.06,.44,"stone",false)
		_cylinder(Vector3(cos(a),0,-sin(a))*8.7+Vector3.UP*4.75,1.10,.5,"stone",false)
		_cylinder(Vector3(cos(a),0,-sin(a))*8.7+Vector3.UP*4.35,.92,.10,"gold",false)
	for n in 3:
		var a := n*PI/6
		_box(Vector3(cos(a),0,-sin(a))*6.8+Vector3.UP*(L1+.012),Vector3(4.4,.024,.12),"gold" if n else ink,false,Vector3(0,a,0))
		_box(Vector3(cos(a),0,-sin(a))*2.38+Vector3.UP*12.8,Vector3(.14,6.2,.5),"bronze" if n else ink,false,Vector3(0,a,0))
	_cover(6.7,-5.3,L1,Vector3(3.2,1.2,1.0),"monolith",-.65)
	# Stepping stone from the Deck to the shrine's terrace.
	_pier(13.6,-13.6,0,L1,4.4,"monolith")
	_box(Vector3(13.6,L1-.05,-13.6),Vector3(3.9,.12,3.9),"walk")
	_box(Vector3(13.6,L1+.012,-13.6),Vector3(1.6,.02,1.6),ink,false,Vector3(0,PI/4,0))
	# Colossal columns once held a dome. They break up every long line across the court.
	_colossus(22.4,-12.6,25.5)
	_colossus(31.4,10.6,21.0)
	_cover(20.4,-6.6,0,Vector3(1.3,1.3,4.0),"stone",.2)
	_cover(35.2,15.6,0,Vector3(3.4,1.3,1.3),"stone",-.15)
	_cover(28.4,16.6,0,Vector3(3.2,1.3,1.2),"stone",.12)

func _colossus(x: float, z: float, top: float) -> void:
	_box(Vector3(x,.45,z),Vector3(3.3,.9,3.3),"monolith",true)
	_cylinder(Vector3(x,top*.5,z),1.25,top,"stone",true)
	for y: float in [1.0,L1-.1,12.0,top-.9]: _cylinder(Vector3(x,y,z),1.40,.34,"bronze",false)
	_box(Vector3(x,top+.35,z),Vector3(3.7,.9,3.7),"monolith")
	_box(Vector3(x-.7,top+1.7,z+.2),Vector3(2.0,1.9,2.9),"stone",false,Vector3(.05,.1,-.09))

# ---- Causeway ----------------------------------------------------------------

func _causeway(ink: String) -> void:
	_box(Vector3((DECK-.2+EDGE)*.5,L1-.25,0),Vector3(EDGE-DECK+.2,.5,5.0),"walk",true)
	_box(Vector3((DECK+EDGE)*.5,L1-.74,0),Vector3(EDGE-DECK-.6,.5,2.8),"monolith")
	for s: int in [-1,1]:
		_box(Vector3((DECK+EDGE)*.5,L1-.17,s*2.5),Vector3(EDGE-DECK,.26,.14),"bronze")
		_box(Vector3((DECK+EDGE)*.5,L1+.006,s*2.2),Vector3(EDGE-DECK-1,.02,.09),ink)
	# The broad pier also closes the line that runs through the doors of two neighbouring shrines.
	for pier: Array in [[17.4,1.6,3.4],[28.9,5.6,1.8]]:
		_box(Vector3(pier[0],2.6,0),Vector3(pier[1],5.2,pier[2]),"monolith",true)
		_box(Vector3(pier[0],.25,0),Vector3(pier[1]+.4,.5,pier[2]+.4),"stone")
		_box(Vector3(pier[0],4.75,0),Vector3(pier[1]+.8,.5,pier[2]+.8),"stone")
	# Waist-high parapets on alternating sides: cover for a crossing, never all the way.
	_parapet(-2.34,12.6,18.0)
	_parapet(2.34,29.0,36.0)
	_parapet(-2.34,28.0,33.0)
	# From the Court up to the Causeway, and from the Court up to the Cloister.
	_incline(Vector3(23.5,0,14.4),Vector3(23.5,L1,2.5),5.0,"walk")
	_incline(Vector3(28.0,0,-9.0),Vector3(EDGE,L1,-9.0),5.0,"walk")

func _parapet(z: float, a: float, b: float) -> void:
	_panel("x",z,a,b,L1,L1+.95,"stone",.32)
	_place("x",z,(a+b)*.5,L1+.98,Vector3(b-a+.1,.10,.42),"monolith")
	_place("x",z,(a+b)*.5,L1+.84,Vector3(b-a+.04,.05,.35),"bronze")

# ---- Cloister ----------------------------------------------------------------

const ARCHES := [[-37.4,-31.6,0,4.7],[-20.4,-14.4,0,4.7],[-4.2,4.2,0,4.9],[8.6,14.6,0,4.7],[25.6,31.4,0,4.7]]
const WINDOWS := [[-37.4,-31.4],[-20.6,-14.6],[14.6,20.6],[31.4,37.4]]

func _cloister(ink: String) -> void:
	var holes := ARCHES.map(func(arch: Array): return arch+[ink])
	_wall("z",40.0,-40.4,39.6,0,5.5,"stone",holes)
	_slab(EDGE,HALL+.8,-HALL-.8,EDGE,L1,"walk")
	_box(Vector3(EDGE-.02,L1-.17,0),Vector3(.16,.28,EDGE*2),"bronze")
	# The outer wall: solid below, great windows on the storm above.
	_wall("z",48.4,-HALL-.8,HALL,0,L1,"stone")
	var panes := WINDOWS.map(func(w: Array): return [w[0],w[1],7.1,14.6,ink])
	_wall("z",48.4,-HALL-.8,HALL,L1,EAVES,"stone",panes)
	_fence(Vector3(49.1,40,0),Vector3(.6,90,100))
	# Ground floor: staggered piers, so nobody can hold a whole side from one end.
	_pier(42.1,-25.4,0,5.5,1.7,"stone",3.2)
	_pier(46.3,21.0,0,5.5,1.7,"stone",3.4)
	_pier(42.2,36.6,0,5.5,1.7,"stone",3.0)
	for z: float in [-40,-29,-12,-7,7,17,33]: _box(Vector3(44.2,5.28,z),Vector3(7.6,.44,.8),"monolith")
	for z: float in [-34.5,-17.4,11.6,28.5]: _box(Vector3(47.9,3.4,z),Vector3(.10,.16,4.6),ink)
	_cover(44.6,-9.6,0,Vector3(2.8,1.25,1.2),"stone")
	# Upper colonnade and its roof, broken open above the shrine corner.
	for z: float in [-36.2,-30.2,-22.8,-13.4,13.4,22.6,30.6,36.4]: _pier(40.5,z,L1,EAVES-1.2,1.05,"stone")
	_box(Vector3(40.5,EAVES-.65,-1.0),Vector3(1.7,1.1,79.0),"monolith")
	_box(Vector3(40.5,EAVES-1.28,-1.0),Vector3(1.4,.16,78.8),"bronze")
	_slab(EDGE-.5,HALL+.8,-34.0,EDGE-.5,EAVES+.4,"stone")
	_box(Vector3(EDGE-.6,EAVES+.1,2.6),Vector3(.5,.8,73.0),"monolith")
	for z: float in [-30.2,-22.8,-13.4,0,13.4,22.6,30.6]:
		_box(Vector3(44.4,EAVES-.45,z),Vector3(7.4,.75,.8),"monolith")
		_box(Vector3(46.9,EAVES-1.25,z),Vector3(2.6,.5,.7),"monolith",false,Vector3(0,0,.7))
		_box(Vector3(42.0,EAVES-1.25,z),Vector3(2.4,.5,.7),"monolith",false,Vector3(0,0,-.7))
	for run: Array in [[-36.0,-28.9],[-24.1,-11.7],[-6.3,-2.7],[2.7,24.0],[29.0,36.0]]: _rail("z",EDGE+.2,run[0],run[1],L1)
	_cover(45.0,-6.4,L1,Vector3(2.8,1.2,1.2),"stone")
	_cover(43.0,9.6,L1,Vector3(2.8,1.2,1.2),"stone")
	_cover(45.4,-23.4,L1,Vector3(1.2,1.2,3.2),"stone")
	_cover(44.6,30.0,L1,Vector3(1.2,1.2,3.2),"stone")
	# Dressing on the long walls.
	_dress("z",40.0,-39.6,39.6,0,5.5,-1,ARCHES+[[-12.2,-5.8]])
	_dress("z",48.4,-47,47,0,5.5,-1,[[-3.4,3.4]])
	_dress("z",48.4,-47,47,L1,EAVES-1,-1,WINDOWS+[[-5,5],[-30,-22]])

func _gate(ink: String) -> void:
	gates.append(turn(Vector3(47.2,0,0),_quarter))
	for z: float in [-2.45,2.45]:
		_box(Vector3(47.5,2.4,z),Vector3(1.0,4.8,.9),"monolith",true)
		_box(Vector3(46.97,2.3,z),Vector3(.06,3.9,.16),"gate")
		_box(Vector3(47.4,.3,z),Vector3(1.3,.6,1.2),"bronze")
	_box(Vector3(47.5,4.9,0),Vector3(1.1,.8,5.8),"monolith",true)
	_box(Vector3(46.93,4.9,0),Vector3(.06,.12,3.4),ink)
	_box(Vector3(47.1,.025,0),Vector3(1.7,.05,3.9),"gate")
	var threshold := MeshInstance3D.new()
	var pane := QuadMesh.new()
	pane.size = Vector2(4.0,4.5)
	threshold.mesh = pane
	var sheet := ShaderMaterial.new()
	sheet.shader = preload("res://shrines/gate.gdshader")
	threshold.material_override = sheet
	threshold.transform = Transform3D(Basis(Vector3.UP,_quarter*PI/2-PI/2),turn(Vector3(47.75,2.25,0),_quarter))
	threshold.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(threshold)

# ---- Shrine ------------------------------------------------------------------

func _shrine(ink: String, q: int) -> void:
	var wall := "wall_"+ink
	# Wide doors on the court side, narrower ones toward the Cloister. All four can be watched from the terrace.
	_wall("z",NEAR,-34,-19,0,5.5,wall,[[-29.7,-23.3,0,4.7,ink]])
	_wall("x",-NEAR,19.8,34,0,5.5,wall,[[23.3,29.7,0,4.7,ink]])
	_wall("z",FAR,-34,-19.8,0,5.5,wall,[[-32.4,-27.6,0,4.5,ink]])
	_wall("x",-FAR,19.8,33.2,0,5.5,wall,[[27.6,32.4,0,4.5,ink]])
	# The terrace, around an opening over the flag.
	_slab(18.9,23.0,-34.1,-18.9,L1,wall)
	_slab(30.0,34.1,-34.1,-18.9,L1,wall)
	_slab(23.0,30.0,-23.0,-18.9,L1,wall)
	_slab(23.0,30.0,-34.1,-30.0,L1,wall)
	for at: Array in [[22.7,-22.7],[30.3,-22.7],[22.7,-30.3],[30.3,-30.3]]: _pier(at[0],at[1],0,5.5,1.2,wall)
	for s: int in [-1,1]:
		_box(Vector3(MID+s*3.5,L1-.25,-MID),Vector3(.16,.52,7.16),"gold")
		_box(Vector3(MID,L1-.25,-MID+s*3.5),Vector3(7.16,.52,.16),"gold")
		_box(Vector3(MID+s*3.42,L1-.42,-MID),Vector3(.06,.08,6.4),ink)
		_box(Vector3(MID,L1-.42,-MID+s*3.42),Vector3(6.4,.08,.06),ink)
		_box(Vector3(MID+s*7.6,L1-.17,-MID),Vector3(.14,.28,15.3),"bronze")
		_box(Vector3(MID,L1-.17,-MID+s*7.6),Vector3(15.3,.28,.14),"bronze")
	_rail("z",19.1,-33.9,-27.6,L1)
	_rail("x",-19.1,27.6,33.9,L1)
	_rail("z",33.9,-23.6,-19.0,L1)
	_rail("x",-33.9,19.0,23.6,L1)
	_cover(19.7,-25.6,L1,Vector3(1.1,1.2,2.8),wall)
	_cover(25.6,-19.7,L1,Vector3(2.8,1.2,1.1),wall)
	# A footbridge to one side of the Cloister, and a gap to jump on the other.
	_box(Vector3((34.0+EDGE)*.5,L1-.25,-MID),Vector3(EDGE-34.0,.5,4.0),"walk",true)
	for s: int in [-1,1]: _box(Vector3((34.0+EDGE)*.5,L1-.17,-MID+s*2.0),Vector3(EDGE-34.0,.26,.12),"bronze")
	_box(Vector3(MID,5.3,-34.6),Vector3(4.0,.9,1.0),"monolith",false,Vector3(.35,0,0))
	_jet(Vector3(36.7,0,-36.7),Vector3(1,0,-1).normalized(),TINTS[q])
	# The floor under the opening: a sun of inlaid bronze around the stand.
	for ring: Array in [[3.3,.012,"bronze"],[3.15,.018,"floor_"+ink],[2.2,.024,"gold"],[2.08,.030,"monolith"]]:
		_cylinder(Vector3(MID,ring[1]-.02,-MID),ring[0],.04,ring[2],false)
	for n in 8:
		var a := n*PI/4
		_box(Vector3(MID+cos(a)*2.7,.02,-MID+sin(a)*2.7),Vector3(.8,.03,.12),ink,false,Vector3(0,-a,0))
	_dress("z",NEAR,-34,-19,0,5.5,-1,[[-29.7,-23.3]])
	_dress("x",-NEAR,19,34,0,5.5,1,[[23.3,29.7]])
	_dress("z",FAR,-34,-19,0,5.5,1,[[-32.4,-27.6]])
	_dress("x",-FAR,19,34,0,5.5,-1,[[27.6,32.4]])
	# The shrine's sign, carved large in the Cloister wall on both sides of its corner.
	for face in 2:
		_glyph(q,ink,face == 1)
	_label(ink,Vector3(18.94,5.12,-MID),-PI/2,.013,TINTS[q])
	_label(ink,Vector3(MID,5.12,-18.94),0,.013,TINTS[q])
	# Four horns crown the terrace corner nearest the Cloister, out of anyone's way.
	for at: Array in [[33.3,-33.3,4.6],[33.3,-19.7,2.4],[19.7,-33.3,2.4]]:
		_box(Vector3(at[0],L1+at[2]*.5,at[1]),Vector3(1.0,at[2],1.0),"monolith",true)
		_box(Vector3(at[0],L1+at[2]+.1,at[1]),Vector3(1.25,.25,1.25),"gold")

## Line drawings of flame, mountain, wave and sun, set into a dark panel above the upper walk.
func _glyph(q: int, ink: String, mirrored: bool) -> void:
	var paths := [
		[Vector2(-.89,-.72),Vector2(-.98,-.1),Vector2(-.35,.66),Vector2(-.28,.15),Vector2(.23,.92),Vector2(.89,-.16),Vector2(.62,-.72),Vector2(-.89,-.72)],
		[Vector2(-1,-.58),Vector2(0,.9),Vector2(.97,-.58),Vector2(-1,-.58),Vector2(-.42,-.58),Vector2(0,.08),Vector2(.42,-.58)],
		[Vector2(-1,.03),Vector2(-.55,.36),Vector2(.06,.04),Vector2(.61,.37),Vector2(.99,.10)],
		[Vector2(-.6,-.25),Vector2(-.6,.25),Vector2(-.25,.6),Vector2(.25,.6),Vector2(.6,.25),Vector2(.6,-.25),Vector2(.25,-.6),Vector2(-.25,-.6),Vector2(-.6,-.25)]]
	var axis := "x" if mirrored else "z"
	var at := -48.0 if mirrored else 48.0
	var inward := 1.0 if mirrored else -1.0
	var along := 26.0 if mirrored else -26.0
	_place(axis,at,along,11.2,Vector3(7.2,7.2,.5),"monolith")
	for s: int in [-1,1]:
		_place(axis,at+inward*.2,along+s*3.6,11.2,Vector3(.22,7.4,.4),"gold")
		_place(axis,at+inward*.2,along,11.2+s*3.6,Vector3(7.4,.22,.4),"gold")
	if q == 3:
		for n in 8:
			var spoke := Vector2.from_angle(n*PI/4)*(2.75 if n%2 == 0 else 2.25)
			_place(axis,at+inward*.30,along+spoke.x,11.2+spoke.y,Vector3(.75,.24,.14),ink,false,n*PI/4)
	var line: Array = paths[q]
	for i in range(1,line.size()):
		var a: Vector2 = line[i-1]*2.6
		var b: Vector2 = line[i]*2.6
		for j in (2 if q == 2 else 1):
			_place(axis,at+inward*.30,along+(a.x+b.x)*.5,11.2+(a.y+b.y)*.5-j*1.4,Vector3(a.distance_to(b)+.16,.26,.14),ink,false,(b-a).angle())

# ---- Gameplay ----------------------------------------------------------------

static func armory() -> Array:
	var items := []
	for q in 4:
		var side := [["br",Vector3(32.0,L1,-20.9),25],["br",Vector3(44.0,0,6.8),25],["smg",Vector3(36.6,0,-29.6),25],["repeater",Vector3(44.4,L1,-13.0),35],
			["crystal",Vector3(34.4,0,1.2),40],["pistol",Vector3(44.6,L1,24.6),20],["shotgun",Vector3(46.4,0,-32.6),60],
			["frags",Vector3(23.5,L1,0),35],["frags",Vector3(31.0,0,-37.0),35],["stickies",Vector3(19,0,-9.8),40]]
		# The two shrines without a flag hold the heavy weapons, equally far from both bases.
		if q == 1: side.append(["sniper",Vector3(31.6,L1,-31.6),75])
		if q == 3: side.append(["rocket",Vector3(31.6,L1,-31.6),120])
		for item: Array in side: items.append([item[0],turn(item[1],q),item[2]])
	return spots_of(items+[["camo",Vector3(0,L1,0),120]])

func _outfit(q: int) -> void:
	for start: Array in STARTS: _start(start[0],start[1])
	for at: Vector3 in [Vector3(20,.1,3.6),Vector3(44.2,.1,2.0),Vector3(27.6,.1,-25.0),Vector3(21,6.1,-31),Vector3(8,6.1,1.2),Vector3(44,6.1,1.0),
			Vector3(44,6.1,-43),Vector3(44,.1,-40.6),Vector3(36.6,.1,-17.2),Vector3(13,.1,-24),Vector3(43.6,6.1,18.4),Vector3(43.8,.1,27.0),
			Vector3(5.4,6.1,-7.0),Vector3(5.2,.1,-3.0),Vector3(26,6.1,.8),Vector3(29,6.1,-21.4),Vector3(19,.1,-9.8)]:
		patrol_points.append(turn(at,q))
	_link("jump",Vector3(7.6,L1,-7.6),Vector3(12.3,L1,-12.3),true)
	_link("jump",Vector3(14.9,L1,-14.9),Vector3(19.4,L1,-19.4),true)
	_link("jump",Vector3(26.5,L1,-33.6),Vector3(26.5,L1,-40.3),true)
	_link("lift",Vector3(36.75,0,-36.75),Vector3(41.0,L1,-41.0),false)
	_link("gate",Vector3(46.4,0,0),Vector3(-45.2,0,0),false)

func _process(delta: float) -> void:
	super(delta)
	age += delta
	# The storm passes over in the opening minute and leaves the air clear.
	if rain and age >= 60.0 and rain.emitting: rain.emitting = false
	for i in relics.size():
		relics[i].rotation.y += delta*.35
		relics[i].position.y = 13.4+.22*sin(age*.8+i*1.7)

# ---- Light and air -----------------------------------------------------------

func _sky() -> void:
	# A break in the storm: low sun under dark cloud, wet stone, and each shrine burning in its own colour.
	var sun := Look.world(self,Vector3(-43,-34,0),{"key": Color("#ffe3bd"),"key_energy": 2.3,"shafts": 2.0,
		"ambient": Color("#8fa0ad"),"ambient_energy": 1.08,"fog": Color("#77909f"),"fog_density": .0026,"fog_sun": .10,"air": .0055,
		"sky": {"cover": .78,"ring": .45,"ring_yaw": 2.4,"brightness": .80,
			"zenith": Color("#2b4660"),"horizon": Color("#b9c2bd"),"cloud_dark": Color("#48545f"),"cloud_light": Color("#dcd8cc"),"sun_tint": Color("#ffe0b0")}})
	sun.light_angular_distance = .15
	sun.directional_shadow_max_distance = 115
	sun.shadow_bias = .09
	sun.shadow_normal_bias = 2.6

func _finish_atmosphere() -> void:
	if DisplayServer.get_name() == "headless": return
	Vista.coast(self,-34.0)
	Look.motes(self,Vector3(0,8,0),Vector3(46,8,46),260)
	_probe(Vector3(0,11,0),Vector3(98,26,98))
	_crown()
	for q in 4:
		_quarter = q
		_relic(q)
		var tint: Color = TINTS[q].lerp(Color.WHITE,.30)
		for lamp: Array in [[Vector3(26.5,4.0,-26.5),13.0,3.6],[Vector3(44.2,4.4,-37),12.0,2.8],[Vector3(44.2,12.5,-41),17.0,3.0],[Vector3(36.6,3.6,-30),9.0,2.0]]:
			_light(lamp[0],tint,lamp[1],lamp[2])
		_light(Vector3(44.4,4.4,17.5),tint.lerp(Color.WHITE,.5),12.0,2.4)
		_light(Vector3(45.2,2.6,0),Color("#8ff0ff"),10.0,3.4)
		_quarter = 0
		var gate := gates[q]
		var inward := -gate.normalized()
		Look.motes(self,gate+Vector3.UP*2.0+inward*.4,Vector3(1.0,2.0,1.0),26,Color(.7,1,1,.9),.03,.35)
		Look.glow_pool(self,gate+inward*1.0+Vector3.UP*.06,3.0,Look.ENERGY,.30,1.0)
		Look.glow_pool(self,turn(Vector3(26.5,.05,-26.5),q),5.0,TINTS[q],.16)
	_light(Vector3(0,3.6,0),Look.ENERGY,13.0,3.4)
	_light(Vector3(0,14.0,0),Look.ENERGY,18.0,2.2)
	_character()
	for v in 2: Jungle.spread(self,Jungle.curtain(v),Jungle.leaf(),_creepers[v],"Creepers%d" % v,false)
	_glow_items()
	rain = CPUParticles3D.new()
	rain.amount = 420
	rain.lifetime = 1.5
	rain.local_coords = false
	rain.position = Vector3(0,20,0)
	rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	rain.emission_box_extents = Vector3(37,.1,37)
	rain.direction = Vector3(.1,-1,.05)
	rain.spread = 3
	rain.initial_velocity_min = 10
	rain.initial_velocity_max = 13
	var drop := BoxMesh.new()
	drop.size = Vector3(.012,.24,.012)
	var wet := StandardMaterial3D.new()
	wet.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wet.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	wet.albedo_color = Color(.70,.78,.80,.22)
	drop.material = wet
	rain.mesh = drop
	rain.add_to_group(Look.Quality.AMBIENT_FX)
	rain.visible = Look.Quality.ambient_fx()
	add_child(rain)
	rain.emitting = true

func _piece(parent: Node3D, mesh: Mesh, at: Vector3, surface: String, turned := Vector3.ZERO) -> void:
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	inst.material_override = _solid_material(surface)
	inst.position = at
	inst.rotation = turned
	parent.add_child(inst)

func _shard(radius: float, height: float) -> SphereMesh:
	var gem := SphereMesh.new()
	gem.radius = radius
	gem.height = height
	gem.radial_segments = 6
	gem.rings = 1
	return gem

func _hoop(radius: float, width: float) -> TorusMesh:
	var hoop := TorusMesh.new()
	hoop.inner_radius = radius-width
	hoop.outer_radius = radius
	hoop.rings = 48
	hoop.ring_segments = 8
	return hoop

## A sunstone in a broken orrery tops the spire.
func _crown() -> void:
	_piece(self,_shard(1.0,3.6),Vector3(0,21.2,0),"gate")
	for i in 3: _piece(self,_hoop(2.0+i*.55,.16),Vector3(0,21.2,0),"gold" if i%2 == 0 else "bronze",Vector3(.68-i*.5,i*PI*.4,.65))

## A relic turns slowly over each shrine: visible from anywhere, so you always know where you are.
func _relic(q: int) -> void:
	var ink: String = SHRINES[q]
	var relic := Node3D.new()
	add_child(relic)
	relic.position = turn(Vector3(MID,13.4,-MID),q)
	relics.append(relic)
	match q:
		0:
			_piece(relic,_shard(.85,4.4),Vector3.ZERO,ink)
			for i in 5:
				var a := TAU*i/5
				_piece(relic,_shard(.34,2.4),Vector3(cos(a)*1.6,-.5,sin(a)*1.6),ink,Vector3(.35*sin(a),0,-.35*cos(a)))
			_piece(relic,_hoop(2.3,.2),Vector3(0,-1.1,0),"gold")
		1:
			_piece(relic,_shard(1.0,1.9),Vector3.ZERO,ink)
			for i in 4: _piece(relic,_hoop(1.7+i*.22,.13),Vector3.ZERO,"moss" if i%2 else "bronze",Vector3(PI/2+i*.5,i*.9,0))
		2:
			_piece(relic,_shard(.75,2.6),Vector3.ZERO,ink)
			for i in 3: _piece(relic,_hoop(2.4-i*.45,.18),Vector3(0,(i-1)*.8,0),ink if i == 1 else "bronze",Vector3(.18*(i-1),0,.18))
		3:
			_piece(relic,_hoop(1.7,.34),Vector3.ZERO,"gold",Vector3(PI/2,0,0))
			_piece(relic,_shard(.95,1.9),Vector3.ZERO,ink)
			for i in 12:
				var a := TAU*i/12
				_piece(relic,_shard(.15,1.5 if i%2 else .95),Vector3(cos(a)*2.4,sin(a)*2.4,0),"gold",Vector3(0,0,a+PI/2))
	Look.beam(self,turn(Vector3(MID,.1,-MID),q),2.2,12.0,TINTS[q],.05)

## What makes each quarter its own place. Scenery only.
func _character() -> void:
	# Ember: braziers on the terrace horns, and sparks in the air.
	for at: Vector3 in [Vector3(33.3,10.9,-33.3),Vector3(33.3,8.7,-19.7),Vector3(19.7,8.7,-33.3)]:
		_piece(self,_shard(.42,1.5),at+Vector3.UP*.4,"EMBER")
		Look.motes(self,at+Vector3.UP*.9,Vector3(.35,.9,.35),30,Color(1.0,.50,.16,1),.07,.55)
	Look.motes(self,Vector3(32,5,-32),Vector3(14,5,14),130,Color(1.0,.46,.16,.95),.040,.22)
	# Root: the forest is taking it back.
	_quarter = 1
	for run: Array in [["z",18.98,-34,-19,-1],["x",-18.98,19,34,1],["z",34.12,-23.4,-19,1],["x",-34.12,19,23.4,-1]]: _creep(run[0],run[1],run[2],run[3],5.95,run[4],1.0,.9)
	_creep("z",39.5,-39,-13,5.9,-1,1.3,.9)
	_creep("z",39.05,-34,34,EAVES+.3,-1,2.6,.55)
	_creep("x",-39.05,-34,34,EAVES+.3,1,2.6,.55)
	_quarter = 0
	var trees := Jungle.tree(3,25.0,1.0)
	for spot: Array in [[Vector3(55.5,-3.5,-34),.4],[Vector3(54,-3.5,-55),1.9],[Vector3(34,-3.5,-55.5),3.0]]:
		for i in 2: Jungle.spread(self,trees[i],Jungle.bark() if i == 0 else Jungle.leaf(),[Transform3D(Basis(Vector3.UP,spot[1]),turn(spot[0],1))],"Tree",false)
	Look.motes(self,turn(Vector3(30,4,-30),1),Vector3(14,4,14),110,Color(.72,1,.35,.95),.05,.05)
	# Tide: water pours past the windows into the sea.
	for at: Vector3 in [Vector3(51.5,24,-34.4),Vector3(51.5,24,-17.6)]: Jungle.waterfall(self,turn(at,2),PI*.5,Vector2(8.5,44))
	for at: Vector3 in [Vector3(34.4,24,-51.5),Vector3(17.6,24,-51.5)]: Jungle.waterfall(self,turn(at,2),PI,Vector2(8.5,44))
	Look.motes(self,turn(Vector3(32,5,-32),2),Vector3(14,5,14),120,Color(.55,.85,1,.75),.035,.02)
	# Dawn: broad shafts of gold.
	for at: Array in [[Vector3(26.5,0,-26.5),3.2,.10],[Vector3(44,L1,-44),2.2,.13],[Vector3(36.7,0,-24),1.4,.07]]: Look.beam(self,turn(at[0],3),at[1],15.0,Color("#ffd27a"),at[2])
	Look.motes(self,turn(Vector3(32,6,-32),3),Vector3(14,6,14),150,Color(1,.86,.5,.95),.035,.03)
	get_tree().physics_frame.connect(_plant,CONNECT_ONE_SHOT)

## Ferns along the wall feet of the Root quarter, all below knee height.
func _plant() -> void:
	if not is_inside_tree(): return
	var space := get_world_3d().direct_space_state
	var rng := RandomNumberGenerator.new()
	rng.seed = 31
	var spots := []
	for n in 9000:
		if spots.size() >= 300: break
		var at := Vector3(rng.randf_range(-47.5,-8),[5.2,8.0][rng.randi()%2],rng.randf_range(-47.5,-8))
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at,at+Vector3.DOWN*5.6,1))
		if hit.is_empty() or hit.normal.y < .95: continue
		var near := false
		for d: Vector3 in [Vector3.RIGHT,Vector3.LEFT,Vector3.FORWARD,Vector3.BACK]:
			if not space.intersect_ray(PhysicsRayQueryParameters3D.create(hit.position+Vector3.UP*.2,hit.position+Vector3.UP*.2+d*.55,1)).is_empty(): near = true
		if not near: continue
		var size := rng.randf_range(.30,.52)
		spots.append(Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3(size,size*.8,size)),hit.position-Vector3.UP*.02))
	Jungle.spread(self,Jungle.fern(2),Jungle.leaf(),spots,"Ferns",false)
