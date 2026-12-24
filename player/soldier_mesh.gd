extends RefCounted
## Geometry for rigid armor sections. Coordinates are relative to each moving joint.

const FABRIC := Color("#272c2d")
const RUBBER := Color("#1a1e20")
const STEEL := Color("#474e50")
const WEBBING := Color("#353a36")
const HARDWARE := Color("#666d69")
# Vertex alpha tags parts for the armour shader: .5 visor, .85 teal trim and emblem.
const VISOR := Color(.68, .47, .16, .5)
const GLASS_LIGHT := Color(.96, .76, .33, .5)
const TRIM := Color(.23, .65, .59, .85)
const ARMOR_SHADER := preload("res://look/armor.gdshader")

## Team paint carries the saturation; free-for-all colours are pulled toward the same earthy range.
static func paint_for(tint: Color) -> Color:
	return Color("#3a4040").lerp(tint,.88)

# Batch every plate on a joint into one mesh. The same vertex-color material
# shades the underlayer, colored ceramic and contrasting fittings.
static var material: ShaderMaterial
static var view_material: ShaderMaterial

class Piece:
	var surface := SurfaceTool.new()

	func _init() -> void:
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)

	func vertex(point: Vector3, normal: Vector3, tint: Color) -> void:
		surface.set_color(tint)
		surface.set_normal(normal)
		surface.add_vertex(point)

	func tri(a: Vector3, b: Vector3, c: Vector3, tint: Color) -> void:
		var normal := (c-a).cross(b-a).normalized()
		vertex(a,normal,tint)
		vertex(b,normal,tint)
		vertex(c,normal,tint)

	# Each ring gives height, lateral radius, depth radius and fore/aft offset.
	func hull(origin: Vector3, rings: Array, tint: Color, sides := 12, roll := 0.0) -> void:
		var previous := PackedVector3Array()
		for ring: Vector4 in rings:
			var points := PackedVector3Array()
			for i in sides:
				var a := TAU * (i + .5) / sides
				var x := sin(a)
				var z := -cos(a)
				var point := Vector3(signf(x)*pow(absf(x),.74)*ring.y, ring.x, signf(z)*pow(absf(z),.74)*ring.z + ring.w)
				points.append(origin + point.rotated(Vector3.BACK,roll))
			for i in sides:
				var j := (i+1)%sides
				if previous.is_empty():
					tri(origin + Vector3(0,ring.x,ring.w).rotated(Vector3.BACK,roll), points[j], points[i], tint)
				else:
					# Smooth around a section while retaining the crease between rings.
					var prev := posmod(i-1,sides)
					var after := (j+1)%sides
					var n1 := (points[i]-previous[i]).cross(points[j]-points[prev]).normalized()
					var n2 := (points[j]-previous[j]).cross(points[after]-points[i]).normalized()
					vertex(previous[i],n1,tint)
					vertex(previous[j],n2,tint)
					vertex(points[j],n2,tint)
					vertex(previous[i],n1,tint)
					vertex(points[j],n2,tint)
					vertex(points[i],n1,tint)
			previous = points
		var last: Vector4 = rings.back()
		var cap := origin + Vector3(0,last.x,last.w).rotated(Vector3.BACK,roll)
		for i in sides:
			tri(cap,previous[i],previous[(i+1)%sides],tint)

	func plate(center: Vector3, size: Vector3, tint: Color, roll := 0.0, sides := 10) -> void:
		var r := size * .5
		hull(center, [
			Vector4(-r.y,r.x*.74,r.z*.72,0), Vector4(-r.y*.58,r.x,r.z,0),
			Vector4(r.y*.55,r.x,r.z,0), Vector4(r.y,r.x*.78,r.z*.78,0)
		], tint, sides, roll)

	# A raised diamond badge facing `outward`, with an inset core in `core` colour.
	func badge(center: Vector3, outward: Vector3, up: Vector3, size: float, tint: Color, core: Color) -> void:
		var right := up.cross(outward).normalized()
		for layer in 2:
			var s := size*(1.0 if layer == 0 else .45)
			var front := center + outward*(.004 + .002*layer)
			var c := tint if layer == 0 else core
			var top := front+up*s
			var side := front+right*s*.78
			var low := front-up*s
			var other := front-right*s*.78
			tri(top,side,low,c)
			tri(top,low,other,c)
			if layer == 0:
				for edge in [[top,side],[side,low],[low,other],[other,top]]:
					var a: Vector3 = edge[0]
					var b: Vector3 = edge[1]
					tri(a,b,b-outward*.01,c)
					tri(a,b-outward*.01,a-outward*.01,c)

	func attach(parent: Node3D, mat: Material, shadows_only: bool) -> void:
		var mesh := MeshInstance3D.new()
		mesh.mesh = surface.commit()
		mesh.material_override = mat
		if shadows_only:
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		parent.add_child(mesh)

static func finish(piece: Piece, joint: Node3D, shadows_only: bool, viewmodel := false) -> void:
	if not material:
		material = ShaderMaterial.new()
		material.shader = ARMOR_SHADER
	if viewmodel and not view_material:
		# First-person gauntlets skip received shadows, as before.
		var unshadowed := Shader.new()
		unshadowed.code = ARMOR_SHADER.code.replace("render_mode ","render_mode shadows_disabled, ")
		view_material = ShaderMaterial.new()
		view_material.shader = unshadowed
	piece.attach(joint, view_material if viewmodel else material, shadows_only)

static func pelvis(joint: Node3D, paint: Color) -> void:
	var p := Piece.new()
	p.hull(Vector3.ZERO,[Vector4(-.10,.15,.091,0),Vector4(-.025,.195,.136,.014),Vector4(.105,.173,.125,0)],FABRIC)
	p.plate(Vector3(0,.057,0),Vector3(.395,.084,.277),WEBBING)
	p.plate(Vector3(0,.062,-.134),Vector3(.088,.051,.025),HARDWARE)
	p.plate(Vector3(0,-.026,-.115),Vector3(.133,.149,.074),paint.darkened(.12))
	for s: int in [-1,1]:
		p.plate(Vector3(s*.17,.032,.017),Vector3(.086,.13,.148),WEBBING,s*.07)
		p.plate(Vector3(s*.177,.065,.015),Vector3(.087,.043,.152),STEEL)
	finish(p,joint,false)

static func torso(joint: Node3D, paint: Color, marking: Color, hide_body: bool) -> void:
	var p := Piece.new()
	p.hull(Vector3.ZERO, [Vector4(-.018,.155,.113,.009),Vector4(.126,.175,.133,0),Vector4(.32,.242,.146,.008),Vector4(.435,.236,.126,.024),Vector4(.486,.103,.102,.027)], FABRIC)
	for i in 3:
		p.plate(Vector3(0,.052+i*.062,-.107-i*.007),Vector3(.278+i*.022,.075,.066),paint.darkened(.24-i*.037))
	for s: int in [-1,1]:
		# Angled pectoral plates taper inward at the sternum.
		p.plate(Vector3(s*.116,.312,-.122),Vector3(.238,.214,.148),paint,s*-.16)
		p.plate(Vector3(s*.142,.408,-.082),Vector3(.205,.088,.128),paint.lightened(.08),s*-.24)
		# Teal piping along the lower edge of each chest plate.
		p.plate(Vector3(s*.112,.212,-.170),Vector3(.15,.016,.03),TRIM,s*-.16,6)
		p.plate(Vector3(s*.174,.197,-.081),Vector3(.059,.138,.079),WEBBING,s*-.14)
		p.plate(Vector3(s*.18,.233,-.110),Vector3(.059,.036,.037),HARDWARE,s*-.14)
		# Compact oxygen pack and protective side rails.
		p.plate(Vector3(s*.127,.257,.143),Vector3(.095,.342,.107),paint.darkened(.22))
	p.plate(Vector3(0,.27,.155),Vector3(.215,.335,.14),paint.darkened(.1))
	for i in 4:
		p.plate(Vector3(0,.197+i*.041,.225),Vector3(.137,.012,.01),RUBBER)
	# Lower carrier with two webbed magazine pouches and snap tabs.
	for s: int in [-1,1]:
		p.plate(Vector3(s*.080,.114,-.143),Vector3(.136,.138,.077),WEBBING,s*-.055)
		p.plate(Vector3(s*.080,.151,-.177),Vector3(.133,.057,.030),FABRIC,s*-.055)
		p.plate(Vector3(s*.080,.119,-.187),Vector3(.019,.022,.013),HARDWARE)
	p.plate(Vector3(0,.445,0),Vector3(.345,.095,.265),paint.darkened(.18))
	p.plate(Vector3(0,.474,0),Vector3(.206,.168,.202),RUBBER)
	# Small stencilled bars on the left breast.
	for i in 3:
		p.plate(Vector3(-.142+i*.021,.330,-.195),Vector3(.012,.032,.011),marking,-.18,6)
	finish(p,joint,hide_body)
	if hide_body:
		# Connect the player's visible belt and thighs to the near camera edge.
		var lining := Piece.new()
		lining.hull(Vector3.ZERO,[Vector4(-.035,.167,.105,.019),Vector4(.115,.174,.108,.066),Vector4(.250,.180,.099,.100)],FABRIC)
		var lining_node := Node3D.new()
		joint.add_child(lining_node)
		finish(lining,lining_node,false)
		lining_node.get_child(0).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

static func helmet(joint: Node3D, paint: Color, hide_body: bool) -> void:
	var p := Piece.new()
	p.hull(Vector3.ZERO,[Vector4(.025,.091,.092,-.012),Vector4(.081,.130,.131,-.012),Vector4(.175,.146,.143,.001),Vector4(.259,.148,.148,.013),Vector4(.313,.126,.127,.023),Vector4(.351,.073,.081,.025)],paint,16)
	# A recessed panoramic faceplate wraps continuously around both temples.
	for layer in 3:
		var radius := .153 + .003*layer
		var depth := .15 + .003*layer
		var arc := 1.22 - layer*.075
		var last_top := Vector3.ZERO
		var last_low := Vector3.ZERO
		for i in 15:
			var a := lerpf(-arc,arc,i/14.0)
			var edge := absf(a)/arc
			var front := Vector3(sin(a)*radius,0,-cos(a)*depth-.013)
			var top := front + Vector3.UP*(.243 - .027*edge*edge - .009*layer)
			var low := front + Vector3.UP*(.143 + .048*edge + .010*layer)
			if layer == 2:
				top.y = .224 - .022*edge*edge
				low.y = top.y-.011*(1.0-edge*.68)
			if i:
				var glass := RUBBER if layer == 0 else VISOR.lerp(GLASS_LIGHT,.52*(1.0-edge))
				if layer == 2:
					glass = Color(.98,.84,.5,.5)
				p.tri(last_low,low,top,glass)
				p.tri(last_low,top,last_top,glass)
			last_top = top
			last_low = low
	p.plate(Vector3(0,.262,-.114),Vector3(.25,.05,.13),paint.darkened(.12))
	p.plate(Vector3(0,.318,-.02),Vector3(.05,.05,.26),paint.darkened(.2))
	p.plate(Vector3(0,.097,-.126),Vector3(.11,.088,.082),STEEL)
	for i in 3:
		p.plate(Vector3(0,.079+i*.016,-.168),Vector3(.066,.006,.008),RUBBER)
	for s: int in [-1,1]:
		p.plate(Vector3(s*.094,.109,-.088),Vector3(.088,.106,.092),paint.darkened(.12),s*-.31)
		p.plate(Vector3(s*.143,.168,.012),Vector3(.041,.133,.105),STEEL)
		p.plate(Vector3(s*.158,.168,.015),Vector3(.024,.088,.069),paint)
	p.plate(Vector3(.102,.253,-.105),Vector3(.044,.04,.042),RUBBER)
	p.plate(Vector3(.103,.255,-.128),Vector3(.027,.016,.007),TRIM)
	p.plate(Vector3(-.134,.227,.077),Vector3(.038,.125,.047),RUBBER)
	finish(p,joint,hide_body)

static func arm(joints: Array, side: int, paint: Color, marking: Color, hide_body: bool) -> void:
	var arm_piece := Piece.new()
	arm_piece.hull(Vector3.ZERO,[Vector4(-.30,.059,.060,0),Vector4(-.17,.073,.076,0),Vector4(-.067,.086,.083,0),Vector4(.045,.074,.071,0)],FABRIC)
	arm_piece.hull(Vector3(side*.018,0,0),[Vector4(-.146,.072,.086,0),Vector4(-.088,.093,.100,0),Vector4(.004,.097,.10,0),Vector4(.060,.062,.066,0)],paint,12,side*.09)
	# Layered pauldron: a broad rounded cap over a second lame, both overhanging the arm.
	arm_piece.plate(Vector3(side*.04,-.012,0),Vector3(.215,.17,.255),paint,side*.32,12)
	arm_piece.plate(Vector3(side*.062,-.098,0),Vector3(.185,.075,.228),paint.darkened(.16),side*.38,10)
	arm_piece.plate(Vector3(side*.07,-.132,0),Vector3(.15,.012,.19),TRIM,side*.38,8)
	if side < 0:
		arm_piece.badge(Vector3(-.147,-.035,0),Vector3(-.94,.33,0).normalized(),Vector3(.33,.94,0).normalized(),.045,marking,paint.darkened(.25))
	finish(arm_piece,joints[0],hide_body)
	var fore := Piece.new()
	fore.hull(Vector3.ZERO,[Vector4(-.25,.052,.055,0),Vector4(-.16,.068,.073,0),Vector4(-.052,.072,.072,0),Vector4(.032,.058,.061,0)],RUBBER)
	fore.hull(Vector3(side*.008,0,0),[Vector4(-.225,.062,.066,0),Vector4(-.17,.082,.088,0),Vector4(-.06,.092,.09,.004),Vector4(-.02,.07,.07,.005)],paint.darkened(.1))
	fore.plate(Vector3(side*.05,-.12,-.01),Vector3(.03,.11,.07),STEEL,side*.1)
	fore.plate(Vector3(0,-.220,0),Vector3(.109,.036,.108),WEBBING)
	finish(fore,joints[1],hide_body)
	var glove := Piece.new()
	glove.plate(Vector3(0,-.012,-.014),Vector3(.098,.099,.115),RUBBER)
	glove.plate(Vector3(side*.029,.011,-.016),Vector3(.055,.058,.092),STEEL)
	for i in 3:
		glove.plate(Vector3(0,-.032,-.042+i*.028),Vector3(.098,.044,.022),FABRIC)
	finish(glove,joints[2],hide_body)

static func leg(joints: Array, side: int, paint: Color) -> void:
	var thigh := Piece.new()
	thigh.hull(Vector3.ZERO,[Vector4(-.451,.07,.075,0),Vector4(-.29,.083,.093,.006),Vector4(-.111,.101,.12,.016),Vector4(.018,.083,.100,0)],FABRIC)
	thigh.hull(Vector3(side*.014,0,-.036),[Vector4(-.335,.077,.073,0),Vector4(-.23,.097,.099,0),Vector4(-.085,.106,.108,0),Vector4(-.045,.084,.08,0)],paint)
	if side > 0:
		thigh.plate(Vector3(.081,-.219,.015),Vector3(.068,.186,.137),WEBBING)
		thigh.plate(Vector3(.103,-.164,.014),Vector3(.042,.044,.134),FABRIC)
	else:
		thigh.plate(Vector3(-.036,-.20,-.107),Vector3(.044,.113,.024),STEEL,-.09)
	thigh.plate(Vector3(0,-.351,0),Vector3(.169,.041,.174),WEBBING)
	thigh.plate(Vector3(side*.012,-.19,.072),Vector3(.17,.25,.09),paint.darkened(.08))
	finish(thigh,joints[0],false)
	var shin := Piece.new()
	shin.hull(Vector3.ZERO,[Vector4(-.407,.055,.065,0),Vector4(-.233,.071,.086,.012),Vector4(-.113,.083,.095,.020),Vector4(.022,.067,.075,.004)],FABRIC)
	shin.hull(Vector3(0,0,-.044),[Vector4(-.335,.054,.048,0),Vector4(-.239,.066,.062,0),Vector4(-.11,.076,.071,0),Vector4(-.074,.061,.064,0)],paint.darkened(.10))
	shin.plate(Vector3(0,-.015,-.064),Vector3(.18,.165,.14),STEEL)
	shin.plate(Vector3(0,-.012,-.106),Vector3(.15,.125,.088),paint)
	shin.plate(Vector3(0,-.19,.07),Vector3(.14,.21,.085),paint.darkened(.06))
	finish(shin,joints[1],false)
	var boot := Piece.new()
	boot.plate(Vector3(0,-.064,-.055),Vector3(.176,.06,.292),RUBBER)
	boot.hull(Vector3.ZERO,[Vector4(-.055,.079,.134,-.052),Vector4(-.011,.08,.131,-.058),Vector4(.031,.066,.093,-.024),Vector4(.09,.059,.060,.012)],WEBBING)
	boot.plate(Vector3(0,-.02,-.132),Vector3(.163,.078,.15),paint.darkened(.3))
	finish(boot,joints[2],false)

# First-person gauntlets use the same plate finish and underlayer as the suit.
# Local Y runs from the fist up the forearm, with the knuckles facing -Z.
static func view_gauntlet(joint: Node3D, length: float, side: int, tint: Color) -> void:
	var paint := paint_for(tint)
	var p := Piece.new()
	p.hull(Vector3.ZERO,[Vector4(-.065,.038,.045,0),Vector4(-.037,.055,.057,-.003),Vector4(.034,.052,.052,0),Vector4(.066,.043,.045,0)],RUBBER)
	p.plate(Vector3(-side*.045,-.018,.019),Vector3(.041,.081,.043),FABRIC,-side*.28)
	for i in 4:
		p.plate(Vector3(-.035+i*.024,-.032,-.052),Vector3(.020,.039,.021),STEEL)
	p.plate(Vector3(0,.018,-.043),Vector3(.091,.061,.029),paint)
	p.hull(Vector3.ZERO,[Vector4(.044,.044,.047,0),Vector4(length*.39,.056,.06,0),Vector4(length*.74,.072,.077,0),Vector4(length,.067,.069,0)],FABRIC)
	p.plate(Vector3(0,length*.22,0),Vector3(.114,.035,.114),WEBBING)
	p.hull(Vector3.ZERO,[Vector4(length*.29,.048,.049,-.005),Vector4(length*.43,.061,.062,-.010),Vector4(length*.74,.077,.080,-.009),Vector4(length*.85,.064,.066,-.008)],paint)
	for i in 3:
		p.plate(Vector3(-side*.024,length*(.50+i*.075),-.078-i*.004),Vector3(.037,.009,.012),STEEL,side*-.24)
	p.plate(Vector3(side*.043,length*.675,-.071),Vector3(.012,length*.14,.009),HARDWARE)
	finish(p,joint,false,true)
