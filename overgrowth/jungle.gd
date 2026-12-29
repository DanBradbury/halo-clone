extends RefCounted
## The rainforest around Overgrowth, grown in code: trees, undergrowth, vines, boulders, hills and a waterfall.
## Nothing here is solid. The map script adds the few trunks and boulders that players can touch.

const Look = preload("res://look/look.gd")
const ATLAS := preload("res://overgrowth/foliage.png")
const BROAD := Vector2(0,0)
const FERN := Vector2(1,0)
const VINE := Vector2(0,1)
const CROWN := Vector2(1,1)

static var _leaf: ShaderMaterial
static var _bark: ShaderMaterial

static func leaf() -> ShaderMaterial:
	if not _leaf:
		_leaf = ShaderMaterial.new()
		_leaf.shader = preload("res://overgrowth/foliage.gdshader")
		_leaf.set_shader_parameter("atlas",ATLAS)
	return _leaf

static func bark() -> ShaderMaterial:
	if not _bark:
		_bark = ShaderMaterial.new()
		_bark.shader = preload("res://overgrowth/bark.gdshader")
		_bark.set_shader_parameter("detail",Look.DETAIL)
		_bark.set_shader_parameter("detail_normal",Look.DETAIL_NORMAL)
	return _bark

## Collects triangles for one mesh.
class Growth:
	var st := SurfaceTool.new()
	var count := 0

	func _init() -> void:
		st.begin(Mesh.PRIMITIVE_TRIANGLES)

	func point(at: Vector3, normal: Vector3, uv: Vector2, swing := 0.0, light := 1.0) -> int:
		st.set_color(Color(swing,light,0))
		st.set_normal(normal)
		st.set_uv(uv)
		st.add_vertex(at)
		count += 1
		return count-1

	func face(a: int, b: int, c: int, d: int) -> void:
		for i: int in [a,b,c,b,d,c]: st.add_index(i)

	## A leaf card standing on `foot`. `middle` is the crown's centre, which the normals point away from.
	func card(foot: Vector3, right: Vector3, up: Vector3, tile: Vector2, middle: Vector3, swing := 1.0, light := 1.0, bend := Vector3.ZERO) -> void:
		var rows := 3 if bend != Vector3.ZERO else 2
		var last := -1
		for row in rows:
			var t := float(row)/(rows-1)
			var pair := []
			for s: int in [-1,1]:
				var at := foot+right*s*.5+up*t+bend*t*t
				var normal := (at-middle).normalized()
				pair.append(point(at,(normal+Vector3.UP*.35).normalized(),(tile+Vector2(.5+s*.492,1.0-(.008+t*.984)))*.5,swing*(.35+.65*t),light))
			if last >= 0: face(last,last+1,pair[0],pair[1])
			last = pair[0]

	## A tapering limb through `path`; the radius at each point is `thick`. Buttress roots flare the first metres.
	func limb(path: Array, thick: Array, sides := 9, fins := 0, seed_turn := 0.0) -> void:
		var along := 0.0
		var last := -1
		for i in path.size():
			var ahead: Vector3 = (path[mini(i+1,path.size()-1)]-path[maxi(i-1,0)]).normalized()
			var x := ahead.cross(Vector3.FORWARD if absf(ahead.z) < .8 else Vector3.RIGHT).normalized()
			var z := x.cross(ahead)
			if i > 0: along += path[i].distance_to(path[i-1])
			var first := -1
			for s in sides+1:
				var a := TAU*s/sides
				var out := x*cos(a)+z*sin(a)
				var flare := 0.0
				if fins: flare = pow(maxf(0.0,cos((a+seed_turn)*fins*.5)),6.0)*2.3*pow(maxf(0.0,1.0-along/4.2),2.0)
				var id := point(path[i]+out*thick[i]*(1.0+flare),out,Vector2(float(s)/sides*3.0,along))
				if first < 0: first = id
			if last >= 0:
				for s in sides: face(last+s,last+s+1,first+s,first+s+1)
			last = first

	func mesh(tangents := false) -> ArrayMesh:
		if tangents: st.generate_tangents()
		return st.commit()

static func _on_ball(rng: RandomNumberGenerator) -> Vector3:
	return Vector3(rng.randfn(),rng.randfn(),rng.randfn()).normalized()

## A rainforest giant: bare flared trunk, a few heavy limbs, and a crown held high above the canopy line.
static func tree(number: int, height: float, girth: float) -> Array[ArrayMesh]:
	var rng := RandomNumberGenerator.new()
	rng.seed = 900+number*37
	var wood := Growth.new()
	var green := Growth.new()
	var path := []
	var thick := []
	var drift := Vector3(rng.randf_range(-1,1),0,rng.randf_range(-1,1))
	for i in 12:
		var t := i/11.0
		path.append(Vector3(0,t*height-.6,0)+drift*1.6*t*t+Vector3(sin(t*5+number),0,cos(t*4+number))*.22*t)
		thick.append(girth*lerpf(1.0,.34,pow(t,.8)))
	wood.limb(path,thick,20,5,rng.randf()*TAU)
	var crowns := [[path[11]+Vector3.UP*1.2,rng.randf_range(3.2,4.2)]]
	for n in 6:
		var start: Vector3 = path[7+n%4]
		var a := TAU*n/6.0+rng.randf_range(-.4,.4)
		var reach := rng.randf_range(3.6,6.2)
		var tip := start+Vector3(cos(a)*reach,rng.randf_range(1.6,3.8),sin(a)*reach)
		wood.limb([start,start.lerp(tip,.5)+Vector3.UP*.3,tip],[girth*.30,girth*.18,girth*.07],7)
		crowns.append([tip,rng.randf_range(2.4,3.5)])
	for crown: Array in crowns:
		var middle: Vector3 = crown[0]
		var radius: float = crown[1]
		for i in 17:
			var out := _on_ball(rng)
			out.y = out.y*.55+.12
			var at: Vector3 = middle+out*radius*rng.randf_range(.45,1.0)
			var face_dir := (out+_on_ball(rng)*.6).normalized()
			var right := face_dir.cross(Vector3.UP).normalized()*rng.randf_range(2.9,4.3)
			var up := right.normalized().cross(face_dir).normalized()*right.length()
			green.card(at-up*.5,right,up,CROWN,middle-Vector3.UP*radius*.5,.8,clampf(.30+out.y*.8+rng.randf()*.35,0,1))
	for i in 5:
		# Lianas trail from the limbs.
		var crown: Array = crowns[1+i%6]
		var a := rng.randf()*TAU
		green.card(crown[0]+Vector3(0,-rng.randf_range(3.5,5.5),0),Vector3(cos(a),0,sin(a))*2.2,Vector3.UP*5.0,VINE,crown[0],.7,.6)
	return [wood.mesh(true),green.mesh()]

static func palm(number: int) -> Array[ArrayMesh]:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5100+number
	var wood := Growth.new()
	var green := Growth.new()
	var tall := rng.randf_range(3.5,6.5)
	var lean := Vector3(rng.randf_range(-1,1),0,rng.randf_range(-1,1))*.9
	var path := []
	var thick := []
	for i in 7:
		var t := i/6.0
		path.append(Vector3(0,t*tall-.2,0)+lean*t*t)
		thick.append(lerpf(.21,.12,t))
	wood.limb(path,thick,8)
	fronds(green,rng,path[6],13,2.9,.75)
	return [wood.mesh(true),green.mesh()]

static func fronds(green: Growth, rng: RandomNumberGenerator, at: Vector3, amount: int, length: float, lift: float) -> void:
	for i in amount:
		var a := TAU*i/amount+rng.randf_range(-.2,.2)
		var out := Vector3(cos(a),0,sin(a))
		var size := length*rng.randf_range(.75,1.1)
		var up := (out+Vector3.UP*rng.randf_range(lift*.5,lift*1.5)).normalized()*size
		green.card(at,out.cross(Vector3.UP)*size*.52,up,FERN,at-Vector3.UP*size*.6,1.0,rng.randf_range(.55,1.0),Vector3.DOWN*size*rng.randf_range(.35,.7))

static func fern(number: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7300+number
	var green := Growth.new()
	fronds(green,rng,Vector3.ZERO,9,1.0,.8)
	return green.mesh()

static func bush(number: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 8100+number
	var green := Growth.new()
	for i in 13:
		var a := TAU*i/13.0+rng.randf_range(-.2,.2)
		var out := Vector3(cos(a),0,sin(a))
		var size := rng.randf_range(1.1,1.9)
		var right := (out.cross(Vector3.UP)+out*rng.randf_range(-.5,.5)).normalized()*size
		green.card(out*rng.randf_range(.05,.75)-Vector3.UP*.15,right,(Vector3.UP+out*rng.randf_range(.1,.8)).normalized()*size,BROAD,Vector3.DOWN*.4,.7,rng.randf_range(.45,1.0))
	return green.mesh()

## A curtain of creeper, one metre square, hanging down from its origin and facing +Z.
static func curtain(number: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9100+number
	var green := Growth.new()
	for i in 2:
		green.card(Vector3(rng.randf_range(-.1,.1),-1,.03+.05*i),Vector3.RIGHT*(1.0 if i == 0 else -1.0),Vector3.UP,VINE,Vector3(0,-.5,-1.2),0.0,.62+.3*i)
	return green.mesh()

## A weathered boulder of about one metre radius.
static func rock(number: int) -> ArrayMesh:
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 14
	ball.rings = 8
	var arrays := ball.get_mesh_arrays()
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var noise := FastNoiseLite.new()
	noise.seed = number
	noise.frequency = .55
	noise.noise_type = FastNoiseLite.TYPE_CELLULAR
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for i in points.size():
		points[i] *= 1.0+noise.get_noise_3dv(points[i]*1.7)*.42
	for i: int in arrays[Mesh.ARRAY_INDEX]: st.add_vertex(points[i])
	st.generate_normals()
	return st.commit()

## A low boulder sunk into whatever it lies on, to be walked over: its back slopes gently down toward -Z, and the crown
## is nearly level. `half` is its reach to the sides, `back` and `front` its reach along -Z and +Z.
static func mound(number: int, half: float, back: float, front: float, height: float) -> ArrayMesh:
	const SIDES := 18
	const RINGS := 7
	var noise := FastNoiseLite.new()
	noise.seed = number
	noise.frequency = 1.1
	var rings := []
	for ring in RINGS+1:
		var r := float(ring)/RINGS
		var points := []
		for i in SIDES:
			var a := TAU*(i+.5*(ring%2))/SIDES
			var out := Vector3(sin(a),0,cos(a))
			var rim := out*Vector3(half,0,front if out.z > 0 else back)*(1.0+noise.get_noise_2dv(Vector2(out.x,out.z)*1.6)*.22)
			var steep := lerpf(5.0,1.8,smoothstep(.1,.9,-out.z))
			var at := rim*r
			at.y = height*(1.0-pow(r,steep))+noise.get_noise_2d(at.x*2.4+9,at.z*2.4)*.07*(1.0-r)-.05*r
			points.append(at)
		rings.append(points)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for ring in RINGS:
		for i in SIDES:
			var j := (i+1)%SIDES
			var a: Vector3 = rings[ring][i]
			var b: Vector3 = rings[ring][j]
			var c: Vector3 = rings[ring+1][i]
			var d: Vector3 = rings[ring+1][j]
			var faces := [a,d,c,a,b,d] if ring%2 == 1 else [a,b,c,b,d,c]
			if ring == 0: faces = [a,d,c]
			for corner: Vector3 in faces: st.add_vertex(corner)
	st.generate_normals()
	return st.commit()

static func spread(parent: Node3D, mesh: Mesh, material: Material, spots: Array, title: String, shadows: bool) -> MultiMeshInstance3D:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = mesh
	many.instance_count = spots.size()
	for i in spots.size(): many.set_instance_transform(i,spots[i])
	var node := MultiMeshInstance3D.new()
	node.multimesh = many
	node.material_override = material
	node.name = title
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node

## Like `spread`, but in eight wedges around the map so the ones behind the camera are skipped.
## Only plants within `shade` metres of the walls cast shadows, and none on the east side:
## the sun stands in the west, so their shadows would never reach the ruin.
static func scatter(parent: Node3D, mesh: Mesh, material: Material, spots: Array, title: String, half: Vector2, shade: float) -> void:
	var groups := {}
	for spot: Transform3D in spots:
		var at := spot.origin
		var near := maxf(absf(at.x)-half.x,absf(at.z)-half.y) < shade and at.x < half.x
		var key := "%d%s" % [int(floorf(fposmod(atan2(at.x,at.z),TAU)/TAU*7.999)),"n" if near else "f"]
		if not groups.has(key): groups[key] = []
		groups[key].append(spot)
	for key: String in groups: spread(parent,mesh,material,groups[key],title+key,key.ends_with("n"))

## Height of the forest floor at a distance `out` beyond the walls.
static func lie(x: float, z: float, half: Vector2, noise: FastNoiseLite) -> float:
	var out := maxf(absf(x)-half.x,absf(z)-half.y)
	if out < 1.5: return -1.4
	var rise := smoothstep(2.0,34.0,out)*5.0+smoothstep(30.0,170.0,out)*(34.0+30.0*noise.get_noise_2d(x*.35,z*.35))
	return -1.2+rise+noise.get_noise_2d(x,z)*2.2*smoothstep(1.5,9.0,out)

static func surround(parent: Node3D, half: Vector2, clearings: Array = []) -> void:
	if DisplayServer.get_name() == "headless": return
	var noise := FastNoiseLite.new()
	noise.seed = 77
	noise.frequency = .035
	_hills(parent,half,noise)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2024
	var open_at := func(x: float, z: float, room: float) -> bool:
		for c: Vector3 in clearings:
			if Vector2(x-c.x,z-c.y).length() < c.z+room: return true
		return false
	# Giants: rejection-sampled so trunks never bunch up, thinning with distance as the hills take over.
	var giants := [[],[],[]]
	var stems: Array[Vector2] = []
	var tries := 0
	while stems.size() < 165 and tries < 4000:
		tries += 1
		var out := 4.5+pow(rng.randf(),1.5)*58.0
		var spot := _ring(rng,half,out)
		var clear: bool = not open_at.call(spot.x,spot.y,2.0)
		for other in stems:
			if other.distance_to(spot) < 6.0+out*.05: clear = false
		if not clear: continue
		stems.append(spot)
		var size := rng.randf_range(1.05,1.70)
		giants[stems.size()%3].append(Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3(size,size*rng.randf_range(.9,1.12),size)),Vector3(spot.x,lie(spot.x,spot.y,half,noise),spot.y)))
	for kind in 3:
		var parts := tree(kind,[22.0,18.0,26.0][kind],[.85,.62,1.10][kind])
		scatter(parent,parts[0],bark(),giants[kind],"Trunks%d" % kind,half,16.0)
		scatter(parent,parts[1],leaf(),giants[kind],"Crowns%d" % kind,half,16.0)
	for layer: Array in [["palm",70,2.5,24.0,1.0,1.9],["bush",860,.9,36.0,1.0,3.0],["fern",420,.8,18.0,1.1,2.4]]:
		var spots := [[],[]]
		for i: int in layer[1]:
			var spot := _ring(rng,half,layer[2]+pow(rng.randf(),1.6)*layer[3])
			if open_at.call(spot.x,spot.y,0.0): continue
			var size := rng.randf_range(layer[4],layer[5])
			spots[i%2].append(Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3.ONE*size),Vector3(spot.x,lie(spot.x,spot.y,half,noise)-.05,spot.y)))
		for v in 2:
			if layer[0] == "palm":
				var parts := palm(v)
				scatter(parent,parts[0],bark(),spots[v],"PalmStems%d" % v,half,0.0)
				scatter(parent,parts[1],leaf(),spots[v],"PalmFronds%d" % v,half,0.0)
			else:
				scatter(parent,bush(v) if layer[0] == "bush" else fern(v),leaf(),spots[v],"%s%d" % [layer[0],v],half,0.0)

static func _ring(rng: RandomNumberGenerator, half: Vector2, out: float) -> Vector2:
	var w := half.x+out
	var d := half.y+out
	var t := rng.randf()*(w+d)*2.0
	if t < w*2: return Vector2(t-w,d if rng.randf() < .5 else -d)
	return Vector2(w if rng.randf() < .5 else -w,t-w*2-d)

static func _hills(parent: Node3D, half: Vector2, noise: FastNoiseLite) -> void:
	const SPOKES := 300
	const RINGS := 84
	var lumps := FastNoiseLite.new()
	lumps.seed = 31
	lumps.noise_type = FastNoiseLite.TYPE_CELLULAR
	lumps.cellular_return_type = FastNoiseLite.RETURN_DISTANCE
	lumps.fractal_type = FastNoiseLite.FRACTAL_NONE
	lumps.frequency = .11
	var points := PackedVector3Array()
	var colors := PackedColorArray()
	for ring in RINGS:
		var radius := lerpf(16.0,330.0,pow(float(ring)/(RINGS-1),1.7))
		for spoke in SPOKES:
			var a := TAU*spoke/SPOKES
			var x := sin(a)*radius
			var z := cos(a)*radius
			var bump := clampf(-lumps.get_noise_2d(x,z)*1.1,0.0,1.0)
			points.append(Vector3(x,lie(x,z,half,noise)+bump*7.5*smoothstep(half.length()+1.0,half.length()+22.0,radius),z))
			colors.append(Color(bump,0,0))
	var normals := PackedVector3Array()
	normals.resize(points.size())
	var indices := PackedInt32Array()
	for ring in RINGS-1:
		for spoke in SPOKES:
			var a := ring*SPOKES+spoke
			var b := ring*SPOKES+(spoke+1)%SPOKES
			indices.append_array([a,b,a+SPOKES,b,b+SPOKES,a+SPOKES])
			var normal := (points[a+SPOKES]-points[a]).cross(points[b]-points[a])
			if normal.y < 0: normal = -normal
			for i: int in [a,b,a+SPOKES,b+SPOKES]: normals[i] += normal
	for i in normals.size(): normals[i] = normals[i].normalized()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var ground := MeshInstance3D.new()
	ground.name = "Hills"
	ground.mesh = mesh
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://overgrowth/hills.gdshader")
	mat.set_shader_parameter("edge",half.length())
	mat.set_shader_parameter("detail",Look.DETAIL)
	ground.material_override = mat
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(ground)

static func waterfall(parent: Node3D, top: Vector3, yaw: float, size: Vector2) -> void:
	if DisplayServer.get_name() == "headless": return
	var sheet := QuadMesh.new()
	sheet.size = size
	var water := ShaderMaterial.new()
	water.shader = preload("res://overgrowth/waterfall.gdshader")
	water.set_shader_parameter("detail",Look.DETAIL)
	for layer in 2:
		var fall := MeshInstance3D.new()
		fall.mesh = sheet
		fall.material_override = water
		fall.transform = Transform3D(Basis(Vector3.UP,yaw),top+Basis(Vector3.UP,yaw)*Vector3(layer*.6,-size.y*.5,layer*.35))
		fall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(fall)
	# Soft spray where it lands.
	var haze := GradientTexture2D.new()
	haze.fill = GradientTexture2D.FILL_RADIAL
	haze.fill_from = Vector2(.5,.5)
	haze.fill_to = Vector2(.5,0)
	haze.gradient = Gradient.new()
	haze.gradient.set_color(0,Color(.85,.95,.95,.42))
	haze.gradient.set_color(1,Color(.85,.95,.95,0))
	var mist := StandardMaterial3D.new()
	mist.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mist.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mist.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mist.albedo_texture = haze
	for i in 4:
		var puff := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2(6.5,4.2)
		puff.mesh = quad
		puff.material_override = mist
		puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		puff.position = top-Vector3.UP*(size.y-2.0-i%2*.8)+Basis(Vector3.UP,yaw)*Vector3((i-1.5)*2.1,0,1.4+i%2*.6)
		parent.add_child(puff)
