extends "res://player/soldier_mesh.gd".Piece
## One cached surface per independently animated part. Dimensions below are in
## millimetres in weapon space, with the muzzle along -Z and the sights on +Y.

const Look = preload("res://look/look.gd")
const FINISH := preload("res://look/firearm.gdshader")
enum Part { FRAME, SLIDE, PISTOL_MAG, RECEIVER, BOLT, RIFLE_MAG,
	SMG, SIDE_MAG, SMG_BOLT, SHOTGUN, PUMP, SHELL_CASE, SNIPER, SNIPER_MAG, SNIPER_BOLT,
	LAUNCHER, ROCKET, MISSILE, REPEATER, CELL, SEEKER, RACK, SHARD, HILT, GRENADE, STICKY }

# The screen recess and its live label share the same position and tilt.
const PISTOL_SCREEN := {"at": Vector3(0,31,55), "tilt": -.25, "width": 43.0, "height": 27.0}
const RIFLE_SCREEN := {"at": Vector3(0,79,104), "tilt": -.64, "width": 76.0, "height": 43.0}
const SMG_SCREEN := {"at": Vector3(0,50,59), "tilt": -.47, "width": 59.0, "height": 34.0}
const SHOTGUN_SCREEN := {"at": Vector3(0,71,120), "tilt": -.60, "width": 74.0, "height": 41.0}
const SNIPER_SCREEN := {"at": Vector3(0,71,135), "tilt": -.56, "width": 67.0, "height": 36.0}
static var meshes := {}
static var materials := {}

# Alpha tags match the finish shader. Alloy, steel, rubber, sight paint and glass.
const ALLOY := Color("#59636fbf")
const SLATE := Color("#38434fbf")
const SHELL := Color("#747e81bf")
const STEEL := Color("#737b80")
const OXIDE := Color("#343b43")
const BLACK := Color("#191f257f")
const GRIP := Color("#30363b7f")
const RECESS := Color("#0d11167f")
const AMBER := Color("#cc712cbf")
const DOT := Color("#a5e5db40")
const GLASS := Color("#ffffff19")

const OLIVE := Color("#666f50bf")
const BRASS := Color("#bb9252")
const RED := Color("#8e3026bf")
const COPPER := Color("#aa673d")
const ICE := Color("#5ed5ee40")
const VIOLET := Color("#c567fb40")
const LAMP := Color("#ffc25140")
const FORK_BASE := Vector3(50,40,-355)
const FORK_ELBOW := Vector3(175,95,-400)
const FORK_TIP := Vector3(70,60,-485)

static func fit(parent: Node3D, part: Part, view: bool) -> void:
	if not materials.has(view):
		var mat := ShaderMaterial.new()
		if view:
			var unshadowed := Shader.new()
			unshadowed.code = FINISH.code.replace("render_mode ","render_mode shadows_disabled, ")
			mat.shader = unshadowed
		else:
			mat.shader = FINISH
		mat.set_shader_parameter("first_person",view)
		mat.set_shader_parameter("detail",Look.DETAIL)
		mat.set_shader_parameter("detail_normal",Look.DETAIL_NORMAL)
		materials[view] = mat
	if meshes.has(part):
		var instance := MeshInstance3D.new()
		instance.mesh = meshes[part]
		instance.material_override = materials[view]
		parent.add_child(instance)
		return
	var piece = new()
	piece.scale = .001
	match part:
		Part.FRAME: piece.pistol_frame()
		Part.SLIDE: piece.pistol_slide()
		Part.PISTOL_MAG: piece.magazine(true)
		Part.RECEIVER: piece.rifle()
		Part.BOLT: piece.bolt()
		Part.RIFLE_MAG: piece.magazine(false)
		Part.SMG: piece.smg()
		Part.SIDE_MAG: piece.side_mag()
		Part.SMG_BOLT: piece.smg_bolt()
		Part.SHOTGUN: piece.shotgun()
		Part.PUMP: piece.pump()
		Part.SHELL_CASE: piece.shotshell(Vector3.ZERO,Vector3.BACK)
		Part.SNIPER: piece.sniper()
		Part.SNIPER_MAG: piece.sniper_mag()
		Part.SNIPER_BOLT: piece.sniper_bolt()
		Part.LAUNCHER: piece.launcher()
		Part.ROCKET: piece.rocket(false)
		Part.MISSILE: piece.rocket(true)
		Part.REPEATER: piece.repeater()
		Part.CELL: piece.cell()
		Part.SEEKER: piece.seeker()
		Part.RACK: piece.rack()
		Part.SHARD: piece.shard()
		Part.HILT: piece.hilt()
		Part.GRENADE: piece.grenade()
		Part.STICKY: piece.sticky()
	piece.attach(parent,materials[view],false)
	meshes[part] = parent.get_child(-1).mesh

func block(at: Vector3, size: Vector3, tint: Color, cut := 1.5, turn := Vector3.ZERO) -> void:
	slab(at,size,tint,turn,Vector2.ONE,Vector2.ZERO,cut)

# Joined cross-sections give the slide and receiver their changing shoulder,
# taper and end bevels. Rows contain Z, half width, underside and crown.
func casing(rows: Array, tint: Color) -> void:
	var previous := PackedVector3Array()
	for r in rows.size():
		var row: Array = rows[r]
		var z: float = row[0]
		var w: float = row[1]
		var low: float = row[2]
		var high: float = row[3]
		var h := high-low
		var points := PackedVector3Array([
			Vector3(-w*.80,low,z),Vector3(w*.80,low,z),Vector3(w,low+h*.11,z),
			Vector3(w,high-h*.31,z),Vector3(w*.83,high-h*.15,z),Vector3(w*.52,high,z),
			Vector3(-w*.52,high,z),Vector3(-w*.83,high-h*.15,z),Vector3(-w,high-h*.31,z),
			Vector3(-w,low+h*.11,z)])
		if r == 0 or r == rows.size()-1:
			var end := []
			for v in points: end.append([v,Vector3.FORWARD if r == 0 else Vector3.BACK])
			_patch(end,tint)
		if r > 0:
			for i in points.size():
				var j := (i+1)%points.size()
				var n := (points[j]-points[i]).cross(points[i]-previous[i]).normalized()
				var edge := 1.0 if r == 1 or r == rows.size()-1 else 0.0
				_patch([[previous[i],n],[points[i],n],[points[j],n],[previous[j],n]],tint,edge)
		previous = points

# Turn a profile of [axial position, radius] pairs. Return along the inside
# of the profile for hollow bezels, scope rings and the recessed bore.
func turned(at: Vector3, profile: Array, tint: Color, axis := Vector3.BACK, sides := 24) -> void:
	var frame := Basis(Quaternion(Vector3.BACK,axis))
	for k in range(0,profile.size()-2,2):
		var z: float = profile[k]
		var radius: float = profile[k+1]
		var dz: float = profile[k+2]-z
		var dr: float = profile[k+3]-radius
		for i in sides:
			var quad := []
			for j: int in [i,i+1]:
				var radial := frame*Vector3(cos(j*TAU/sides),sin(j*TAU/sides),0)
				var n := (radial*dz-axis*dr).normalized()
				var a := at+axis*z+radial*radius
				var b := a+axis*dz+radial*dr
				if radius > 0 or j == i: quad.append([a,n])
				if radius+dr > 0 or j == i: quad.append([b,n])
			if quad.size() == 4: quad = [quad[0],quad[1],quad[3],quad[2]]
			_patch(quad,tint,1.0 if absf(dr*dz) > 0 else 0.0)

func pin(at: Vector3, axis: Vector3, r := 5.0) -> void:
	turned(at,[-2,0,-2,r,0,r,1,r*.77,1,0],STEEL,axis,12)
	turned(at,[1,0,1,r*.51,1.3,r*.51,1.3,0],RECESS,axis,6)

# Stencilled model marks. Each stroke lies just above its panel.
func stamp(at: Vector3, right: Vector3, up: Vector3, model: String) -> void:
	var strokes := [[0,0,2.5,8],[2.5,8,5,0],[1,3,4,3],
		[7,0,7,8],[7,8,10.5,8],[10.5,8,11.5,6],[11.5,6,10.5,4],[7,4,10.5,4],[10.5,4,12,2],[12,2,11,0],[11,0,7,0],[14,4,17,4]]
	# Seven-segment type cut into the same stencil as the AB prefix.
	const SEGMENTS := [[0,8,5,8],[5,8,5,4],[5,4,5,0],[5,0,0,0],[0,0,0,4],[0,4,0,8],[0,4,5,4]]
	const DIGITS := [63,6,91,79,102,109,125,7,127,111]
	for i in model.length():
		var offset := 19+i*8
		if model[i] == "1":
			strokes += [[offset,6,offset+2,8],[offset+2,8,offset+2,0]]
			continue
		if model.begins_with("1"): offset -= 3
		for j in SEGMENTS.size():
			if DIGITS[int(model[i])] & (1<<j):
				var seg: Array = SEGMENTS[j]
				strokes.append([offset+seg[0],seg[1],offset+seg[2],seg[3]])
	var n := right.cross(up).normalized()
	for line in strokes:
		var a: Vector3 = at+right*line[0]+up*line[1]
		var b: Vector3 = at+right*line[2]+up*line[3]
		var width := n.cross(b-a).normalized()*.63
		_patch([[a-width,n],[b-width,n],[b+width,n],[a+width,n]],Color("#adb1a57f"))

func magazine(pistol: bool) -> void:
	var width := 43 if pistol else 56
	var depth := 59 if pistol else 75
	block(Vector3.ZERO,Vector3(width,106,depth),OXIDE,4)
	for side in [-1,1]:
		for i in [-1,1]:
			block(Vector3(side*width*.5,-2,i*depth*.24),Vector3(3,83,7),SLATE,1)
	block(Vector3(0,-54,0),Vector3(69 if pistol else 63,16,87),GRIP,3)
	block(Vector3(0,-48,0),Vector3(width+6,4,depth+5),STEEL,1)
	block(Vector3(0,50,0),Vector3(23,13,depth-8),Color("#b19158"),4)

# The glass and surround sit in the same tilted plane as the live round count.
func bezel(screen: Dictionary) -> void:
	var at: Vector3 = screen.at
	var width: float = screen.width
	var height: float = screen.height
	var turn := Vector3(screen.tilt,0,0)
	var normal := Basis.from_euler(turn).z
	block(at-normal*8,Vector3(width+12,height+11,14),OXIDE,3,turn)
	block(at-normal*3,Vector3(width+5,height+5,6),BLACK,1.6,turn)
	block(at,Vector3(width,height,1.5),Color("#06151e"),.65,turn)
	for side in [-1,1]:
		pin(at+Vector3.RIGHT*side*(width*.5+3.2)-normal*1.5,normal,1.7)
		for i in 3:
			var tick := Vector3(side*(width*.5-4),height*(i-1)*.19,1)
			block(at+Basis.from_euler(turn)*tick,Vector3(3,.8,.5),STEEL,.1,turn)

func pistol_frame() -> void:
	# Full-length dust cover and a separate barrel that stays put as the slide cycles.
	casing([[-290,26,-43,-15],[-286,32,-48,-10],[-235,34,-49,-10],[-123,37,-55,-10],
		[-88,37,-55,-10],[44,36,-46,-10],[64,30,-36,-12],[68,26,-33,-16]],SLATE)
	block(Vector3(0,-9,-110),Vector3(63,10,335),BLACK,2)
	turned(Vector3(0,22,0),[-327,11,-327,19,-324,22,-311,22,-309,20,-91,20],STEEL)
	turned(Vector3(0,22,0),[-263,20,-260,22,-255,22,-252,20],OXIDE)
	turned(Vector3(0,22,0),[-306,0,-306,12,-327,12,-328,14,-328,17,-326,18],RECESS)
	turned(Vector3(0,-26,0),[-292,0,-292,12,-289,15,-267,15],OXIDE)
	turned(Vector3(0,-26,0),[-293,0,-293,7,-290,8],BLACK)
	block(Vector3(0,-51,-205),Vector3(42,9,136),BLACK,2)
	for i in 7:
		block(Vector3(0,-56,-258+17*i),Vector3(50,5,10),OXIDE,1)
	# The stationary chamber sits in a cutout in the moving slide.
	block(Vector3(0,33,-125),Vector3(57,58,87),STEEL,7)
	block(Vector3(0,20,-83),Vector3(44,42,92),OXIDE,5)
	block(Vector3(0,62,-121),Vector3(19,1,58),OXIDE,.4)
	for side: int in [-1,1]:
		var axis := Vector3.RIGHT*side
		block(Vector3(side*34,-26,-208),Vector3(5,15,136),OXIDE,2)
		for i in 3:
			block(Vector3(side*37,-25,-263+i*20),Vector3(3,9,12),BLACK,1)
		pin(Vector3(side*37,-31,-81),axis,6)
		pin(Vector3(side*37,-27,21),axis,5)
		block(Vector3(side*38,-28,-19),Vector3(9,12,52),STEEL,2)
		for i in 5:
			block(Vector3(side*43,-28,-11+i*4),Vector3(2,9,2),OXIDE,.5)
	# Raked backstrap, palm swells and textured heel.
	slab(Vector3(0,-96,13),Vector3(61,110,86),GRIP,Vector3.ZERO,Vector2(.91,.90),Vector2(0,-14),8)
	for side in [-1,1]:
		block(Vector3(side*29,-98,8),Vector3(6,85,64),BLACK,2,Vector3(-.14,0,0))
		for i in 8:
			block(Vector3(side*32,-66-i*9,4+i),Vector3(3,4,53),GRIP,1,Vector3(.14,0,0))
	block(Vector3(0,-74,-103),Vector3(20,54,14),OXIDE,3,Vector3(-.40,0,0))
	block(Vector3(0,-98,-62),Vector3(20,10,74),OXIDE,2)
	block(Vector3(0,-70,-58),Vector3(9,36,11),STEEL,3,Vector3(.32,0,0))

func pistol_slide() -> void:
	# High shoulders at the muzzle, a lower waist over the chamber and a broad rear cap.
	casing([[-311,39,-5,61],[-305,46,-8,69],[-259,46,-8,69],[-224,41,-8,58],
		[-171,41,-8,58],[-166,39,-6,55]],ALLOY)
	casing([[-94,39,-6,54],[-90,42,-8,59],[-58,44,-8,65],[32,44,-8,65],
		[46,41,-6,61],[50,37,-3,57]],ALLOY)
	block(Vector3(0,1,-128),Vector3(81,18,95),OXIDE,2)
	block(Vector3(-34,24,-128),Vector3(16,58,94),ALLOY,3)
	block(Vector3(-42,28,-128),Vector3(3,22,70),SLATE,1)
	stamp(Vector3(-43.7,23,-148),Vector3.BACK*1.35,Vector3.UP*1.25,"12")
	block(Vector3(35,10,-128),Vector3(12,20,93),SLATE,2)
	# Axial grooves, cocking serrations, external extractor and shoulder bevels.
	for side: int in [-1,1]:
		block(Vector3(side*40,4,-129),Vector3(5,12,284),SLATE,1)
		block(Vector3(side*46,22,-279),Vector3(3,23,45),SLATE,1)
		for i in 3:
			block(Vector3(side*48,22,-294+i*13),Vector3(2,17,6),BLACK,1,Vector3(-.24,0,0))
		for i in 8:
			block(Vector3(side*44,23,-49+i*10),Vector3(4,46,4),OXIDE,1,Vector3(-.30,0,0))
		for i in 5:
			block(Vector3(side*37,50,-38+i*12),Vector3(4,17,5),SLATE,1,Vector3(-.26,0,side*.61))
		block(Vector3(side*34,18,49),Vector3(11,35,7),SLATE,2)
		pin(Vector3(side*43,25,-72),Vector3.RIGHT*side,4)
		pin(Vector3(side*34,29,53),Vector3.BACK,3.5)
		block(Vector3(side*32,15,53),Vector3(4,13,3),OXIDE,1)
		block(Vector3(side*34,7,51),Vector3(4,8,3),STEEL,.8)
	block(Vector3(43,27,-111),Vector3(6,11,53),OXIDE,1)
	block(Vector3(45,26,-131),Vector3(4,8,11),AMBER,1)
	# Shrouded three-dot sights leave a clear notch on the centre line.
	block(Vector3(0,69,-280),Vector3(23,6,39),OXIDE,1)
	block(Vector3(0,77,-282),Vector3(8,13,17),BLACK,1)
	turned(Vector3(0,78,-273),[-2,3,0,3,0,0],Color("#ffb34f40"),Vector3.BACK,12)
	block(Vector3(0,64,14),Vector3(68,9,37),OXIDE,2)
	for side in [-1,1]:
		slab(Vector3(side*20,74,20),Vector3(21,17,25),OXIDE,Vector3.ZERO,Vector2(.72,.77),Vector2.ZERO,2)
		turned(Vector3(side*17,74,33),[-4,4,0,4,0,0],STEEL,Vector3.BACK,12)
		turned(Vector3(side*17,74,33.5),[-2,2.4,0,2.4,0,0],DOT,Vector3.BACK,12)
		pin(Vector3(side*28,68,5),Vector3.UP,3)
		for i in 4:
			block(Vector3(side*20,57-i*2,49),Vector3(10,1,3),OXIDE,.3)
	block(Vector3(0,64,-33),Vector3(27,4,46),SLATE,1)
	block(Vector3(0,9,53),Vector3(27,19,7),OXIDE,2)
	block(Vector3(0,5,57),Vector3(12,5,2),BLACK,.6)
	bezel(PISTOL_SCREEN)

func rifle() -> void:
	# A continuous steel action carries separate cast upper and lower shells.
	casing([[-407,28,-25,37],[-402,37,-30,42],[-260,44,-30,46],
		[108,50,-34,45],[116,47,-28,42]],OXIDE)
	casing([[-352,37,4,39],[-346,44,1,45],[-295,48,1,61],
		[-105,48,1,61],[-75,51,1,58],[84,51,1,58],[89,47,5,53]],SHELL)
	casing([[-332,42,-58,-10],[-327,52,-64,-6],[-238,57,-64,-6],
		[-98,57,-60,-6],[-64,59,-55,-6],[84,59,-55,-6],[90,55,-51,-10]],SLATE)
	# Shoulder stock and a stepped cheek rest below the instrument.
	casing([[62,48,-55,32],[70,55,-64,39],[161,55,-67,42],
		[206,51,-79,40],[224,52,-81,39],[228,49,-77,36]],ALLOY)
	casing([[108,38,24,39],[114,47,23,49],[175,47,23,49],[213,43,21,43],[217,41,25,39]],GRIP)
	block(Vector3(0,49,146),Vector3(44,4,51),BLACK,1)
	stamp(Vector3(-16,51.25,150),Vector3.RIGHT,Vector3.FORWARD,"36")
	for i in 4:
		block(Vector3(0,48-i*1.3,179+i*9),Vector3(47,3,4),BLACK,1)
	casing([[219,47,-78,35],[225,55,-85,41],[244,55,-85,41],[251,49,-79,34]],BLACK)
	for i in 7:
		block(Vector3(0,-66+i*14,250),Vector3(85,6,5),GRIP,1)
	for side: int in [-1,1]:
		var axis := side*Vector3.RIGHT
		block(Vector3(side*53,-13,148),Vector3(8,61,111),SLATE,3)
		block(Vector3(side*57,-13,146),Vector3(4,46,89),GRIP,1)
		for i in 5:
			block(Vector3(side*60,-12,113+i*15),Vector3(3,39,6),BLACK,1,Vector3(.29,0,0))
		pin(Vector3(side*56,1,88),axis,6)
		pin(Vector3(side*53,-37,204),axis,6)
		# Selector, takedown pins, service panel and recessed upper channel.
		block(Vector3(side*60,-28,4),Vector3(5,32,127),ALLOY,2)
		pin(Vector3(side*63,-29,-41),axis,8)
		pin(Vector3(side*63,-28,54),axis,5)
		block(Vector3(side*64,-23,-28),Vector3(6,9,31),OXIDE,1.5,Vector3(-.38,0,0))
		block(Vector3(side*65,-15,-16),Vector3(6,4,5),AMBER,1)
		block(Vector3(side*51,16,-1),Vector3(5,21,130),SLATE,1.6)
		block(Vector3(side*54,16,-7),Vector3(3,13,98),OXIDE,1)
		for i in 3:
			block(Vector3(side*56,16,13+i*10),Vector3(1,11,4),AMBER,.4,Vector3(.42,0,0))
		for z in [-261,-183,61]:
			pin(Vector3(side*(51 if z == 61 else 48),22,z),axis,5)
		block(Vector3(side*49,19,-108),Vector3(4,26,96),RECESS,1)
		# Split handguard with angled cooling slots.
		block(Vector3(side*54,-32,-195),Vector3(9,41,148),GRIP,3)
		for i in 7:
			block(Vector3(side*59,-31,-250+18*i),Vector3(4,33,9),BLACK,1,Vector3(.45,0,0))
		for i in 4:
			block(Vector3(side*48,20,-244+i*14),Vector3(4,17,7),OXIDE,1,Vector3(.45,0,0))
	stamp(Vector3(-55.65,12,-49),Vector3.BACK*1.45,Vector3.UP,"36")
	slab(Vector3(0,-108,-12),Vector3(49,115,62),BLACK,Vector3.ZERO,Vector2(.92,.91),Vector2(0,-17),7)
	block(Vector3(0,-82,-102),Vector3(19,57,11),OXIDE,2,Vector3(-.32,0,0))
	block(Vector3(0,-108,-67),Vector3(19,9,65),OXIDE,2)
	block(Vector3(0,-76,-63),Vector3(9,31,10),STEEL,2,Vector3(.28,0,0))
	block(Vector3(0,-62,124),Vector3(86,27,105),OXIDE,5)
	fore_end()
	optic()
	# The counter sits in a sloped armoured plinth at the back of the rail.
	slab(Vector3(0,54,81),Vector3(103,66,93),SLATE,Vector3.ZERO,Vector2(.86,.55),Vector2(0,-13),5)
	bezel(RIFLE_SCREEN)
	for side in [-1,1]:
		block(Vector3(side*47,66,86),Vector3(9,54,54),ALLOY,3,Vector3(-.65,0,0))
		pin(Vector3(side*52,68,85),Vector3.RIGHT*side,5)

func bolt() -> void:
	block(Vector3(-4,-9,-7),Vector3(18,20,59),STEEL,2)
	block(Vector3(3,-3,-7),Vector3(12,13,37),OXIDE,2)
	for i in 4:
		block(Vector3(9,-3,-18+i*7),Vector3(3,11,3),GRIP,1)

func fore_end() -> void:
	casing([[-458,35,-49,34],[-453,44,-56,42],[-392,46,-58,43],
		[-344,48,-59,41],[-337,44,-55,36]],ALLOY)
	block(Vector3(0,-56,-388),Vector3(57,15,130),GRIP,3)
	for side in [-1,1]:
		for i in 5:
			block(Vector3(side*46,-11,-436+i*17),Vector3(6,43,10),BLACK,1.5,Vector3(.39,0,0))
		pin(Vector3(side*44,-17,-448),Vector3.RIGHT*side,4)
	block(Vector3(0,43,-415),Vector3(27,14,43),OXIDE,2)
	block(Vector3(0,56,-431),Vector3(13,22,13),STEEL,2)
	var bore := Vector3(0,13,0)
	turned(bore,[-608,10,-608,19,-604,23,-533,23,-530,18,-472,18,-468,28,-450,28],OXIDE)
	turned(bore,[-566,0,-566,10,-608,10,-608,13],RECESS)
	for i in 3:
		turned(bore,[-601+i*22,22,-599+i*22,28,-589+i*22,28,-587+i*22,22],ALLOY)
	turned(bore,[-511,18,-508,23,-493,23,-490,18],STEEL)
	for side in [-1,1]:
		for i in 3:
			block(Vector3(side*23,13,-583+i*22),Vector3(2,18,9),RECESS,1)

func optic() -> void:
	# Cantilever, crossbolts and a short toothed rail.
	for z in [-225,2]:
		var rake := 1 if z < -100 else -1
		slab(Vector3(0,74,z),Vector3(73,38,62),ALLOY,Vector3.ZERO,Vector2(.82,.78),Vector2(0,rake*26),4)
		for side in [-1,1]:
			pin(Vector3(side*35,68,z+rake*8),Vector3.RIGHT*side,6)
	block(Vector3(0,92,-108),Vector3(60,14,273),OXIDE,2)
	for i in 18:
		block(Vector3(0,101,-234+i*15),Vector3(66,7,10),SLATE,1.5)
	var center := Vector3(0,143,0)
	turned(center,[-248,32,-248,41,-245,45,-200,45,-183,31,-40,31,-29,37,
		15,37,19,34,19,29,8,29],OXIDE,Vector3.BACK,40)
	for z in [-166,-58]:
		block(Vector3(0,111,z),Vector3(64,19,33),SLATE,3)
		turned(center,[z-14,30,z-12,37,z+12,37,z+14,30],ALLOY,Vector3.BACK,32)
		for side in [-1,1]:
			block(Vector3(side*34,127,z),Vector3(10,27,26),OXIDE,2)
			pin(Vector3(side*40,128,z),Vector3.RIGHT*side,6)
	# Knurled elevation and windage caps.
	for axis in [Vector3.UP,Vector3.RIGHT,Vector3.LEFT]:
		var at: Vector3 = center+Vector3.FORWARD*110
		turned(at,[22,19,31,19,34,16,38,16,40,19,49,19,51,17,51,0],SLATE,axis)
		turned(at,[35,16,35,17,37,17,37,16],STEEL,axis)
		pin(at+axis*51,axis,6)
		for i in 16:
			var frame := Basis(Quaternion(Vector3.UP,axis))*Basis(Vector3.UP,TAU*i/16)
			block(at+axis*45+frame.z*19,Vector3(3,9,2),GRIP,.6,frame.get_euler())
	turned(center,[-238,44,-236,46,-229,46,-227,44],ALLOY)
	turned(center,[-215,44,-214,46,-211,46,-210,44],AMBER)
	turned(center,[-29,36,-26,41,-7,41,-4,36],GRIP,Vector3.BACK,40)
	for i in 36:
		var angle := TAU*i/36
		block(center+Vector3(41*cos(angle),41*sin(angle),-17),Vector3(2,4,17),BLACK,.6,Vector3(0,0,angle))
	turned(center,[0,37,3,42,23,42,26,39,26,32,24,30,10,30],BLACK,Vector3.BACK,40)
	turned(center,[18,30,20,31,21,30,21,28,18,28],STEEL,Vector3.BACK,40)
	lens(center+Vector3.BACK*13,30,1)
	lens(center+Vector3.FORWARD*238,35,-1)

func lens(at: Vector3, radius: float, side: int) -> void:
	for i in 40:
		for j in [-1,i+1,i]:
			var xy := Vector3.ZERO if j == -1 else Vector3(cos(TAU*j/40),side*sin(TAU*j/40),0)
			surface.set_color(GLASS)
			surface.set_uv(Vector2(xy.x,xy.y)*.5+Vector2(.5,.5))
			surface.set_normal((xy*.38+Vector3.BACK*side).normalized())
			surface.add_vertex((at+xy*radius)*scale)

# A bar in an arbitrary plane, with its width measured across the join.
func bar(a: Vector3, b: Vector3, width: float, height: float, tint: Color, cut := 2.0) -> void:
	var axis := (b-a).normalized()
	var frame := Basis.looking_at(axis,Vector3.UP if absf(axis.y) < .99 else Vector3.RIGHT)
	block((a+b)*.5,Vector3(width,height,a.distance_to(b)),tint,cut,frame.get_euler())

func trigger_group(z: float, tint: Color, guard := 115) -> void:
	slab(Vector3(0,-101,z),Vector3(61,124,78),GRIP,Vector3.ZERO,Vector2(.93,.94),Vector2(0,-19),7)
	for s: int in [-1,1]:
		block(Vector3(s*30,-110,z-7),Vector3(6,84,56),tint,2,Vector3(-.16,0,0))
		for i in 5:
			block(Vector3(s*33,-94-i*11,z-9+i),Vector3(3,5,44),BLACK,1,Vector3(.1,0,0))
	bar(Vector3(0,-49,z-guard),Vector3(0,-104,z-guard+14),19,11,OXIDE)
	block(Vector3(0,-104,z-guard*.5-12),Vector3(19,10,guard-45),OXIDE)
	block(Vector3(0,-73,z-guard*.5-7),Vector3(10,38,11),STEEL,2,Vector3(.27,0,0))

func instrument(screen: Dictionary, tint: Color) -> void:
	var at: Vector3 = screen.at
	var tilt: float = screen.tilt
	var width: float = screen.width
	slab(at-Vector3(0,18,19),Vector3(width+24,56,64),tint,Vector3.ZERO,Vector2(.85,.66),Vector2(0,-11),5)
	bezel(screen)
	for s: int in [-1,1]:
		var edge := at+Vector3(s*(width*.5+9),-5,-9)
		block(edge,Vector3(9,screen.height+17,24),tint,3,Vector3(tilt,0,0))
		pin(edge+Vector3.RIGHT*s*5,Vector3.RIGHT*s,4)

# SMG. Side feed, folding stock hinge and an enclosed front sight.
func smg() -> void:
	var paint := Color("#687268bf")
	casing([[-263,37,-43,39],[-256,49,-53,51],[-184,52,-53,56],
		[-76,52,-56,56],[-54,55,-56,58],[43,55,-53,58],[53,49,-48,52]],paint)
	trigger_group(18,SLATE)
	block(Vector3(0,-73,-179),Vector3(95,44,140),GRIP,6)
	for i in 7:
		block(Vector3(0,-78,-122-i*19),Vector3(97,34,8),BLACK,2)
	turned(Vector3(0,8,0),[-416,10,-416,22,-411,27,-389,27,-386,24,-363,24,-356,35,-262,35,-256,30,-238,30],OXIDE)
	turned(Vector3(0,8,0),[-390,0,-390,11,-416,11,-416,14],RECESS)
	for i in 5:
		turned(Vector3(0,8,-279-i*17),[-5,35,-3,38,4,38,6,35],SLATE)
	block(Vector3(0,44,-328),Vector3(31,22,39),OXIDE)
	turned(Vector3(0,66,-328),[-8,14,-8,19,8,19,8,14,-8,14],SLATE)
	block(Vector3(0,58,-327),Vector3(5,18,6),STEEL)
	block(Vector3(0,66,-323),Vector3(4,5,2),LAMP,.5)
	block(Vector3(0,55,-139),Vector3(39,8,211),OXIDE)
	for i in 13:
		block(Vector3(0,61,-233+i*15),Vector3(48,6,9),SLATE,1)
	for s: int in [-1,1]:
		var axis := Vector3.RIGHT*s
		block(Vector3(52*s,19,-128),Vector3(5,22,221),OXIDE)
		for i in 4:
			block(Vector3(s*55,20,-224+15*i),Vector3(3,17,8),BLACK,1,Vector3(.36,0,0))
		block(Vector3(s*56,-12,13),Vector3(11,66,57),SLATE,4)
		turned(Vector3(s*60,-4,16),[0,0,0,23,6,23,9,20,9,0],GRIP,axis)
		pin(Vector3(s*69,-4,16),axis,10)
		bar(Vector3(s*62,8,16),Vector3(s*62,27,-198),9,10,STEEL)
		pin(Vector3(s*56,21,-155),axis)
		pin(Vector3(s*55,-31,-62),axis)
	block(Vector3(-56,-12,-140),Vector3(18,55,81),OXIDE,4)
	block(Vector3(54,32,-63),Vector3(7,23,121),RECESS,2)
	block(Vector3(0,-10,54),Vector3(85,71,14),OXIDE,5)
	block(Vector3(0,-9,62),Vector3(65,55,10),GRIP,3)
	for i in 4: block(Vector3(0,-26+i*11,67),Vector3(48,4,3),BLACK,.8)
	for s in [-1,1]: pin(Vector3(s*36,17,62),Vector3.BACK)
	block(Vector3(-54,-25,-57),Vector3(5,18,60),SLATE,1)
	stamp(Vector3(-57,-30,-80),Vector3.BACK*1.45,Vector3.UP*1.3,"32")
	instrument(SMG_SCREEN,paint)

func side_mag() -> void:
	block(Vector3.ZERO,Vector3(116,49,64),SLATE,4)
	block(Vector3(-57,0,0),Vector3(14,57,73),GRIP,3)
	block(Vector3(-65,0,0),Vector3(5,39,55),OXIDE)
	block(Vector3(-5,24,0),Vector3(78,3,27),BLACK,1)
	for i in 7:
		turned(Vector3(-37+i*11,22,0),[-11,0,-11,5,9,5,11,3,11,0],BRASS,Vector3.BACK,10)
	for i in 3:
		block(Vector3(-39+i*26,0,32),Vector3(11,39,5),GRIP)
	block(Vector3(-55,25,0),Vector3(6,7,46),AMBER,1)

func smg_bolt() -> void:
	block(Vector3.ZERO,Vector3(16,21,66),STEEL,3)
	turned(Vector3(0,0,-16),[0,9,19,9,21,12,32,12,34,9,34,0],OXIDE,Vector3.RIGHT)
	pin(Vector3(34,0,-16),Vector3.RIGHT)

# Shotgun. Phosphated steel, a bronze action and a ribbed sliding fore-end.
const BRONZE := Color("#895534bf")

func shotshell(at: Vector3, axis: Vector3) -> void:
	turned(at,[-35,0,-35,13,-33,16,16,16],RED,axis,16)
	turned(at,[14,16,15,17,28,17,29,18,32,18,32,0],BRASS,axis,16)
	turned(at,[32,5,33,5,33,0],OXIDE,axis,12)
	turned(at,[-36,0,-36,9,-35,10],Color("#59241fbf"),axis,12)

func shotgun() -> void:
	casing([[-194,49,-57,54],[-186,58,-69,65],[-136,61,-69,67],
		[88,61,-69,67],[119,53,-61,55],[124,47,-57,50]],ALLOY)
	trigger_group(39,BRONZE)
	casing([[84,37,-78,-5],[90,43,-87,4],[140,39,-93,14],[212,47,-99,22],
		[259,49,-103,22],[265,44,-98,16]],BRONZE)
	casing([[246,46,-100,17],[252,52,-106,25],[277,52,-106,25],[284,46,-101,20]],GRIP)
	block(Vector3(0,16,200),Vector3(68,24,119),GRIP,5,Vector3(-.07,0,0))
	for i in 6:
		block(Vector3(0,25+i,158+16*i),Vector3(61,7,7),BLACK,1,Vector3(-.07,0,0))
	var bore := Vector3(0,32,0)
	turned(bore,[-685,23,-685,37,-681,43,-654,43,-649,34,-171,34],OXIDE)
	turned(bore,[-615,0,-615,24,-686,24,-686,27],RECESS)
	turned(bore,[-653,33,-650,38,-643,38,-641,33],STEEL)
	turned(Vector3(0,-42,0),[-615,0,-615,29,-611,34,-591,34,-588,27,-173,27],SLATE)
	pin(Vector3(0,-42,-616),Vector3.FORWARD,12)
	block(Vector3(0,-6,-562),Vector3(44,62,34),OXIDE,4)
	# Open heat shield. The barrel is visible through each slot.
	for i in 9:
		var z := -215-i*46
		for s: int in [-1,1]:
			bar(Vector3(s*42,39,z),Vector3(s*28,71,z),23,8,SLATE)
		block(Vector3(0,72,z),Vector3(60,8,23),SLATE)
	for s in [-1,1]:
		block(Vector3(s*41,39,-410),Vector3(10,25,436),OXIDE)
		pin(Vector3(s*61,25,77),Vector3.RIGHT*s,7)
		pin(Vector3(s*60,21,-144),Vector3.RIGHT*s,6)
		block(Vector3(s*47,39,-30),Vector3(13,10,217),OXIDE,2,Vector3(0,0,-s*.4))
		block(Vector3(s*50,63,9),Vector3(13,27,29),OXIDE,2)
		block(Vector3(s*50,71,24),Vector3(5,4,2),DOT,.5)
	block(Vector3(0,74,-625),Vector3(24,18,40),SLATE,3)
	turned(Vector3(0,86,-625),[-13,5,13,5,13,0],LAMP,Vector3.BACK,12)
	block(Vector3(61,12,-45),Vector3(6,41,117),RECESS,3)
	block(Vector3(64,12,-48),Vector3(4,33,96),STEEL)
	stamp(Vector3(-61.6,-51,-65),Vector3.BACK*1.7,Vector3.UP*1.4,"08")
	instrument(SHOTGUN_SCREEN,SLATE)

func pump() -> void:
	casing([[-93,42,-35,28],[-89,51,-42,36],[-57,52,-42,36],[68,52,-42,36],[89,45,-38,34],[93,41,-34,31]],BRONZE)
	for i in 7:
		var z := -70+i*22
		casing([[z-5,51,-41,31],[z-3,56,-46,35],[z+4,56,-46,35],[z+6,51,-41,31]],GRIP)
	for side in [-1,1]:
		block(Vector3(side*36,24,108),Vector3(9,12,223),STEEL,1)
		pin(Vector3(side*52,-6,-81),Vector3.RIGHT*side,5)

# Long-range rifle. Fluted barrel, squared brake and adjustable cheek piece.
func sniper() -> void:
	casing([[-384,37,-41,45],[-378,45,-49,52],[-273,52,-56,63],
		[-129,54,-60,63],[83,54,-60,63],[115,48,-53,55],[120,43,-50,50]],OLIVE)
	trigger_group(71,GRIP,81)
	block(Vector3(0,-68,-60),Vector3(76,34,126),SLATE,4)
	block(Vector3(0,-64,-259),Vector3(100,65,196),GRIP,5)
	for i in 7:
		block(Vector3(0,-66,-182-i*26),Vector3(106,66,12),BLACK,3)
	for s: int in [-1,1]:
		block(Vector3(s*53,-11,-253),Vector3(8,48,174),SLATE,3)
		for i in 6:
			block(Vector3(s*57,-10,-312+i*24),Vector3(4,30,12),RECESS,1,Vector3(.36,0,0))
		block(Vector3(s*54,-24,-19),Vector3(7,36,209),OLIVE,3)
		for z in [-121,42,85]:
			pin(Vector3(s*57,-21,z),Vector3.RIGHT*s,6)
		block(Vector3(s*54,16,-57),Vector3(5,33,111),OXIDE,2)
	turned(Vector3(-57,17,-63),[-40,0,-40,13,51,13,51,0],STEEL,Vector3.BACK,14)
	# The bolt needs room to lift and come back past the stock.
	block(Vector3(47,36,30),Vector3(17,29,158),BLACK,3)
	bar(Vector3(0,21,94),Vector3(0,22,323),41,38,SLATE,4)
	bar(Vector3(0,-33,93),Vector3(0,-93,331),39,38,OLIVE,4)
	block(Vector3(0,-29,328),Vector3(63,161,36),OXIDE,5)
	block(Vector3(0,-29,352),Vector3(73,172,30),GRIP,6)
	for z in [197,284]:
		turned(Vector3(0,0,z),[28,12,62,12],STEEL,Vector3.UP)
		pin(Vector3(-21,18,z),Vector3.LEFT)
	block(Vector3(0,57,241),Vector3(62,29,143),GRIP,6)
	for i in 5:
		block(Vector3(0,71,198+i*21),Vector3(48,4,10),BLACK)
	var bore := Vector3(0,13,0)
	turned(bore,[-951,11,-951,21,-946,24,-835,24,-824,29,-793,29,-789,24,-425,24,-421,32,-363,32],STEEL)
	turned(bore,[-910,0,-910,12,-952,12,-952,15],RECESS)
	for i in 10:
		var turn := TAU*i/10
		block(bore+Vector3(24*cos(turn),24*sin(turn),-607),Vector3(4,6,331),OXIDE,1,Vector3(0,0,turn))
	for i in 4:
		block(bore+Vector3(0,0,-939+i*31),Vector3(109,66,13),OXIDE,3)
	for s in [-1,1]:
		block(bore+Vector3(0,s*28,-893),Vector3(72,10,105),SLATE)
	# Long sunshade, focus collar, zero marks and exposed target turrets.
	var eye := Vector3(0,147,0)
	block(Vector3(0,62,-90),Vector3(62,11,306),OXIDE)
	turned(eye,[-331,47,-331,58,-327,61,-262,61,-212,34,12,34,38,46,
		93,46,99,41,99,35,75,35],OXIDE,Vector3.BACK,40)
	lens(eye+Vector3.FORWARD*313,51,-1)
	lens(eye+Vector3.BACK*83,38,1)
	turned(eye,[88,45,90,50,106,50,111,45,111,39,105,35,88,35],BLACK,Vector3.BACK,40)
	turned(eye,[96,35,98,36,99,34,99,33,96,33],BRASS,Vector3.BACK,40)
	for z in [-187,-14]:
		block(Vector3(0,88,z),Vector3(56,52,41),SLATE,4)
		turned(eye,[z-16,33,z-14,41,z+14,41,z+16,33],SLATE)
		for s in [-1,1]:
			pin(Vector3(s*28,82,z),Vector3.RIGHT*s,7)
			block(Vector3(s*36,147,z),Vector3(15,17,31),OXIDE)
	turned(eye,[29,38,34,48,69,48,72,45],GRIP,Vector3.BACK,36)
	for i in 32:
		var angle := PI*i/16
		block(eye+Vector3(48*cos(angle),48*sin(angle),51),Vector3(4,6,30),SLATE,1,Vector3(0,0,angle))
	turned(eye,[72,45,73,47,76,47,77,45],BRASS)
	for axis in [Vector3.UP,Vector3.LEFT,Vector3.RIGHT]:
		var at := eye+Vector3.FORWARD*102
		turned(at,[19,23,36,23,39,26,62,26,65,22,65,0],OXIDE,axis)
		turned(at,[48,26,49,28,58,28,59,26],GRIP,axis)
		pin(at+axis*65,axis,9)
		for i in 20:
			var frame := Basis(Quaternion(Vector3.UP,axis))*Basis(Vector3.UP,TAU*i/20)
			block(at+axis*43+frame.z*26,Vector3(1.6,8 if i%5==0 else 4,1),SHELL,.2,frame.get_euler())
	stamp(Vector3(-58,-29,-65),Vector3.BACK*1.9,Vector3.UP*1.65,"04")
	instrument(SNIPER_SCREEN,OLIVE)

func sniper_bolt() -> void:
	turned(Vector3.ZERO,[-77,0,-77,14,9,14,14,10,14,0],STEEL)
	bar(Vector3.ZERO,Vector3(80,-20,11),16,16,STEEL)
	var end := Vector3(83,-20,11)
	turned(end,[-17,8,-11,17,13,19,20,12,20,0],GRIP,Vector3.RIGHT)
	for i in 4:
		turned(end,[-8+i*6,16,-7+i*6,20,-4+i*6,20,-3+i*6,16],OXIDE,Vector3.RIGHT)

func sniper_mag() -> void:
	block(Vector3.ZERO,Vector3(55,97,100),OXIDE,5)
	for side in [-1,1]:
		for z in [-29,0,29]:
			block(Vector3(side*28,-2,z),Vector3(5,77,12),SLATE)
	block(Vector3(0,-48,0),Vector3(64,13,106),GRIP,3)
	turned(Vector3(0,47,0),[-49,1,-24,9,34,9,37,0],BRASS)

# Twin launcher. Heat shields clamp each tube individually, leaving the
# annular exhaust nozzles visible around their recessed ceramic vanes.
func launcher() -> void:
	for s: int in [-1,1]:
		var axis := Vector3.RIGHT*s
		var tube := Vector3(s*78,20,0)
		turned(tube,[-610,55,-610,69,-603,73,-566,73,-553,68,119,68,128,72,154,72,154,62],OLIVE,Vector3.BACK,32)
		turned(tube,[-674,0,-674,8,-663,19,-623,48,-610,51,-583,51],RED)
		turned(tube,[-615,51,-614,59,-604,59,-604,51],AMBER)
		for z in [-535,-393,-142,72]:
			turned(tube,[z-20,67,z-14,77,z+14,77,z+20,67],SLATE)
			block(tube+axis*73+Vector3(0,0,z),Vector3(18,41,31),GRIP)
			pin(tube+axis*83+Vector3(0,0,z),axis,8)
		for z in [-486,-462,27]:
			turned(tube,[z-6,68,z-6,69,z+6,69,z+6,68],Color("#cfa04dbf"))
		turned(tube,[108,68,115,76,163,76,176,69,176,61,169,55,124,55],OXIDE,Vector3.BACK,32)
		turned(tube,[156,75,159,78,166,78,168,75],STEEL,Vector3.BACK,32)
		turned(tube,[135,0,135,58,149,58,151,55,151,0],RECESS)
		turned(tube,[150,34,154,34,154,47,150,47],Color("#993c1640"))
		turned(tube,[149,0,149,28,167,22,171,15,171,0],SLATE)
		pin(tube+Vector3.BACK*171,Vector3.BACK,9)
		for i in 12:
			var angle := TAU*i/12
			var radial := Vector3(cos(angle),sin(angle),0)
			block(tube+radial*38+Vector3.BACK*159,Vector3(36,6,15),OXIDE,1,Vector3(.46,0,angle))
			if i%2 == 0:
				pin(tube+radial*65+Vector3.BACK*176,Vector3.BACK,4)
		block(tube+axis*67+Vector3(0,0,-263),Vector3(9,51,182),GRIP,3)
		for i in 6:
			block(tube+axis*72+Vector3(0,0,-323+i*24),Vector3(4,39,12),OLIVE,1,Vector3(.35,0,0))
	for z in [-393,-142,72]:
		block(Vector3(0,18,z),Vector3(138,141,36),OXIDE,4)
	trigger_group(18,OLIVE)
	block(Vector3(0,-80,-228),Vector3(79,67,151),GRIP,6)
	block(Vector3(0,88,-184),Vector3(60,29,578),OLIVE,5)
	for i in 12:
		block(Vector3(0,104,-410+i*29),Vector3(63,8,16),SLATE)
	# Hooded range finder to the left, clear of the reticle.
	block(Vector3(-86,93,-72),Vector3(69,21,151),OXIDE)
	block(Vector3(-86,127,-63),Vector3(67,64,155),SLATE,6)
	turned(Vector3(-86,127,0),[-148,24,-148,35,-143,37,-112,37],GRIP)
	lens(Vector3(-86,127,-145),26,-1)
	block(Vector3(-86,127,15),Vector3(55,46,9),BLACK)
	for i in 5:
		block(Vector3(-102+i*8,126,20),Vector3(5,8+i*4,2),LAMP,.5)
	stamp(Vector3(-107,159.6,-40),Vector3.RIGHT*1.3,Vector3.FORWARD*1.25,"02")
	for i in 4:
		block(Vector3(-120,124,-104+i*25),Vector3(4,36,11),BLACK)
	block(Vector3(0,35,119),Vector3(35,99,45),SLATE,3)
	for i in 3: block(Vector3(0,69-i*13,142),Vector3(21,7,3),AMBER)

func rocket(in_flight: bool) -> void:
	# The loose round is telescoped for the loading pose. Extend the body
	# and deploy the fins on the spinning projectile.
	var nose := Vector3.FORWARD*(170 if in_flight else 0)
	var tail := 170 if in_flight else 109
	turned(nose,[-119,0,-119,6,-75,44,-30,44],RED)
	turned(nose,[-31,44,-28,47,-14,47,-12,44],AMBER)
	turned(Vector3.ZERO,[nose.z-12,44,tail,44,tail+6,40,tail+6,0],OLIVE)
	for z in [nose.z+5,tail-24]:
		turned(Vector3.ZERO,[z-5,44,z-3,47,z+3,47,z+5,44],STEEL)
	turned(Vector3.BACK*tail,[-3,21,14,30,18,28,18,25,9,17,9,0],OXIDE)
	if in_flight:
		for i in 4:
			var angle := PI*(.25+i*.5)
			var turn := Basis(Vector3.BACK,angle)
			block(turn*Vector3(77,0,143),Vector3(88,8,83),SLATE,2,Vector3(0,-.24,angle))

# Lightning repeater. An induction coil is visible between insulated ribs.
func repeater() -> void:
	casing([[-368,49,-20,56],[-362,61,-32,68],[-320,60,-42,61],
		[-255,49,-59,32],[137,52,-58,34],[180,57,-54,49],[187,54,-47,45]],SLATE)
	trigger_group(18,SLATE)
	block(Vector3(0,-75,-231),Vector3(75,75,130),GRIP,6)
	turned(Vector3(0,23,0),[-328,39,-315,45,162,45,173,38],OXIDE)
	for i in 18:
		var z := -282+i*23
		turned(Vector3(0,23,z),[-7,44,-5,48,5,48,7,44],COPPER)
		if i%3 == 1: turned(Vector3(0,23,z),[7,44,8,46,12,46,13,44],ICE)
	for s: int in [-1,1]:
		var mirror := Vector3(s,1,1)
		var axis := Vector3.RIGHT*s
		block(Vector3(s*51,4,-87),Vector3(16,58,422),ALLOY,4)
		block(Vector3(s*59,0,-89),Vector3(3,17,393),BLACK)
		for i in 6:
			var z := -266+70*i
			bar(Vector3(51,21,z)*mirror,Vector3(22,68,z+16)*mirror,20,22,OXIDE)
			pin(Vector3(s*60,19,z),axis,6)
			block(Vector3(61,-1,z+27)*mirror,Vector3(4,6,44),ICE)
		var elbow := FORK_ELBOW*mirror
		var tip := FORK_TIP*mirror
		var reach := (tip-elbow).normalized()
		bar(FORK_BASE*mirror,elbow,43,46,ALLOY,5)
		bar(FORK_BASE*mirror+Vector3.UP*22,elbow+Vector3.UP*22,14,7,COPPER)
		turned(elbow,[-28,0,-28,24,-24,30,23,30,28,24,28,0],OXIDE,Vector3.UP)
		pin(elbow+Vector3.UP*28,Vector3.UP,13)
		bar(elbow,tip-reach*28,32,37,SLATE,5)
		turned(tip,[-61,15,-59,22,-26,22,-24,14,-12,14,-10,9,6,9],COPPER,reach)
		for j in 3:
			turned(tip,[-55+j*10,21,-54+j*10,24,-49+j*10,24,-48+j*10,21],OXIDE,reach)
		turned(tip,[-11,11,6,11,10,7,10,0],ICE,reach)
	turned(Vector3.ZERO,[123,44,138,66,171,66,181,59],ALLOY)
	turned(Vector3.ZERO,[149,66,151,68,162,68,164,66],BLACK)

# The complete cell comes free with the support hand on reload.
func cell() -> void:
	turned(Vector3.ZERO,[-84,0,-84,50,-68,61,26,61,39,53,39,0],OXIDE,Vector3.BACK,32)
	for z in [-46,-18,10]:
		turned(Vector3.ZERO,[z-6,61,z-4,64,z+4,64,z+6,61],ICE,Vector3.BACK,32)
	for i in 6:
		var angle := i*TAU/6
		block(Vector3(cos(angle)*62,sin(angle)*62,-12),Vector3(9,18,99),SLATE,2,Vector3(0,0,angle))
	turned(Vector3.ZERO,[19,61,22,68,36,68,42,61,42,45,39,42],ALLOY,Vector3.BACK,36)
	turned(Vector3.ZERO,[39,30,40,35,40,40,39,42],ICE,Vector3.BACK,36)
	turned(Vector3.ZERO,[38,0,38,26,44,22,44,0],BLACK)
	pin(Vector3(0,0,45),Vector3.BACK,12)
	for i in 6:
		pin(Vector3(cos(i*TAU/6)*54,sin(i*TAU/6)*54,42),Vector3.BACK,5)

# Crystal seeker. Recessed amethyst sockets and raised guards around a
# fixed rear cluster. The two rows of expendable shards sit on a removable tray.
const IRIS := Color("#685976bf")
const PEARL := Color("#a6a0afbf")

func seeker() -> void:
	casing([[-331,52,-37,43],[-326,76,-52,58],[-288,69,-61,45],
		[-59,62,-58,42],[69,58,-52,46],[115,67,-39,42],[215,52,-14,24],[228,46,-6,18]],IRIS)
	trigger_group(18,IRIS)
	block(Vector3(0,-67,-210),Vector3(93,31,147),GRIP,5)
	for s: int in [-1,1]:
		var axis := Vector3.RIGHT*s
		var mirror := Vector3(s,1,1)
		bar(Vector3(66,7,-306)*mirror,Vector3(60,19,59)*mirror,15,44,SLATE,4)
		bar(Vector3(75,9,-277)*mirror,Vector3(68,19,50)*mirror,4,7,VIOLET)
		for i in 5:
			var z := -274+i*66
			block(Vector3(s*(73-i),4,z),Vector3(13,68,33),IRIS,4,Vector3(-.51,0,0))
			pin(Vector3(s*(80-i),12,z-4),axis,6)
		bar(Vector3(56,18,45)*mirror,Vector3(42,106,140)*mirror,19,27,PEARL,4)
		bar(Vector3(42,106,140)*mirror,Vector3(48,18,224)*mirror,17,25,SLATE,3)
		bar(Vector3(42,115,147)*mirror,Vector3(48,29,229)*mirror,6,9,VIOLET)
		turned(Vector3(42,106,140)*mirror,[-14,0,-14,17,13,17,16,14,16,0],IRIS,axis)
		pin(Vector3(58,106,140)*mirror,axis,9)
	turned(Vector3.ZERO,[-345,37,-345,56,-334,72,-314,72],OXIDE)
	turned(Vector3.ZERO,[-348,28,-348,45,-343,46],VIOLET)
	for i in 3:
		var spoke := Vector3.UP.rotated(Vector3.BACK,TAU*i/3)
		bar(spoke*62+Vector3.FORWARD*319,spoke*39+Vector3.FORWARD*430,23,26,PEARL,4)
		block(spoke*40+Vector3.FORWARD*426,Vector3(15,15,17),VIOLET,3)
	for z in [83,129,177]:
		turned(Vector3(0,25,z),[-7,20,2,25,11,22,11,0],OXIDE,Vector3.UP,12)
		turned(Vector3(0,25,z),[9,23,13,23,13,18],VIOLET,Vector3.UP,12)

func rack() -> void:
	block(Vector3(0,-28,0),Vector3(109,22,244),OXIDE,5)
	for s in [-1,1]:
		block(Vector3(s*53,-19,0),Vector3(9,21,242),PEARL,2)
		for i in 5:
			var at := Vector3(s*27,-19,-97+i*48)
			turned(at,[0,22,13,22,16,19,16,0],SLATE,Vector3.UP,10)
			turned(at,[13,20,14,21,17,21,17,16],VIOLET,Vector3.UP,10)

# A cut gemstone with a raised shoulder, different lengths on alternating facets,
# and per-face normals to split the highlights as the weapon turns.
func shard() -> void:
	const JEWEL := Color("#cf69ff36")
	for i in 6:
		var rows := []
		for j: int in [i,i+1]:
			var angle := TAU*j/6
			var radial := Vector3(cos(angle),sin(angle),0)
			rows.append([radial*13,radial*19+Vector3.FORWARD*(28+j%2*10),radial*11+Vector3.FORWARD*(93-j%2*19)])
		var a: Array = rows[0]
		var b: Array = rows[1]
		for r in 2:
			tri(a[r],b[r],a[r+1],JEWEL)
			tri(b[r],b[r+1],a[r+1],JEWEL)
		tri(a[2],b[2],Vector3.FORWARD*131,JEWEL)
		tri(a[0],Vector3.BACK*18,b[0],JEWEL)

func hilt() -> void:
	var at := Vector3(0,-30,0)
	turned(at,[-135,26,106,26,112,32,133,32,144,23,144,0],GRIP)
	for i in 8:
		var z := -60+i*21
		turned(at,[z-6,25,z-4,29,z+5,29,z+7,25],OXIDE)
	turned(at,[115,32,118,35,126,35,129,32],ALLOY)
	turned(at,[140,24,144,24,145,20,145,14,141,14],ICE)
	pin(at+Vector3.BACK*144,Vector3.BACK,9)
	casing([[-157,39,-45,15],[-143,63,-57,29],[-96,74,-59,31],[-72,39,-45,12],[-66,36,-41,8]],SLATE)
	turned(Vector3(0,25,-113),[-4,23,5,25,10,23,10,0],OXIDE,Vector3.UP)
	turned(Vector3(0,35,-113),[0,13,2,15,2,21,0,22],ICE,Vector3.UP)
	pin(Vector3(0,36,-113),Vector3.UP,10)
	for s: int in [-1,1]:
		var mirror := Vector3(s,1,1)
		bar(Vector3(39,-16,-97)*mirror,Vector3(103,-12,-115)*mirror,51,65,ALLOY,6)
		bar(Vector3(98,-12,-112)*mirror,Vector3(131,-4,-193)*mirror,29,45,STEEL,5)
		bar(Vector3(100,12,-119)*mirror,Vector3(128,21,-186)*mirror,9,5,ICE)
		bar(Vector3(48,-14,-121)*mirror,Vector3(61,-4,-182)*mirror,16,34,OXIDE,3)
		pin(Vector3(86,21,-111)*mirror,Vector3.UP,8)
		block(Vector3(78,-7,-134)*mirror,Vector3(49,30,37),ICE,5)
		for i in 3:
			bar(Vector3(47+i*14,18,-84-i*4)*mirror,Vector3(48+i*14,18,-120-i*4)*mirror,7,5,OXIDE,1)

# Two dark caps and four claws around a core of plasma, which models.gd adds.
func sticky() -> void:
	for s in [-1,1]:
		turned(Vector3.ZERO,[34,86,40,95,66,80,88,50,97,20,97,0],SLATE,Vector3.UP*s,28)
		turned(Vector3.ZERO,[97,24,103,20,103,0],STEEL,Vector3.UP*s,20)
	for i in 4:
		var a := TAU*i/4
		block(Vector3(cos(a)*92,0,sin(a)*92),Vector3(16,84,30),OXIDE,4,Vector3(0,-a,0))

# A segmented shell with a continuous amber recognition band.
func grenade() -> void:
	turned(Vector3.ZERO,[-112,0,-110,33,-88,72,-54,96,-22,108,22,108,67,91,91,61,98,0],GRIP,Vector3.UP)
	turned(Vector3.ZERO,[-14,106,-13,115,13,115,14,106],Color("#ffad3440"),Vector3.UP,32)
	for s in [-1,1]:
		turned(Vector3.ZERO,[-22,107,-20,116,-13,116,-12,108],OXIDE,Vector3.UP*s,32)
		for i in 12:
			var a := TAU*i/12
			var rows := []
			for ring in [[22,114],[54,104],[82,82],[98,55]]:
				rows.append([ring[0]*s,ring[1],ring[1],0,a-.235,a+.235])
			shell(rows,6,OLIVE,Vector3.ZERO,0.0,4)
	turned(Vector3.ZERO,[88,51,100,55,111,46,111,0],SLATE,Vector3.UP)
	block(Vector3(0,112,0),Vector3(95,24,54),OXIDE,5)
	block(Vector3(14,125,0),Vector3(117,10,39),STEEL,2)
	bar(Vector3(68,125,0),Vector3(113,46,0),36,10,STEEL)
	pin(Vector3(-27,112,27),Vector3.BACK,10)
	turned(Vector3(-76,101,33),[-3,26,-3,32,3,32,3,26,-3,26],STEEL)
	bar(Vector3(-29,112,32),Vector3(-51,117,34),7,7,STEEL)
