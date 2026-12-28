extends RefCounted
## Geometry for rigid armor sections. Coordinates are relative to each moving joint.

const FABRIC := Color("#25292c")
const RUBBER := Color("#1b1e21")
const STEEL := Color("#50575b")
const WEBBING := Color("#33383a")
const HARDWARE := Color("#767d7f")
# Vertex alpha tags parts for the armour shader: .5 visor, .85 teal trim and emblem.
const VISOR := Color(.71, .35, .075, .5)
const GLASS_LIGHT := Color(1.0, .72, .24, .5)
const TRIM := Color(.48, .83, .95, .85)
const ARMOR_SHADER := preload("res://look/armor.gdshader")
const Moves = preload("res://player/moves.gd")
const Look = preload("res://look/look.gd")

## Team paint carries the saturation; free-for-all colours are pulled toward the same earthy range.
static func paint_for(tint: Color) -> Color:
	return Color("#3a4040").lerp(tint,.92)

# Batch every plate on a joint into one mesh. The same vertex-color material
# shades the underlayer, colored ceramic and contrasting fittings.
static var material: ShaderMaterial
static var view_material: ShaderMaterial

class Piece:
	var surface := SurfaceTool.new()
	var scale := 1.0

	func _init() -> void:
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)

	# `edge` marks rims and chamfers, where the armour shader wears paint down to bright metal.
	func vertex(point: Vector3, normal: Vector3, tint: Color, edge := 0.0) -> void:
		surface.set_color(tint)
		surface.set_uv(Vector2(edge,0))
		surface.set_normal(normal)
		surface.add_vertex(point*scale)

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

	# A hard-surface block: eight corners, tapered toward the top face and chamfered on every edge.
	# `top` scales the upper face and `shift` slides it, which gives wedges, brows and shin ridges.
	func slab(center: Vector3, size: Vector3, tint: Color, turn := Vector3.ZERO, top := Vector2.ONE, shift := Vector2.ZERO, chamfer := .010) -> void:
		var frame := Basis.from_euler(turn)
		var r := size*.5
		var corner := func(x: int, y: int, z: int) -> Vector3:
			var at := Vector3(x*r.x,y*r.y,z*r.z)
			if y > 0: at = Vector3(at.x*top.x+shift.x,at.y,at.z*top.y+shift.y)
			return center+frame*at
		var cut := minf(chamfer,.26*minf(size.x*minf(1.0,top.x),minf(size.y,size.z*minf(1.0,top.y))))
		var inset := {}
		var facing := {}
		for axis in 3:
			for side: int in [-1,1]:
				var u := (axis+1)%3
				var v := (axis+2)%3
				var quad: Array[Vector3i] = []
				for pair: Vector2i in [Vector2i(-1,-1),Vector2i(1,-1),Vector2i(1,1),Vector2i(-1,1)]:
					var key := Vector3i.ZERO
					key[axis] = side
					key[u] = pair.x
					key[v] = pair.y
					quad.append(key)
				var at := quad.map(func(k): return corner.call(k.x,k.y,k.z))
				var normal: Vector3 = (at[1]-at[0]).cross(at[3]-at[0]).normalized()
				if normal.dot((at[0]+at[2])*.5-center) < 0: normal = -normal
				facing[Vector2i(axis,side)] = normal
				for i in 4:
					inset[[axis,quad[i]]] = at[i]+(at[(i+1)%4]-at[i]).normalized()*cut+(at[(i+3)%4]-at[i]).normalized()*cut
				var face := quad.map(func(k): return [inset[[axis,k]],normal])
				_patch([face[0],face[1],face[2],face[3]],tint)
		for axis in 3:
			var u := (axis+1)%3
			var v := (axis+2)%3
			for a: int in [-1,1]:
				for b: int in [-1,1]:
					# The edge between the `axis` face and the `u` face runs along v.
					var low := Vector3i.ZERO
					low[axis] = a
					low[u] = b
					low[v] = -1
					var high := low
					high[v] = 1
					var n1: Vector3 = facing[Vector2i(axis,a)]
					var n2: Vector3 = facing[Vector2i(u,b)]
					_patch([[inset[[axis,low]],n1],[inset[[axis,high]],n1],[inset[[u,high]],n2],[inset[[u,low]],n2]],tint,1.0)
		for i in 8:
			var key := Vector3i(1 if i&1 else -1,1 if i&2 else -1,1 if i&4 else -1)
			_patch([[inset[[0,key]],facing[Vector2i(0,key.x)]],[inset[[1,key]],facing[Vector2i(1,key.y)]],[inset[[2,key]],facing[Vector2i(2,key.z)]]],tint,1.0)

	# A flat fan of [position, normal] corners, wound to face the way its normals point.
	func _patch(corners: Array, tint: Color, edge := 0.0) -> void:
		var out := Vector3.ZERO
		for c in corners: out += c[1]
		var flip: bool = (corners[2][0]-corners[0][0]).cross(corners[1][0]-corners[0][0]).dot(out) < 0
		for i in range(1,corners.size()-1):
			for c in ([corners[0],corners[i+1],corners[i]] if flip else [corners[0],corners[i],corners[i+1]]):
				vertex(c[0],c[1],tint,c[2] if c.size() > 2 else edge)

	# Cut a convex plate with a bevel around its face. The outline is a list of
	# x,y pairs in millimetres, relative to the face centre. Positive Z goes inward.
	func panel(center: Vector3, turn: Vector3, outline: Array, tint: Color, depth := .024, bevel := .005, mirror := 1) -> void:
		var frame := Basis.from_euler(turn)
		var front := -frame.z
		var points := PackedVector3Array()
		for i in range(0,outline.size(),2):
			points.append(center+frame*Vector3(mirror*outline[i],outline[i+1],0)*.001)
		var edges := PackedVector3Array()
		for i in points.size():
			var n := front.cross(points[(i+1)%points.size()]-points[i]).normalized()
			edges.append(n if n.dot(points[i]-center) > 0 else -n)
		var face := []
		for i in points.size():
			var inset := (edges[i-1]+edges[i])*bevel/(1.0+edges[i-1].dot(edges[i]))
			face.append([points[i]-inset,front])
		_patch(face,tint)
		for i in points.size():
			var j := (i+1)%points.size()
			var normal := edges[i]
			var slope := (normal+front).normalized()
			var a := points[i]-front*bevel
			var b := points[j]-front*bevel
			_patch([[face[i][0],slope],[face[j][0],slope],[b,slope],[a,slope]],tint,1.0)
			_patch([[a,normal],[b,normal],[points[j]-front*depth,normal],[points[i]-front*depth,normal]],tint.darkened(.18))

	# A curved plate that wraps part of a limb or the trunk, with thickness and a rolled rim.
	# Each ring is [height, lateral radius, depth radius, fore/aft offset, from angle, to angle]; 0 faces forward,
	# positive angles go toward +X. `keel` raises a ridge down the middle.
	func shell(rings: Array, thick: float, tint: Color, origin := Vector3.ZERO, keel := 0.0, columns := 12, turn := Vector3.ZERO) -> void:
		var frame := Basis.from_euler(turn)
		var rows := rings.size()
		var grid: Array = []
		for ring: Array in rings:
			var row := PackedVector3Array()
			for c in columns+1:
				var u := float(c)/columns
				var a := lerpf(ring[4],ring[5],u)
				var ridge := 1.0+keel*exp(-pow((u-.5)/.13,2.0))
				var x := sin(a)
				var z := -cos(a)
				row.append(origin+frame*Vector3(signf(x)*pow(absf(x),.84)*ring[1]*ridge,ring[0],signf(z)*pow(absf(z),.84)*ring[2]*ridge+ring[3]))
			grid.append(row)
		var normals: Array = []
		for r in rows:
			var line := PackedVector3Array()
			for c in columns+1:
				var across: Vector3 = grid[r][mini(c+1,columns)]-grid[r][maxi(c-1,0)]
				var along: Vector3 = grid[mini(r+1,rows-1)][c]-grid[maxi(r-1,0)][c]
				var n := across.cross(along).normalized()
				var middle := origin+frame*Vector3(0,rings[r][0],rings[r][3])
				if n.dot(grid[r][c]-middle) < 0: n = -n
				line.append(n)
			normals.append(line)
		for r in rows-1:
			for c in columns:
				_patch([[grid[r][c],normals[r][c]],[grid[r+1][c],normals[r+1][c]],[grid[r+1][c+1],normals[r+1][c+1]],[grid[r][c+1],normals[r][c+1]]],tint)
		# Walk the outline once, rolling the edge over and closing the side down to the inner face.
		var outline: Array[Vector2i] = []
		for c in columns: outline.append(Vector2i(0,c))
		for r in rows-1: outline.append(Vector2i(r,columns))
		for c in columns: outline.append(Vector2i(rows-1,columns-c))
		for r in rows-1: outline.append(Vector2i(rows-1-r,0))
		var center := Vector3.ZERO
		for at in outline: center += grid[at.x][at.y]/outline.size()
		var count := outline.size()
		var roll: Array = []
		for i in count:
			var at := outline[i]
			var before := outline[posmod(i-1,count)]
			var after := outline[(i+1)%count]
			var p: Vector3 = grid[at.x][at.y]
			var n: Vector3 = normals[at.x][at.y]
			var tangent: Vector3 = (grid[after.x][after.y]-grid[before.x][before.y]).normalized()
			var out := n.cross(tangent).normalized()
			var inward: Vector3 = grid[clampi(at.x,1,rows-2) if rows > 2 else at.x][clampi(at.y,1,columns-1)]
			if out.dot(p-(inward if inward != p else center)) < 0: out = -out
			var lip := p+out*thick*.35-n*thick*.35
			roll.append([p,n,lip,(n+out).normalized(),out,lip-n*thick])
		for i in count:
			var a: Array = roll[i]
			var b: Array = roll[(i+1)%count]
			_patch([[a[0],a[1],.35],[b[0],b[1],.35],[b[2],b[3],1.0],[a[2],a[3],1.0]],tint)
			_patch([[a[2],a[3],1.0],[b[2],b[3],1.0],[b[5],b[4],.0],[a[5],a[4],.0]],tint)

	# A rounded segment between two points: fingers, cables and straps.
	func limb(from: Vector3, to: Vector3, r1: float, r2: float, tint: Color, sides := 8, cap_tip := false) -> void:
		var axis := (to-from).normalized()
		var right := axis.cross(Vector3.UP if absf(axis.y) < .9 else Vector3.RIGHT).normalized()
		var up := right.cross(axis)
		var rings := [[from-axis*r1*.75,r1*.35,-.9],[from-axis*r1*.35,r1*.86,-.5],[from,r1,0.0],[to,r2,0.0],[to+axis*r2*.35,r2*.86,.5],[to+axis*r2*.75,r2*.35,.9]]
		for r in rings.size()-1:
			for i in sides:
				var quad := []
				for pick: Vector2i in [Vector2i(r,i),Vector2i(r+1,i),Vector2i(r+1,i+1),Vector2i(r,i+1)]:
					var ring: Array = rings[pick.x]
					var dir := right*cos(TAU*pick.y/sides)+up*sin(TAU*pick.y/sides)
					quad.append([ring[0]+dir*ring[1],(dir*(1.0-absf(ring[2])*.7)+axis*ring[2]).normalized()])
				_patch(quad,tint)
				if cap_tip and r == rings.size()-2:
					_patch([quad[1],quad[2],[to+axis*r2*.83,axis]],tint)

	func finger(points: Array, radius: float, tint: Color) -> void:
		for i in points.size()-1:
			limb(points[i],points[i+1],radius*(1.0-.07*i),radius*(1.0-.07*(i+1)),tint,8,i == points.size()-2)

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
		# Indexed, with the coarser versions for distance and shadow passes that imported models get.
		surface.index()
		surface.optimize_indices_for_cache()
		var import := ImporterMesh.new()
		import.add_surface(Mesh.PRIMITIVE_TRIANGLES,surface.commit_to_arrays())
		import.generate_lods(60.0,-1.0,[])
		mesh.mesh = import.get_mesh()
		mesh.material_override = mat
		if shadows_only:
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		parent.add_child(mesh)

static func finish(piece: Piece, joint: Node3D, shadows_only: bool, viewmodel := false) -> void:
	if not material:
		material = ShaderMaterial.new()
		material.shader = ARMOR_SHADER
		_dress(material)
	if viewmodel and not view_material:
		# First-person gauntlets skip received shadows, as before.
		var unshadowed := Shader.new()
		unshadowed.code = ARMOR_SHADER.code.replace("render_mode ","render_mode shadows_disabled, ")
		view_material = ShaderMaterial.new()
		view_material.shader = unshadowed
		_dress(view_material)
	piece.attach(joint, view_material if viewmodel else material, shadows_only)

static func _dress(mat: ShaderMaterial) -> void:
	mat.set_shader_parameter("detail",Look.DETAIL)
	mat.set_shader_parameter("detail_normal",Look.DETAIL_NORMAL)

static func pelvis(joint: Node3D, paint: Color) -> void:
	var p := Piece.new()
	var dark := paint.darkened(.22)
	p.hull(Vector3.ZERO,[Vector4(-.115,.120,.085,.004),Vector4(-.070,.168,.118,.008),Vector4(-.010,.182,.130,.012),Vector4(.060,.166,.120,.006),Vector4(.118,.148,.108,.004)],FABRIC,18)
	# Belt, buckle and pouches.
	p.shell([[.036,.186,.140,.008,-PI,PI],[.052,.191,.145,.008,-PI,PI],[.080,.189,.142,.006,-PI,PI]],.010,WEBBING,Vector3.ZERO,0.0,24)
	for s: int in [-1,1]:
		p.panel(Vector3(s*.111,.055,-.155),Vector3(0,-s*.55,0),[-66,19,-35,49,54,52,67,19,52,-24,-24,-31,-64,-13],dark,.045,.006,s)
		p.slab(Vector3(s*.115,.064,-.163),Vector3(.021,.056,.012),STEEL,Vector3(0,-s*.55,0))
	p.slab(Vector3(0,.058,-.142),Vector3(.082,.054,.022),STEEL)
	p.slab(Vector3(0,.058,-.154),Vector3(.034,.010,.008),TRIM,Vector3.ZERO,Vector2.ONE,Vector2.ZERO,.002)
	# Groin and seat plates.
	p.shell([[-.118,.060,.088,-.008,-.55,.55],[-.060,.105,.126,0,-.52,.52],[.028,.150,.142,.004,-.60,.60]],.013,dark,Vector3.ZERO,.05,10)
	p.shell([[-.100,.120,.100,.014,PI-.70,PI+.70],[-.040,.172,.140,.014,PI-.85,PI+.85],[.030,.182,.146,.010,PI-.90,PI+.90]],.013,dark)
	for s: int in [-1,1]:
		var out := s*PI*.5
		# Hip guards hang clear of the thigh so the leg can swing under them.
		p.shell([[-.108,.206,.118,.006,out-.62,out+.62],[-.040,.216,.142,.006,out-.80,out+.80],[.040,.200,.146,.006,out-.86,out+.86]],.013,paint)
		p.shell([[-.082,.219,.120,.006,out-.34,out+.34],[.018,.216,.140,.006,out-.44,out+.44]],.008,paint.lightened(.07))
		p.slab(Vector3(s*.112,.052,-.132),Vector3(.062,.066,.040),WEBBING,Vector3(0,s*-.42,0),Vector2(.94,.9))
		p.slab(Vector3(s*.112,.074,-.146),Vector3(.050,.010,.022),HARDWARE,Vector3(0,s*-.42,0),Vector2.ONE,Vector2.ZERO,.003)
		p.slab(Vector3(s*.110,.052,.142),Vector3(.078,.070,.046),STEEL,Vector3(0,s*.42,0),Vector2(.92,.9))
	finish(p,joint,false)

## The soft middle of the trunk, under three overlapping bands that slide over each other as it bends.
static func abdomen(joint: Node3D, paint: Color, hide_body: bool) -> void:
	var p := Piece.new()
	var dark := paint.darkened(.28)
	p.hull(Vector3.ZERO,[Vector4(-.050,.140,.102,.004),Vector4(.020,.150,.108,.004),Vector4(.095,.150,.110,.002),Vector4(.170,.164,.116,0),Vector4(.235,.170,.118,.002)],FABRIC,18)
	for i in 3:
		var y := .008+i*.056
		var grow := i*.007
		p.shell([[y-.008,.150+grow,.121+grow,.002,-.74,.74],[y+.026,.158+grow,.129+grow,.002,-.82,.82],[y+.060,.152+grow,.123+grow,.002,-.78,.78]],.010,dark,Vector3.ZERO,.03,10)
		for s: int in [-1,1]:
			p.shell([[y,.157+grow,.116,.004,s*1.02,s*1.62],[y+.044,.160+grow,.118,.004,s*1.02,s*1.66]],.009,STEEL.darkened(.15),Vector3.ZERO,0.0,5)
		p.shell([[y,.152+grow,.120,.006,PI-.46,PI+.46],[y+.046,.156+grow,.124,.006,PI-.46,PI+.46]],.010,STEEL.darkened(.1),Vector3.ZERO,0.0,6)
	finish(p,joint,hide_body)

static func torso(joint: Node3D, paint: Color, marking: Color, hide_body: bool) -> void:
	var p := Piece.new()
	var light := paint.lightened(.07)
	var dark := paint.darkened(.24)
	p.hull(Vector3.ZERO,[Vector4(.120,.158,.112,.002),Vector4(.200,.178,.122,.002),Vector4(.330,.208,.130,.008),Vector4(.420,.200,.116,.018),Vector4(.470,.120,.096,.022),Vector4(.520,.082,.084,.014),Vector4(.575,.078,.082,.004)],FABRIC,18)
	# Rib cage plate, then two pectoral shells over it.
	p.shell([[.176,.176,.140,.000,-1.15,1.15],[.215,.196,.156,.000,-1.22,1.22],[.260,.206,.160,.000,-1.22,1.22]],.013,dark,Vector3.ZERO,.02,16)
	for s: int in [-1,1]:
		var from := .07 if s > 0 else -1.30
		var to := 1.30 if s > 0 else -.07
		p.shell([[.228,.188,.166,-.002,lerpf(from,to,.06),lerpf(from,to,.94)],[.268,.210,.186,-.004,from,to],[.322,.220,.190,-.002,from,to],
			[.372,.216,.170,.006,from,to],[.412,.196,.136,.016,from,to],[.436,.172,.112,.020,lerpf(from,to,.08),lerpf(from,to,.92)]],.016,paint,Vector3.ZERO,0.0,12)
		# Separate clavicle and lower rib plates with a dark undercut.
		var slope := Vector3(.35,-s*.43,0)
		p.panel(Vector3(s*.105,.344,-.173),slope,[-97,31,-74,88,46,85,99,29,94,-32,46,-67,-66,-62,-94,-36],dark,.043,.008,s)
		p.panel(Vector3(s*.106,.349,-.181),slope,[-90,32,-66,80,43,77,95,25,90,-33,45,-55,-56,-56,-87,-31],paint,.030,.008,s)
		p.panel(Vector3(s*.095,.258,-.174),Vector3(-.24,-s*.42,0),[-81,32,91,32,81,-9,49,-26,-54,-24,-77,-5],light,.036,.006,s)
		for i in 2:
			p.slab(Vector3(s*.048,.356+i*.021,-.207+i*.008),Vector3(.044,.012,.014),RUBBER,Vector3(.35,-s*.43,s*.21))
		# Side ribs beneath the arm.
		for i in 3:
			p.shell([[.182+i*.050,.196+i*.007,.130,.006,s*1.30,s*2.0],[.218+i*.050,.200+i*.007,.134,.006,s*1.30,s*2.0]],.009,STEEL.darkened(.12),Vector3.ZERO,0.0,5)
		# Shoulder straps running from chest to back over the trapezius.
		p.slab(Vector3(s*.128,.442,-.030),Vector3(.082,.038,.150),paint.darkened(.08),Vector3(.10,0,s*-.42),Vector2(.80,.90),Vector2.ZERO,.011)
		p.slab(Vector3(s*.126,.452,.078),Vector3(.090,.040,.100),dark,Vector3(-.34,0,s*-.40),Vector2(.80,.86),Vector2.ZERO,.011)
		p.slab(Vector3(s*.128,.463,-.030),Vector3(.040,.012,.070),STEEL,Vector3(.10,0,s*-.42),Vector2.ONE,Vector2.ZERO,.004)
		# Shoulder blades.
		p.shell([[.215,.196,.150,.006,PI-s*.20,PI-s*1.10],[.300,.214,.170,.008,PI-s*.16,PI-s*1.22],[.390,.206,.156,.014,PI-s*.18,PI-s*1.16],[.430,.178,.126,.020,PI-s*.24,PI-s*1.02]],.014,paint.darkened(.06),Vector3.ZERO,0.0,10)
		# Twin power cells with vents.
		p.slab(Vector3(s*.098,.312,.196),Vector3(.082,.226,.066),dark,Vector3(.04,s*.22,0),Vector2(.80,.78),Vector2(0,-.008),.013)
		p.panel(Vector3(s*.101,.315,.232),Vector3(.04,s*.22,0),[-38,73,-23,108,20,108,39,70,35,-70,0,-97,-34,-77],paint,.024,.006,s)
		for i in 3:
			p.slab(Vector3(s*.102,.345+i*.017,.237),Vector3(.044,.009,.010),WEBBING,Vector3(.04,s*.22,0))
		p.slab(Vector3(s*.101,.202,.208),Vector3(.056,.044,.046),STEEL,Vector3(.30,s*.22,0),Vector2(1.2,1.1),Vector2.ZERO,.008)
		p.slab(Vector3(s*.101,.177,.214),Vector3(.036,.010,.028),TRIM,Vector3(.30,s*.22,0),Vector2.ONE,Vector2.ZERO,.002)
	p.panel(Vector3(0,.238,-.198),Vector3(-.24,0,0),[-40,30,40,30,27,-41,-27,-41],dark,.036,.006)
	p.slab(Vector3(0,.280,-.212),Vector3(.046,.022,.012),WEBBING)
	p.shell([[.236,.034,.196,-.004,-.9,.9],[.330,.040,.200,-.002,-.9,.9],[.424,.036,.140,.014,-.9,.9]],.010,STEEL,Vector3.ZERO,0.0,6)
	p.slab(Vector3(0,.318,.196),Vector3(.094,.250,.070),paint.darkened(.10),Vector3(.05,0,0),Vector2(1.20,.80),Vector2(0,-.006),.014)
	for i in 5:
		p.slab(Vector3(0,.240+i*.034,.232-i*.003),Vector3(.062,.012,.014),RUBBER,Vector3.ZERO,Vector2.ONE,Vector2.ZERO,.003)
	# Raised collar.
	p.shell([[.440,.146,.124,.016,.55,TAU-.55],[.476,.136,.126,.016,.50,TAU-.50],[.512,.126,.120,.018,.70,TAU-.70]],.012,dark,Vector3.ZERO,0.0,20)
	for i in 3:
		p.hull(Vector3(0,.500+i*.022,.010),[Vector4(-.008,.082,.085,0),Vector4(0,.087,.090,0),Vector4(.008,.082,.085,0)],RUBBER,16)
	p.shell([[.405,.147,.121,-.002,-1.4,1.4],[.442,.134,.134,.002,-1.45,1.45],[.471,.120,.123,.008,-1.54,1.54]],.015,dark)
	p.shell([[.462,.126,.134,.008,-1.52,1.52],[.493,.123,.128,.010,-1.55,1.55],[.505,.119,.119,.010,-1.55,1.55]],.010,WEBBING)
	for s: int in [-1,1]:
		p.slab(Vector3(s*.117,.478,-.026),Vector3(.055,.052,.150),dark,Vector3(-.09,0,-s*.33))
		p.slab(Vector3(s*.117,.503,-.034),Vector3(.032,.014,.088),STEEL,Vector3(-.09,0,-s*.33))
	for i in 3:
		p.slab(Vector3(-.147+i*.016,.366,-.158-i*.0075),Vector3(.009,.028,.012),marking,Vector3(.35,.43,-.20),Vector2.ONE,Vector2.ZERO,.001)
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
	p.scale = .895
	var dark := paint.darkened(.24)
	# The recessed pressure shell is visible around the lens and below the jaw.
	p.hull(Vector3.ZERO,[Vector4(.040,.088,.090,.004),Vector4(.092,.124,.128,.004),Vector4(.180,.137,.142,.012),Vector4(.262,.136,.146,.020),Vector4(.316,.112,.126,.026),Vector4(.348,.062,.076,.030)],RUBBER,20)
	# Wrap the lens round the temples. Both edges follow the gasket, including
	# the small rise over the nose bridge. Smooth normals across the entire lens.
	for layer in 2:
		var arc := 1.29-.10*layer
		var columns := []
		for i in 33:
			var a := lerpf(-arc,arc,i/32.0)
			var edge := absf(a)/arc
			var high := .270-.026*edge*edge-.010*layer
			var low := .124+.013*(1.0-smoothstep(.06,.27,edge))+.052*smoothstep(.4,1.0,edge)+.010*layer
			var column := []
			for row in 9:
				var t := row/8.0
				var swell := .005*sin(PI*t)+.004*layer
				var v := Vector3(sin(a)*(.153+swell),lerpf(low,high,t),-cos(a)*(.161+swell)-.006)
				var normal := Vector3(sin(a),.73*(t-.5),-cos(a)).normalized()
				var tint := RUBBER if layer == 0 else VISOR.lerp(GLASS_LIGHT,sin(PI*t))
				column.append([v,normal,tint])
			columns.append(column)
		for i in 32:
			for row in 8:
				var a: Array = columns[i][row]
				var b: Array = columns[i][row+1]
				var c: Array = columns[i+1][row+1]
				var d: Array = columns[i+1][row]
				for v in [a,c,b,a,d,c]: p.vertex(v[0],v[1],v[2])
	# Overhanging sun shield, recessed brow seal, and crown spine.
	p.shell([[.246,.155,.183,-.010,-1.20,1.20],[.264,.158,.190,-.008,-1.22,1.22]],.010,RUBBER)
	p.shell([[.255,.161,.194,-.008,-1.24,1.24],[.278,.161,.198,-.006,-1.27,1.27],[.304,.145,.160,.006,-1.40,1.40],[.325,.121,.136,.014,-1.54,1.54]],.016,paint,Vector3.ZERO,0.0,20)
	p.shell([[.264,.142,.151,.015,-PI,PI],[.308,.132,.145,.021,-PI,PI],[.343,.104,.120,.022,-PI,PI],[.352,.071,.078,.020,-PI,PI]],.012,dark,Vector3.ZERO,0.0,24)
	p.slab(Vector3(0,.351,.004),Vector3(.092,.023,.197),paint,Vector3(.04,0,0),Vector2(.75,.88))
	p.panel(Vector3(0,.310,-.159),Vector3(.96,0,0),[-44,-50,44,-50,36,41,26,53,-26,53,-36,41],paint,.026,.006)
	p.slab(Vector3(0,.270,-.205),Vector3(.058,.013,.009),STEEL)
	# Angled mandible plates lock into the chin, leaving dark intake slots.
	p.panel(Vector3(0,.093,-.178),Vector3.ZERO,[-43,21,-23,50,23,50,43,21,32,-47,-32,-47],RUBBER)
	p.panel(Vector3(0,.081,-.181),Vector3(-.17,0,0),[-34,27,34,27,28,-27,18,-36,-18,-36,-28,-27],dark)
	for i in 2:
		p.slab(Vector3(0,.081+i*.012,-.183-i*.002),Vector3(.035,.005,.006),RUBBER)
	for s: int in [-1,1]:
		p.shell([[.050,.106,.122,0,s*.36,s*1.55],[.090,.136,.156,-.002,s*.32,s*1.75],[.116,.148,.172,-.002,s*.28,s*1.85],[.162,.154,.164,0,s*.97,s*1.85]],.013,dark,Vector3.ZERO,0.0,10)
		var cheek := Vector3(.02,-s*.57,0)
		p.panel(Vector3(s*.079,.107,-.148),cheek,[-59,-42,-56,13,-8,29,37,61,60,55,58,-4,13,-34],paint,.033,.006,s)
		p.panel(Vector3(s*.080,.100,-.153),cheek,[-25,5,19,14,25,-4,-16,-15],RUBBER,.009,.003,s)
		var side := Vector3(0,-s*1.35,0)
		p.panel(Vector3(s*.158,.181,.019),side,[-74,-41,-62,52,-38,85,32,82,67,39,64,-35,10,-58],dark,.036,.007,s)
		p.panel(Vector3(s*.166,.189,.021),side,[-34,-19,-27,31,14,38,39,4,27,-28,-8,-37],STEEL,.015,.004,s)
		p.slab(Vector3(s*.143,.159,-.085),Vector3(.028,.081,.038),WEBBING,Vector3(.09,-s*.79,0))
		for i in 2:
			p.slab(Vector3(s*.149,.144+i*.027,-.100),Vector3(.013,.012,.010),TRIM,Vector3(0,-s*.79,0))
	# Neck guard at the back.
	p.shell([[.036,.112,.112,.018,PI-1.0,PI+1.0],[.090,.140,.148,.016,PI-1.15,PI+1.15],[.170,.150,.160,.018,PI-1.10,PI+1.10],[.224,.146,.156,.020,PI-.85,PI+.85]],.013,dark,Vector3.ZERO,0.0,14)
	p.shell([[.176,.153,.164,.021,PI-1.15,PI+1.15],[.222,.156,.164,.018,PI-1.15,PI+1.15],[.264,.148,.158,.014,PI-1.2,PI+1.2]],.012,dark)
	p.slab(Vector3(0,.209,.185),Vector3(.099,.012,.010),WEBBING)
	p.slab(Vector3(0,.208,.190),Vector3(.052,.006,.006),TRIM)
	p.slab(Vector3(0,.150,.182),Vector3(.060,.050,.014),STEEL,Vector3.ZERO,Vector2(.85,1),Vector2.ZERO,.005)
	p.slab(Vector3(.119,.302,-.084),Vector3(.031,.030,.082),WEBBING,Vector3(0,-.42,0))
	p.slab(Vector3(.134,.302,-.121),Vector3(.018,.012,.006),HARDWARE,Vector3(0,-.42,0))
	finish(p,joint,hide_body)

static func arm(joints: Array, cap: Node3D, side: int, paint: Color, marking: Color, hide_body: bool) -> void:
	var dark := paint.darkened(.22)
	var out := side*PI*.5
	var upper := Piece.new()
	upper.hull(Vector3.ZERO,[Vector4(-.305,.050,.052,0),Vector4(-.235,.058,.062,0),Vector4(-.150,.068,.072,-.002),Vector4(-.070,.074,.076,0),Vector4(.010,.070,.070,0),Vector4(.050,.045,.045,0)],FABRIC,16)
	upper.shell([[-.248,.064,.070,0,out-1.50,out+1.50],[-.190,.079,.085,0,out-1.62,out+1.62],[-.132,.084,.088,0,out-1.55,out+1.55]],.011,dark)
	upper.shell([[-.228,.080,.086,0,out-.70,out+.70],[-.160,.092,.096,0,out-.80,out+.80]],.007,paint)
	upper.plate(Vector3(0,-.268,0),Vector3(.122,.016,.126),WEBBING,0.0,16)
	finish(upper,joints[0],hide_body)
	# A two-piece mantle over a flexible dark shoulder cup.
	var guard := Piece.new()
	guard.scale = .94
	var at := Vector3(side*.012,0,0)
	guard.hull(at,[Vector4(-.144,.089,.093,0),Vector4(-.088,.111,.116,0),Vector4(-.02,.123,.123,0),Vector4(.052,.103,.110,0),Vector4(.084,.065,.075,0)],WEBBING,16)
	guard.shell([[-.158,.109,.110,0,out-1.23,out+1.23],[-.095,.125,.124,0,out-1.49,out+1.49],[-.055,.126,.129,0,out-1.5,out+1.5]],.012,dark,at)
	guard.shell([[-.086,.137,.136,0,out-1.34,out+1.34],[.024,.142,.146,0,out-1.73,out+1.73],[.087,.101,.116,0,out-1.90,out+1.90],[.101,.045,.064,0,out-2.1,out+2.1]],.016,paint,at,0.0,12)
	var face := Vector3(.18,-side*.77,0)
	guard.panel(Vector3(side*.108,-.009,-.101),face,[-80,-62,-79,33,-38,93,35,85,75,40,77,-66,31,-90,-45,-82],dark,.040,.008,side)
	guard.panel(Vector3(side*.116,-.004,-.109),face,[-75,-57,-72,31,-36,86,30,79,69,37,70,-59,29,-79,-42,-74],paint,.029,.008,side)
	guard.panel(Vector3(side*.120,-.012,-.114),face,[-51,17,48,16,44,-11,-31,-22],WEBBING,.012,.004,side)
	guard.slab(Vector3(side*.121,-.009,-.119),Vector3(.060,.007,.007),marking,face)
	var flank := Vector3(.14,-side*1.65,0)
	guard.panel(Vector3(side*.163,-.022,.014),flank,[-69,48,-29,93,47,76,96,16,90,-56,9,-110,-59,-69],dark,.035,.009,side)
	guard.panel(Vector3(side*.174,-.016,.013),flank,[-60,45,-24,81,41,65,86,12,80,-52,11,-94,-55,-65],paint,.030,.007,side)
	if side < 0:
		guard.badge(Vector3(-.174,-.020,.010),-Basis.from_euler(flank).z,Basis.from_euler(flank).y,.032,marking,dark)
	guard.panel(Vector3(side*.099,-.011,.116),Vector3(.19,-side*2.48,0),[-70,34,-43,81,27,81,70,27,66,-49,28,-80,-50,-71],dark,.040,.008,side)
	for i in 2:
		guard.slab(Vector3(side*.101,-.023+i*.027,.123-i*.005),Vector3(.087,.014,.012),STEEL,Vector3(.19,-side*2.48,side*.08))
	finish(guard,cap,hide_body)
	var fore := Piece.new()
	fore.hull(Vector3.ZERO,[Vector4(-.262,.036,.040,0),Vector4(-.200,.046,.050,0),Vector4(-.120,.058,.062,0),Vector4(-.050,.062,.064,0),Vector4(.020,.052,.054,0)],FABRIC,16)
	# Elbow cup, then a vambrace that flares toward the elbow with a raised outer plate.
	fore.shell([[-.052,.060,.074,.004,PI-1.0,PI+1.0],[-.004,.064,.084,.004,PI-1.15,PI+1.15],[.042,.052,.070,.004,PI-1.0,PI+1.0]],.012,STEEL,Vector3.ZERO,.05,10)
	fore.shell([[-.232,.052,.056,0,-PI,PI],[-.170,.064,.068,0,-PI,PI],[-.100,.076,.080,0,-PI,PI],[-.062,.080,.084,0,-PI,PI]],.011,paint,Vector3.ZERO,0.0,20)
	fore.shell([[-.214,.064,.066,0,out-.62,out+.62],[-.150,.078,.080,0,out-.72,out+.72],[-.082,.088,.090,0,out-.66,out+.66]],.009,dark,Vector3.ZERO,0.0,8)
	fore.shell([[-.160,.086,.040,0,out-.10,out+.10],[-.098,.094,.044,0,out-.10,out+.10]],.004,TRIM,Vector3.ZERO,0.0,2)
	fore.panel(Vector3(side*.055,-.146,-.061),Vector3(.16,-side*.69,0),[-40,-52,-39,49,-22,72,35,67,39,-40,18,-68,-20,-71],paint,.027,.005,side)
	for i in 3:
		fore.slab(Vector3(side*.059,-.110-i*.014,-.063-i*.002),Vector3(.046,.006,.009),WEBBING,Vector3(.16,-side*.69,side*.19))
	fore.plate(Vector3(0,-.238,0),Vector3(.096,.016,.102),STEEL,0.0,16)
	finish(fore,joints[1],hide_body)
	var glove := Piece.new()
	hand(glove,side,dark)
	finish(glove,joints[2],hide_body)

## A gloved hand in gun space with its wrist at the origin. The right one wraps a pistol grip;
## the left one cradles a foregrip from below.
static func hand(p: Piece, side: int, plate: Color, closed := false) -> void:
	p.limb(Vector3(0,-.002,.006),Vector3(.004*side,-.002,-.006),.036,.036,RUBBER,10,true)
	if side > 0:
		p.slab(Vector3(.012,-.014,-.040),Vector3(.042,.080,.076),RUBBER,Vector3(.10,0,0),Vector2(.9,.95),Vector2.ZERO,.012)
		p.slab(Vector3(.034,-.008,-.036),Vector3(.014,.060,.058),plate,Vector3(.10,0,0),Vector2(.9,.85),Vector2.ZERO,.006)
		for i in range(-1 if closed else 0,3):
			var y := -.010-i*.0245
			p.finger([Vector3(.024,y,-.066),Vector3(.022,y-.002,-.108),Vector3(-.020,y-.003,-.116),Vector3(-.038,y-.002,-.088)],.0135,RUBBER)
			p.limb(Vector3(.029,y,-.074),Vector3(.028,y-.001,-.096),.0125,.0115,STEEL,6)
		if not closed:
			p.finger([Vector3(.026,.016,-.064),Vector3(.026,.014,-.124),Vector3(.004,.010,-.145),Vector3(-.020,.010,-.133)],.0125,RUBBER)
		p.finger([Vector3(-.006,.020,-.018),Vector3(-.036,.018,-.046),Vector3(-.038,.010,-.086)],.0145,RUBBER)
		return
	p.slab(Vector3(.026,-.004,-.052),Vector3(.086,.036,.092),RUBBER,Vector3(0,0,-.10),Vector2(.92,.95),Vector2.ZERO,.012)
	p.slab(Vector3(.024,-.026,-.052),Vector3(.066,.014,.070),plate,Vector3(0,0,-.10),Vector2(1.1,1.1),Vector2.ZERO,.005)
	for i in 4:
		var z := -.018-i*.0245
		p.finger([Vector3(.060,-.004,z),Vector3(.098,.012,z-.003),Vector3(.108,.046,z-.005),Vector3(.096,.068,z-.006)],.0130,RUBBER)
		p.limb(Vector3(.072,-.004,z),Vector3(.094,.006,z-.002),.0125,.0120,STEEL,6)
	p.finger([Vector3(-.004,.002,-.040),Vector3(-.022,.030,-.068),Vector3(-.018,.058,-.092)],.0145,RUBBER)

static func leg(joints: Array, toe: Node3D, knee: Node3D, side: int, paint: Color) -> void:
	var dark := paint.darkened(.20)
	var light := paint.lightened(.07)
	var out := side*PI*.5
	var lean := side*.18
	var thigh := Piece.new()
	thigh.hull(Vector3.ZERO,[Vector4(-.452,.062,.066,0),Vector4(-.380,.070,.076,.002),Vector4(-.270,.082,.092,.006),Vector4(-.150,.094,.108,.010),Vector4(-.050,.094,.108,.006),Vector4(.030,.070,.080,0)],FABRIC,18)
	# Cuisse: a deep front plate wrapping to the outside, a raised centre panel and a hamstring guard.
	thigh.shell([[-.352,.086,.100,.002,lean-1.18,lean+1.18],[-.300,.098,.114,.004,lean-1.36,lean+1.36],[-.200,.108,.126,.008,lean-1.42,lean+1.42],[-.110,.110,.128,.008,lean-1.36,lean+1.36],[-.070,.104,.120,.006,lean-1.05,lean+1.05]],.014,paint,Vector3.ZERO,.02,16)
	thigh.shell([[-.322,.100,.118,.004,lean-.46,lean+.46],[-.200,.116,.138,.008,lean-.60,lean+.60],[-.108,.116,.136,.008,lean-.48,lean+.48]],.008,light,Vector3.ZERO,.03,10)
	thigh.shell([[-.338,.082,.092,.008,PI-.95,PI+.95],[-.220,.098,.114,.012,PI-1.05,PI+1.05],[-.130,.104,.122,.010,PI-.95,PI+.95]],.012,dark,Vector3.ZERO,0.0,12)
	# Overlapping thigh guards with a diagonal cut towards the groin.
	var slope := Vector3(-.06,-side*.31,0)
	thigh.panel(Vector3(side*.030,-.210,-.121),slope,[-84,27,-66,64,38,117,77,86,82,-62,54,-108,-44,-112,-75,-59],dark,.034,.007,side)
	thigh.panel(Vector3(side*.032,-.210,-.128),slope,[-79,26,-63,60,38,111,72,82,75,-62,50,-100,-41,-104,-69,-59],paint,.023,.007,side)
	thigh.panel(Vector3(side*.031,-.183,-.134),slope,[-75,-1,-60,31,38,80,67,53,68,2,29,-34,-38,-32],light,.014,.004,side)
	thigh.slab(Vector3(side*.064,-.218,-.128),Vector3(.035,.028,.012),STEEL,Vector3(0,-side*.31,side*.56))
	thigh.slab(Vector3(side*.065,-.218,-.133),Vector3(.021,.014,.008),WEBBING,Vector3(0,-side*.31,side*.56))
	thigh.shell([[-.308,.103,.121,.006,out-.84,out+.97],[-.278,.106,.125,.006,out-.82,out+.94]],.009,WEBBING)
	if side > 0:
		# Sidearm holster.
		thigh.slab(Vector3(.126,-.214,.012),Vector3(.030,.140,.078),RUBBER,Vector3(0,0,.05),Vector2(1.1,1.3))
		thigh.slab(Vector3(.130,-.140,.024),Vector3(.028,.050,.092),STEEL,Vector3(.12,0,.05))
	else:
		thigh.shell([[-.262,.116,.060,.008,out-.30,out+.30],[-.180,.122,.064,.010,out-.30,out+.30]],.008,STEEL,Vector3.ZERO,0.0,4)
	thigh.plate(Vector3(0,-.376,.001),Vector3(.158,.022,.170),WEBBING,0.0,18)
	thigh.panel(Vector3(0,-.212,.131),Vector3(.06,PI,0),[-64,61,0,84,58,44,47,-65,15,-97,-38,-74],paint,.027,.006,side)
	thigh.slab(Vector3(0,-.263,.132),Vector3(.108,.026,.019),WEBBING,Vector3(0,0,-.23*side))
	finish(thigh,joints[0],false)
	var shin := Piece.new()
	shin.hull(Vector3.ZERO,[Vector4(-.410,.048,.054,0),Vector4(-.320,.054,.062,.004),Vector4(-.220,.068,.080,.012),Vector4(-.120,.074,.086,.014),Vector4(-.040,.066,.074,.006),Vector4(.030,.060,.066,0)],FABRIC,18)
	# The knee guard straddles the joint and rotates independently of the greave.
	var pad := Piece.new()
	pad.shell([[-.072,.066,.092,-.002,-1.05,1.05],[-.030,.080,.112,-.004,-1.20,1.20],[.022,.080,.108,-.002,-1.20,1.20],[.066,.062,.084,.002,-1.0,1.0]],.014,STEEL,Vector3.ZERO,.05,12)
	pad.shell([[-.044,.074,.116,-.004,-.62,.62],[-.004,.082,.124,-.004,-.72,.72],[.038,.072,.108,0,-.58,.58]],.009,light,Vector3.ZERO,.05,10)
	pad.panel(Vector3(0,0,-.126),Vector3(-.08,0,0),[-72,26,-49,65,46,65,72,32,64,-32,32,-73,-34,-73,-65,-34],WEBBING,.052,.008)
	pad.panel(Vector3(0,.004,-.137),Vector3(-.08,0,0),[-67,23,-44,56,41,56,65,27,57,-26,30,-67,-30,-67,-59,-30],paint,.030,.007)
	pad.panel(Vector3(0,.009,-.144),Vector3(-.08,0,0),[-46,17,-30,36,30,36,46,17,29,-32,-29,-32],STEEL,.015,.006)
	for i in 2:
		pad.slab(Vector3(0,.017-i*.016,-.146),Vector3(.052,.006,.006),RUBBER)
	for sign_x in [-1,1]:
		pad.slab(Vector3(sign_x*.073,0,-.047),Vector3(.025,.076,.104),STEEL,Vector3(-.15,0,0))
	finish(pad,knee,false)
	shin.shell([[-.366,.064,.080,0,-1.30,1.30],[-.290,.070,.090,0,-1.42,1.42],[-.190,.084,.104,.002,-1.48,1.48],[-.110,.092,.112,.002,-1.40,1.40],[-.078,.088,.108,.002,-1.05,1.05]],.013,paint,Vector3.ZERO,.09,16)
	shin.shell([[-.350,.062,.068,.004,PI-1.15,PI+1.15],[-.240,.080,.094,.012,PI-1.30,PI+1.30],[-.140,.088,.106,.014,PI-1.30,PI+1.30],[-.092,.082,.098,.012,PI-1.05,PI+1.05]],.012,dark,Vector3.ZERO,0.0,12)
	shin.shell([[-.250,.092,.040,.006,out-.16,out+.16],[-.150,.100,.044,.008,out-.16,out+.16]],.005,TRIM,Vector3.ZERO,0.0,3)
	# Ribbed seals under the knee guard.
	for i in 3:
		shin.plate(Vector3(0,-.024+i*.022,0),Vector3(.148,.021,.161),WEBBING,0.0,14)
	shin.panel(Vector3(0,-.212,-.113),Vector3(-.15,0,0),[-61,79,-35,106,35,106,61,79,35,-114,0,-132,-35,-114],dark,.035,.006)
	shin.panel(Vector3(0,-.214,-.123),Vector3(-.15,0,0),[-53,79,-32,95,32,95,53,79,26,-110,0,-123,-26,-110],paint,.022,.006)
	shin.slab(Vector3(0,-.152,-.135),Vector3(.055,.013,.009),WEBBING,Vector3(-.15,0,0))
	shin.shell([[-.341,.073,.092,0,-PI,PI],[-.313,.075,.094,0,-PI,PI]],.009,WEBBING)
	shin.slab(Vector3(side*.070,-.326,-.033),Vector3(.022,.039,.056),STEEL,Vector3(0,side*.33,0))
	shin.panel(Vector3(0,-.193,.117),Vector3(-.16,PI,0),[-50,48,-29,83,35,83,52,39,33,-53,0,-81,-32,-55],paint,.030,.006)
	for i in 2:
		shin.slab(Vector3(0,-.155-i*.021,.125-i*.003),Vector3(.059,.010,.012),WEBBING,Vector3(-.16,0,0))
	finish(shin,joints[1],false)
	# The boot flexes at the ball: heel and ankle here, toe cap on its own joint.
	var boot := Piece.new()
	boot.slab(Vector3(0,-.074,-.010),Vector3(.140,.036,.216),RUBBER,Vector3.ZERO,Vector2(.96,.98),Vector2.ZERO,.010)
	boot.slab(Vector3(0,-.086,.070),Vector3(.128,.014,.070),RUBBER.lightened(.08),Vector3.ZERO,Vector2(1.05,1.05),Vector2.ZERO,.005)
	boot.hull(Vector3.ZERO,[Vector4(-.058,.066,.110,-.016),Vector4(-.020,.066,.098,-.014),Vector4(.020,.060,.076,-.004),Vector4(.070,.056,.060,.004),Vector4(.100,.054,.058,.002)],WEBBING,16)
	boot.shell([[-.052,.074,.104,-.004,PI-1.30,PI+1.30],[.000,.072,.092,.000,PI-1.30,PI+1.30],[.036,.066,.078,.004,PI-1.05,PI+1.05]],.011,dark)
	boot.shell([[-.006,.062,.112,-.010,-.90,.90],[.036,.066,.086,-.006,-1.0,1.0],[.078,.062,.070,0,-.95,.95]],.010,paint.darkened(.06),Vector3.ZERO,.04,10)
	boot.slab(Vector3(0,-.001,-.095),Vector3(.120,.034,.097),STEEL,Vector3(.55,0,0),Vector2(.83,.85))
	for i in 3:
		boot.slab(Vector3(0,-.082,.060-i*.062),Vector3(.147,.020,.036),WEBBING)
	finish(boot,joints[2],false)
	var cap := Piece.new()
	cap.slab(Vector3(0,-.004,-.036),Vector3(.144,.034,.096),RUBBER,Vector3.ZERO,Vector2(.94,.95),Vector2.ZERO,.010)
	cap.hull(Vector3(0,.012,-.022),[Vector4(-.002,.070,.070,0),Vector4(.026,.062,.058,.006),Vector4(.044,.036,.034,.012)],WEBBING,16)
	cap.shell([[.012,.076,.078,-.020,-1.55,1.55],[.034,.070,.070,-.016,-1.60,1.60],[.054,.046,.046,-.008,-1.7,1.7],[.062,.018,.020,-.002,-1.8,1.8]],.010,dark,Vector3.ZERO,0.0,14)
	cap.slab(Vector3(0,.009,-.077),Vector3(.140,.052,.059),STEEL,Vector3(.16,0,0),Vector2(.81,.83))
	finish(cap,toe,false)

# A weapon fixes the wrist independently of the forearm. Objective props
# keep the closed fist aligned with the arm.
static func view_gauntlet(joint: Node3D, length: float, side: int, tint: Color, weapon := "") -> void:
	var paint := paint_for(tint)
	var dark := paint.darkened(.22)
	var p := Piece.new()
	if weapon != "":
		var wrist := Node3D.new()
		wrist.name = "Wrist"
		joint.get_parent().add_child(wrist)
		wrist.position = joint.position
		if side > 0: wrist.basis = Moves.grip_basis(weapon)
		var glove := Piece.new()
		hand(glove,side,dark,weapon == "sword")
		if side < 0:
			# Padded base of the thumb, snug against the left edge of the handguard.
			glove.limb(Vector3(-.006,.006,-.016),Vector3(-.014,.026,-.061),.030,.020,RUBBER,12)
			glove.limb(Vector3(-.019,.026,-.060),Vector3(-.015,.054,-.089),.017,.015,WEBBING,10)
			glove.slab(Vector3(-.033,.016,-.045),Vector3(.009,.025,.048),dark,Vector3(.34,0,0))
		else:
			glove.limb(Vector3(-.001,.010,-.014),Vector3(-.025,.012,-.043),.024,.017,RUBBER)
		finish(glove,wrist,false,true)
		p.limb(Vector3.ZERO,Vector3(0,.065,0),.037,.042,RUBBER,12)
	else:
		view_fist(p,side,paint,dark)
	# Forearm: under-suit, cuff ring and a flared gauntlet with an inset spine.
	# Continue the sleeve out of frame when reaching for a high magazine.
	var sleeve := [Vector4(.044,.040,.043,0),Vector4(length*.39,.050,.054,0),Vector4(length*.74,.063,.067,0),Vector4(length,.066,.068,0)]
	if weapon != "": sleeve.append(Vector4(length+.28,.076,.076,0))
	p.hull(Vector3.ZERO,sleeve,FABRIC,18)
	p.plate(Vector3(0,length*.215,0),Vector3(.100,.018,.102),STEEL,0.0,18)
	p.shell([[length*.27,.056,.059,0,-PI,PI],[length*.40,.063,.066,0,-PI,PI],[length*.62,.074,.077,0,-PI,PI],[length*.82,.080,.083,0,-PI,PI]],.011,paint,Vector3.ZERO,0.0,28)
	p.shell([[length*.31,.060,.071,0,-.42,.42],[length*.55,.074,.084,0,-.52,.52],[length*.78,.082,.093,0,-.46,.46]],.008,dark,Vector3.ZERO,0.0,10)
	for i in 3:
		p.shell([[length*(.44+i*.075),.078,.0885+i*.0032,0,-.20,.20],[length*(.455+i*.075),.078,.0892+i*.0032,0,-.20,.20]],.004,STEEL,Vector3.ZERO,0.0,4)
	p.shell([[length*.69,.080,.0965,0,-.15,.15],[length*.702,.080,.0970,0,-.15,.15]],.003,TRIM,Vector3.ZERO,0.0,4)
	finish(p,joint,false,true)

# Local Y runs from the fist up the forearm, with the knuckles facing -Z.
static func view_fist(p: Piece, side: int, paint: Color, dark: Color) -> void:
	p.hull(Vector3.ZERO,[Vector4(-.050,.034,.036,.002),Vector4(-.030,.045,.040,0),Vector4(.020,.046,.042,0),Vector4(.052,.038,.040,0),Vector4(.074,.038,.041,0)],RUBBER,16)
	# Four curled fingers with armoured backs, and a thumb across them.
	for i in 4:
		var x := -.034+i*.0228
		var drop := absf(i-1.5)*.003
		p.finger([Vector3(x,-.012-drop,-.034),Vector3(x,-.034-drop,-.062),Vector3(x*.96,-.062-drop,-.046),Vector3(x*.94,-.060-drop,-.016)],.0122,RUBBER)
		p.limb(Vector3(x,-.014-drop,-.044),Vector3(x,-.030-drop,-.064),.0112,.0104,STEEL,6)
	p.finger([Vector3(-side*.040,.010,.008),Vector3(-side*.050,-.024,-.016),Vector3(-side*.030,-.052,-.036)],.0140,RUBBER)
	p.shell([[-.010,.046,.050,.004,-1.0,1.0],[.018,.050,.054,.004,-1.15,1.15],[.046,.044,.050,.002,-1.0,1.0]],.008,paint,Vector3.ZERO,.02,10)
	p.shell([[.004,.050,.058,.004,-.42,.42],[.032,.050,.058,.003,-.42,.42]],.005,dark,Vector3.ZERO,0.0,6)
