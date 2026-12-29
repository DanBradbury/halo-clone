extends Node3D
## A man cannon in the same machined steel as the lifts: a large launch turbine in a cradle of two raked arms, with
## split collars around the first stretch of the arc. Lights run toward the muzzle and flare with a launch.
## The colliders are part of the map, and the trigger and trajectory belong to TempleKit.
const Look = preload("res://look/look.gd")
const Lift = preload("res://look/lift.gd")
const STEEL := Lift.STEEL
const RIM := Lift.RIM
const PLATE := Lift.PLATE
const GASKET := Lift.GASKET
const SAFETY := Lift.SAFETY
const LAMP := Lift.LAMP
## How much wider than a lift the turbine is.
const TURBINE := 1.40
## The arms' inner and outer sides. They match the colliders in the map.
const INNER := 1.15
const OUTER := 1.50

var turbine := ShaderMaterial.new()
var housing := ShaderMaterial.new()
var exhaust := ShaderMaterial.new()
var lamp := OmniLight3D.new()
var tilt: float
var pulse: Tween

func _init(at: Vector3, launch: Vector3, tint: Color) -> void:
	position = at
	basis = Basis.looking_at(launch*Vector3(1,0,1))
	tilt = atan2(launch.y,Vector2(launch.x,launch.z).length())
	if not Lift.deck: Lift.deck = Lift._build_deck()
	turbine.shader = preload("res://look/lift.gdshader")
	housing.shader = preload("res://look/man_cannon.gdshader")
	for metal: ShaderMaterial in [turbine,housing]:
		metal.set_shader_parameter("tint",tint)
		metal.set_shader_parameter("wear",Look.DETAIL)
	var deck := _part(Lift.deck,turbine)
	deck.scale = Vector3(TURBINE,1,TURBINE)
	deck.position.y = .035
	_part(_build_housing(),housing).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	exhaust.shader = preload("res://look/updraft.gdshader")
	exhaust.set_shader_parameter("tint",tint)
	exhaust.set_shader_parameter("noise_map",Look.DETAIL)
	var air := CylinderMesh.new()
	air.bottom_radius = .48
	air.top_radius = .68
	air.height = 3.2
	air.rings = 10
	air.cap_bottom = false
	air.cap_top = false
	# One wash straight off the turbine, and one that leaves through the collars.
	var wash := _part(air,exhaust)
	wash.scale = Vector3(1.45,.62,1.45)
	wash.position.y = 1.08
	var jet := _part(air,exhaust)
	jet.basis = Basis(Vector3.RIGHT,tilt-PI/2)*Basis.from_scale(Vector3(1.6,1.25,1.6))
	jet.position = _path(.7)+jet.basis.y*1.6
	lamp.position = Vector3(0,.7,-.3)
	lamp.light_color = tint
	lamp.light_energy = .8
	lamp.omni_range = 4.2
	add_child(lamp)

func _part(shape: Mesh, material: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = shape
	part.material_override = material
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(part)
	return part

func fire() -> void:
	if pulse: pulse.kill()
	_power(1.0)
	pulse = create_tween()
	pulse.tween_method(_power,1.0,0.0,.9).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

func _power(value: float) -> void:
	for material: ShaderMaterial in [turbine,housing,exhaust]: material.set_shader_parameter("boost",value)
	lamp.light_energy = .8+value*2.4

## The middle of a rider's body `ahead` metres in front of the pad.
func _path(ahead: float) -> Vector3:
	return Vector3(0,.95+ahead*tan(tilt),-ahead)

# ---- The housing, baked into one draw ----------------------------------------
# UV.x marks the light inlays, and UV.y how far along the cannon they sit, from 0 at the back to 1 at the muzzle.
# Outlines are side views given as (forward, up).

var _mesh := SurfaceTool.new()

## A flat four-sided face, turned to look along `out`.
func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, paint: Color, out: Vector3, along := 0.0) -> void:
	_fan([a,b,c,d],paint,out,along)

func _fan(points: Array, paint: Color, out: Vector3, along := 0.0) -> void:
	for i in range(1,points.size()-1): _triangle(points[0],points[i],points[i+1],paint,out,along)

func _triangle(a: Vector3, b: Vector3, c: Vector3, paint: Color, out: Vector3, along := 0.0) -> void:
	var normal := (c-a).cross(b-a).normalized()
	if normal.dot(out) < 0:
		normal = -normal
		var swap := b
		b = c
		c = swap
	_mesh.set_normal(normal)
	_mesh.set_color(paint.srgb_to_linear())
	_mesh.set_uv(Vector2(float(paint == LAMP),along))
	for point: Vector3 in [a,b,c]: _mesh.add_vertex(point)

func _at(x: float, p: Vector2) -> Vector3:
	return Vector3(x,p.y,-p.x)

## A plate cut to `outline`, from x0 to x1, with a turned edge on both sides.
func _plate(outline: Array, x0: float, x1: float, bevel: float, paint: Color, edge: Color) -> void:
	var ring := PackedVector2Array(outline)
	if Geometry2D.is_polygon_clockwise(ring): ring.reverse()
	var count := ring.size()
	var inset := PackedVector2Array()
	var outward: Array[Vector2] = []
	for i in count: outward.append((ring[(i+1)%count]-ring[i]).normalized().orthogonal()*-1.0)
	# Whichever way the outline winds, the outward side is the one that is not inside it.
	if Geometry2D.is_point_in_polygon((ring[0]+ring[1])*.5+outward[0]*.002,ring):
		for i in count: outward[i] = -outward[i]
	for i in count:
		var a := outward[posmod(i-1,count)]
		var b := outward[i]
		inset.append(ring[i]-(a+b)/(1.0+a.dot(b))*bevel)
	var faces := Geometry2D.triangulate_polygon(inset)
	for side: int in [-1,1]:
		var face := x0 if side < 0 else x1
		var shoulder := face-side*bevel
		for i in range(0,faces.size(),3):
			_triangle(_at(face,inset[faces[i]]),_at(face,inset[faces[i+1]]),_at(face,inset[faces[i+2]]),paint,Vector3.RIGHT*side)
		for i in count:
			var j := (i+1)%count
			var out := _at(0,outward[i])
			_quad(_at(face,inset[i]),_at(face,inset[j]),_at(shoulder,ring[j]),_at(shoulder,ring[i]),edge,out+Vector3.RIGHT*side)
	for i in count:
		var j := (i+1)%count
		_quad(_at(x0+bevel,ring[i]),_at(x0+bevel,ring[j]),_at(x1-bevel,ring[j]),_at(x1-bevel,ring[i]),paint,_at(0,outward[i]))

## A stripe of `width` laid on the side of an arm from `a` to `b`.
func _inlay(x: float, side: float, a: Vector2, b: Vector2, width: float, paint: Color, along := 0.0) -> void:
	var across := (b-a).normalized().orthogonal()*width*.5
	_quad(_at(x,a-across),_at(x,b-across),_at(x,b+across),_at(x,a+across),paint,Vector3.RIGHT*side,along)

func _bolt(x: float, side: float, at: Vector2) -> void:
	for layer: Array in [[.034,.002,GASKET],[.022,.005,RIM]]:
		var points := []
		for i in 8: points.append(_at(x+side*layer[1],at+Vector2.from_angle(TAU*i/8)*layer[0]))
		_fan(points,layer[2],Vector3.RIGHT*side)

func _build_housing() -> ArrayMesh:
	_mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	var aim := Vector2(cos(tilt),sin(tilt))
	var up := Vector2(-aim.y,aim.x)
	# The raked half of each arm turns about this point.
	var fin := Vector2(1.2,1.15)
	var spot := func(along: float, rise: float) -> Vector2: return fin+aim*along+up*rise
	# The bed the turbine is let into.
	_bed()
	for s: int in [-1,1]:
		var x0 := minf(s*INNER,s*OUTER)
		var x1 := maxf(s*INNER,s*OUTER)
		var body := [Vector2(-1.6,.03),Vector2(-1.6,.52),Vector2(-1.34,.80),spot.call(-1.22,.34),
			spot.call(1.12,.36),spot.call(1.3,.18),spot.call(1.3,-.24),spot.call(1.16,-.36),spot.call(-.05,-.36),Vector2(1.4,.03)]
		_plate(body,x0,x1,.04,STEEL,RIM)
		_plate([Vector2(-1.66,0),Vector2(-1.66,.09),Vector2(1.46,.09),Vector2(1.46,0)],x0-.05,x1+.05,.02,GASKET,PLATE)
		# Armour on the outside, split by dark seams.
		var skin := s*OUTER
		var shell := func(outline: Array) -> void: _plate(outline,minf(skin,skin+s*.035),maxf(skin,skin+s*.035),.012,PLATE,STEEL)
		shell.call([Vector2(-1.5,.17),Vector2(-1.5,.49),Vector2(-1.29,.70),Vector2(-.72,.70),Vector2(-.72,.17)])
		shell.call([Vector2(-.64,.17),Vector2(-.64,.70),Vector2(-.12,.70),Vector2(.30,.48),Vector2(.30,.17)])
		shell.call([spot.call(-.62,-.25),spot.call(-.62,.25),spot.call(.38,.25),spot.call(.38,-.25)])
		shell.call([spot.call(.46,-.25),spot.call(.46,.25),spot.call(1.06,.25),spot.call(1.19,.12),spot.call(1.19,-.18),spot.call(1.11,-.25)])
		var outside := skin+s*.037
		for at: Vector2 in [Vector2(-1.42,.25),Vector2(-.80,.25),Vector2(-.80,.62),Vector2(-.56,.25),Vector2(.22,.25),
				spot.call(-.54,.17),spot.call(-.54,-.17),spot.call(.30,.17),spot.call(.30,-.17),spot.call(.54,-.17)]: _bolt(outside,s,at)
		for i in 4: _inlay(outside,s,Vector2(-1.36+i*.12,.33),Vector2(-1.24+i*.12,.57),.05,SAFETY)
		for i in 3: _inlay(outside,s,spot.call(.70+i*.12,-.12),spot.call(.82+i*.12,.14),.05,SAFETY)
		# A light line on the outside points the way, in dashes that shorten toward the muzzle.
		_inlay(outside,s,spot.call(-.44,0),spot.call(.20,0),.10,GASKET)
		for i in 4: _inlay(outside+s*.003,s,spot.call(-.41+i*.155,0),spot.call(-.41+i*.155+.12,0),.045,LAMP,.35+i*.1)
		# Inside, lamps in a dark channel run from the back of the pad to the muzzle.
		var inside := s*INNER-s*.003
		var run := [Vector2(-1.42,.46),Vector2(-.30,.50),spot.call(-.62,.02),spot.call(1.16,.02)]
		for leg in 3: _inlay(inside,-s,run[leg],run[leg+1],.17,GASKET)
		for leg in 3:
			var steps: int = [6,2,8][leg]
			var before: int = [0,6,8][leg]
			for i in steps:
				var a: Vector2 = run[leg].lerp(run[leg+1],(i+.10)/steps)
				var b: Vector2 = run[leg].lerp(run[leg+1],(i+.90)/steps)
				_inlay(inside-s*.003,-s,a,b,.075,LAMP,float(before+i)/16)
		# Cooling slots across the top of the back half.
		for i in 7:
			var z := 1.22-i*.16
			_quad(Vector3(x0+.07,.8+.002,z),Vector3(x1-.07,.8+.002,z),Vector3(x1-.07,.8+.002,z-.085),Vector3(x0+.07,.8+.002,z-.085),GASKET,Vector3.UP)
	for i in 3:
		var seat: Vector2 = spot.call(-.35+i*.62,.42)
		_collar(_at(0,seat),i)
	_mesh.index()
	return _mesh.commit()

func _bed() -> void:
	const W := 1.12
	const BACK := 1.52
	const FRONT := -1.38
	const TOP := .034
	_quad(Vector3(-W,TOP,BACK),Vector3(W,TOP,BACK),Vector3(W,TOP,FRONT),Vector3(-W,TOP,FRONT),GASKET,Vector3.UP)
	for z: float in [BACK,FRONT]:
		var lip := z+signf(z)*.09
		_quad(Vector3(-W,TOP,z),Vector3(W,TOP,z),Vector3(W,.0,lip),Vector3(-W,.0,lip),RIM,Vector3.UP)
	# Tread plates fill the corners around the turbine.
	for s: int in [-1,1]:
		for end: int in [-1,1]:
			var rim := BACK-.05 if end > 0 else FRONT+.05
			var points := [Vector3(s*(W-.04),TOP+.012,rim),Vector3(s*.03,TOP+.012,rim)]
			for i in 9:
				var angle := lerpf(.03,PI/2-.22,i/8.0)
				points.append(Vector3(s*sin(angle),0,end*cos(angle))*1.17+Vector3.UP*(TOP+.012))
			points.append(Vector3(s*(W-.04),TOP+.012,points[-1].z))
			# Fan out from the outer corner, which can see every other point.
			_fan(points,PLATE,Vector3.UP)
	for i in 5:
		for s: int in [-1,1]:
			var x := s*(.16+i*.2)
			_quad(Vector3(x-.05,.049,BACK-.09),Vector3(x+.05,.049,BACK-.09),Vector3(x+.05-s*.07,.049,BACK-.21),Vector3(x-.05-s*.07,.049,BACK-.21),SAFETY,Vector3.UP)

## A split ring around the start of the flight: a steel rib standing on each arm, with a light let into its inner face.
func _collar(middle: Vector3, index: int) -> void:
	var axis := Vector3(0,sin(tilt),-cos(tilt))
	var rise := Vector3(0,cos(tilt),sin(tilt))
	const R := 1.22
	const THICK := .17
	const HALF := .11
	const STEPS := 14
	for s: int in [-1,1]:
		# Any lower and the ring would come out through the inner side of the arm.
		var from := -.2
		var to := .92-index*.10
		var ray := func(i: float) -> Vector3:
			var angle := lerpf(from,to,i/STEPS)
			return Vector3.RIGHT*s*cos(angle)+rise*sin(angle)
		var spot := func(i: float, r: float, w: float) -> Vector3: return middle+ray.call(i)*r+axis*w
		for i in STEPS:
			var n: Vector3 = ray.call(i+.5)
			# Taper toward the tip.
			var outer_a := R+THICK*(1.0-.45*float(i)/STEPS)
			var outer_b := R+THICK*(1.0-.45*float(i+1)/STEPS)
			_quad(spot.call(i,R,-HALF),spot.call(i+1,R,-HALF),spot.call(i+1,R,HALF),spot.call(i,R,HALF),GASKET,-n)
			_quad(spot.call(i,outer_a,-HALF+.03),spot.call(i+1,outer_b,-HALF+.03),spot.call(i+1,outer_b,HALF-.03),spot.call(i,outer_a,HALF-.03),STEEL,n)
			for side: int in [-1,1]:
				_quad(spot.call(i,R,side*HALF),spot.call(i+1,R,side*HALF),spot.call(i+1,outer_b-.03,side*HALF),spot.call(i,outer_a-.03,side*HALF),
					PLATE if i%2 else STEEL,axis*side)
				_quad(spot.call(i,outer_a-.03,side*HALF),spot.call(i+1,outer_b-.03,side*HALF),spot.call(i+1,outer_b,side*(HALF-.03)),
					spot.call(i,outer_a,side*(HALF-.03)),RIM,n+axis*side)
			if i < STEPS-1:
				_quad(spot.call(i+.08,R-.004,-.035),spot.call(i+.92,R-.004,-.035),spot.call(i+.92,R-.004,.035),spot.call(i+.08,R-.004,.035),LAMP,-n,.62+index*.17)
				# The back face shows riders the way in.
				_quad(spot.call(i+.1,R+.03,-HALF-.003),spot.call(i+.9,R+.03,-HALF-.003),spot.call(i+.9,R+.055,-HALF-.003),
					spot.call(i+.1,R+.055,-HALF-.003),LAMP,-axis,.62+index*.17)
		var tip := R+THICK*.55
		_quad(spot.call(STEPS,R,-HALF),spot.call(STEPS,tip,-HALF),spot.call(STEPS,tip,HALF),spot.call(STEPS,R,HALF),RIM,ray.call(STEPS+3))
