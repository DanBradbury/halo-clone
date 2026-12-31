extends "res://temple_kit.gd"
## Shared by the built, rather than carved, maps: sloped walls and parapets, ceiling fittings, and trim that
## finishes every wall once its neighbours are known.

## A box between two points on a slope that keeps its ends upright, so it meets the walls at both ends without a
## wedge of daylight. `rise` is the way its sides point: straight up for a wall, or leaning in for a coving.
func _sloped(a: Vector3, b: Vector3, rise: Vector3, thick: float, surface: String, solid := false) -> void:
	a = _at(a)
	b = _at(b)
	rise = _at(rise)
	var way := b-a
	var frame := Basis(way,rise,way.cross(rise).normalized()*thick)
	var center := (a+b+rise)*.5
	_batches[surface if solid else surface+"_detail"].append(Transform3D(frame,center))
	if not solid: return
	var points := PackedVector3Array()
	for x: float in [-.5,.5]:
		for y: float in [-.5,.5]:
			for z: float in [-.5,.5]: points.append(frame*Vector3(x,y,z))
	var collider := CollisionShape3D.new()
	collider.shape = ConvexPolygonShape3D.new()
	collider.shape.points = points
	collider.position = center
	_static_body.add_child(collider)

## A low wall with a cap and an end post, level or along a ramp.
func _parapet(a: Vector3, b: Vector3, surface: String, height := 1.0) -> void:
	var way := (b-a).normalized()
	_sloped(a,b,Vector3.UP*height,.3,surface,true)
	# The trim stops just short of the ends, inside the posts.
	var from := a+way*.02
	var to := b-way*.02
	_sloped(from,to,Vector3.UP*.16,.38,"monolith")
	_sloped(from+Vector3.UP*(height-.05),to+Vector3.UP*(height-.05),Vector3.UP*.12,.42,"monolith")
	_sloped(from+Vector3.UP*(height-.14),to+Vector3.UP*(height-.14),Vector3.UP*.05,.35,"bronze")
	for foot: Vector3 in [a+way*.2,b-way*.2]:
		_box(foot+Vector3.UP*(height*.5+.06),Vector3(.46,height+.24,.46),"monolith")

func _ramp_rails(foot: Vector3, lip: Vector3, width: float, surface: String, height := 1.0) -> void:
	var side := (lip-foot).cross(Vector3.UP).normalized()*(width*.5-.17)
	for s: int in [-1,1]: _parapet(foot+side*s,lip+side*s,surface,height)

## A ceiling light in a dark housing.
func _strip(at: Vector3, size: Vector3) -> void:
	_box(at,size,"lamp")
	_box(at+Vector3.UP*size.y*.35,Vector3(size.x+.24,size.y*.8,size.z+.24),"monolith")

## Beams from a to b along `axis` at each of these places, under a ceiling at height `under`.
func _beams(axis: String, a: float, b: float, places: Array, under: float) -> void:
	for at: float in places:
		_place(axis,at,(a+b)*.5,under-.13,Vector3(b-a,.3,.5),"deck")
		_place(axis,at,(a+b)*.5,under-.29,Vector3(b-a,.05,.16),"bronze")

## Every wall as it goes up, so that _finish_walls can trim it once its neighbours are known.
var _walls: Array[Dictionary] = []
var _wall_now := []
## Where each sign is and half its width.
var _captions: Array[Array] = []

func _wall(axis: String, at: float, from: float, to: float, y0: float, y1: float, surface: String, holes := []) -> void:
	_wall_now = [y0,y1,holes]
	super(axis,at,from,to,y0,y1,surface,holes)
	_wall_now = []

func _panel(axis: String, at: float, a: float, b: float, y0: float, y1: float, surface: String, thick := T) -> void:
	super(axis,at,a,b,y0,y1,surface,thick)
	if b-a < .02 or y1-y0 < .02: return
	var wall := {"axis": axis,"at": at,"a": a,"b": b,"y0": y0,"y1": y1,"thick": thick,"quarter": _quarter,"side": _side,
		"foot": true,"head": true,"full": y1-y0,"open": [true,true]}
	if _wall_now:
		wall.full = _wall_now[1]-_wall_now[0]
		wall.foot = y0 == _wall_now[0]
		wall.head = y1 == _wall_now[1]
		for hole: Array in _wall_now[2]:
			# Doorways and windows bring their own frame.
			if is_equal_approx(a,hole[1]) or is_equal_approx(a,hole[0]): wall.open[0] = false
			if is_equal_approx(b,hole[0]) or is_equal_approx(b,hole[1]): wall.open[1] = false
	_walls.append(wall)

func _label(caption: String, pos: Vector3, yaw: float, scale_per_pixel: float, tint: Color) -> void:
	super(caption,pos,yaw,scale_per_pixel,tint)
	_captions.append([_at(pos),caption.length()*17*scale_per_pixel])

## Whether something put up here would cover a sign.
func _captioned(at: Vector3) -> bool:
	at = _at(at)
	for caption: Array in _captions:
		var off: Vector3 = at-caption[0]
		if Vector2(off.x,off.z).length() < caption[1]+.5 and absf(off.y) < 5: return true
	return false

## Skirting, a cornice, ribs and end caps for every wall. They also cover the joints where walls, floors and ceilings meet.
func _finish_walls() -> void:
	var solids: Array[Transform3D] = []
	for key: String in _batches:
		if not key.ends_with("_detail"):
			for box: Transform3D in _batches[key]: solids.append(box.affine_inverse())
	for wall in _walls:
		_quarter = wall.quarter
		_side = wall.side
		var length: float = wall.b-wall.a
		var tall: float = wall.y1-wall.y0
		var middle: float = (wall.a+wall.b)*.5
		if wall.foot:
			_place(wall.axis,wall.at,middle,wall.y0+.15,Vector3(length+.04,.34,wall.thick+.12),"monolith")
			_place(wall.axis,wall.at,middle,wall.y0+.35,Vector3(length+.04,.05,wall.thick+.07),"bronze")
		if wall.head:
			# Tall walls run up behind the ceiling, so their cornice reaches down below it.
			var drop := .62 if wall.full > 5 else .3
			_place(wall.axis,wall.at,middle,wall.y1-drop*.5+.02,Vector3(length+.04,drop+.04,wall.thick+.12),"monolith")
		if wall.foot and wall.head:
			if tall > 2 and length > 6:
				var bays := floori(length/4.4)
				for i in range(1,bays):
					var along: float = lerpf(wall.a,wall.b,float(i)/bays)
					var spot := Vector3(along,wall.y0+tall*.5,wall.at) if wall.axis == "x" else Vector3(wall.at,wall.y0+tall*.5,along)
					if _captioned(spot): continue
					_place(wall.axis,wall.at,along,wall.y0+tall*.5,Vector3(.46,tall-.02,wall.thick+.16),"monolith")
					_place(wall.axis,wall.at,along,wall.y0+tall*.5,Vector3(.1,tall*.45,wall.thick+.2),"bronze")
		for end in 2:
			if not wall.open[end]: continue
			var edge: float = wall.b if end else wall.a
			var out := .06 if end else -.06
			var probe := Vector3(edge+out,wall.y0+tall*.5,wall.at) if wall.axis == "x" else Vector3(wall.at,wall.y0+tall*.5,edge+out)
			probe = _at(probe)
			var buried := false
			for solid in solids:
				var off := (solid*probe).abs()
				if off[off.max_axis_index()] < .5:
					buried = true
					break
			if buried: continue
			_place(wall.axis,wall.at,edge-signf(out)*.16,wall.y0+tall*.5+.02,Vector3(.4,tall+.06,wall.thick+.2),"monolith")
	_quarter = 0
	_side = 1
	_walls.clear()

func _strut(a: Vector3, b: Vector3, width: float, paint: String) -> void:
	_box((a+b)*.5,Vector3(width,width,(b-a).length()),paint,false,Basis.looking_at(b-a).get_euler())
