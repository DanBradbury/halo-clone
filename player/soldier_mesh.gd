extends RefCounted
## Sculpted armour: the first-person gauntlets, and the shapes the guns are built from. soldier_body.gd is the suit others see.

const FABRIC := Color("#25292c")
const RUBBER := Color("#1b1e21")
const STEEL := Color("#50575b")
const WEBBING := Color("#33383a")
# Vertex alpha tags parts for the armour shader: .85 is lit trim.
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
