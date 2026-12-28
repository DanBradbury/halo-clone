extends "res://player/soldier_mesh.gd".Piece
## One cached surface per independently animated part. Dimensions below are in
## millimetres in weapon space, with the muzzle along -Z and the sights on +Y.

const Look = preload("res://look/look.gd")
const FINISH := preload("res://look/firearm.gdshader")
enum Part { FRAME, SLIDE, PISTOL_MAG, RECEIVER, BOLT, RIFLE_MAG }
# The screen recess and its live label share the same position and tilt.
const PISTOL_SCREEN := {"at": Vector3(0,31,55), "tilt": -.25, "width": 43.0, "height": 27.0}
const RIFLE_SCREEN := {"at": Vector3(0,79,104), "tilt": -.64, "width": 76.0, "height": 43.0}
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
			for j in [i,i+1]:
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
func stamp(at: Vector3, right: Vector3, up: Vector3, pistol: bool) -> void:
	var strokes := [[0,8,2.5,0],[2.5,0,5,8],[7,0,7,8],[7,8,12,8],[7,4,11,4],[14,4,17,4]]
	if pistol:
		strokes += [[19,6,21,8],[21,8,21,0],[24,8,29,8],[29,8,29,4],[29,4,24,4],[24,4,24,0],[24,0,29,0]]
	else:
		strokes += [[19,8,24,8],[24,8,24,0],[19,4,24,4],[19,0,24,0],[27,8,32,8],[27,8,27,0],[27,0,32,0],[32,0,32,4],[32,4,27,4]]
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
	stamp(Vector3(-43.7,23,-148),Vector3.BACK*1.35,Vector3.UP*1.25,true)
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
	stamp(Vector3(-16,51.25,150),Vector3.RIGHT,Vector3.FORWARD,false)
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
	stamp(Vector3(-55.65,12,-49),Vector3.BACK*1.45,Vector3.UP,false)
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
