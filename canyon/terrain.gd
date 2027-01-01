extends RefCounted
## The ground of Copperhead: a winding box canyon, worked out from a formula so that every machine has the same one.
##
## The canyon looks the same after half a turn, which is what makes it fair: whatever one team has on its left, the
## other has on its left too. +X is east and +Z is south.

const Look = preload("res://look/look.gd")
## Half the length and half the width of the canyon floor, before the walls wander.
const LENGTH := 122.0
const WIDTH := 48.0
## Half the size of the detailed ground, in whole metres. Everything beyond it is scenery.
const HALF := Vector2i(150,92)
## The middle of the west base. The east one is half a turn away.
const BASE := Vector3(-94,0,-6)
## The ledge: how high it runs, and where it starts to climb, levels out, starts down again and is back on the floor.
const LEDGE := 8.0
const LEDGE_RUN := [-80.0,-46.0,-14.0,8.0]
const LEDGE_WIDTH := 9.0
## The ridge that stands off the wall and makes the Slot behind it: where it starts and ends, and how tall it is.
const RIDGE := [16.0,66.0]
const RIDGE_TOP := 9.5
## Rises on the floor: east, south, radius, height. Each has a twin half a turn away, except the one in the middle.
const MOUNDS := [[0,0,25,4.6],[-31,13,17,3.4],[-50,-17,15,2.7],[-62,20,16,3.0],[-20,-20,13,2.0],[-74,33,12,1.8]]

static var _rough: FastNoiseLite
static var _wander: FastNoiseLite
static var _strata: FastNoiseLite

static func _noise(number: int, frequency: float, octaves: int) -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.seed = number
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = frequency
	noise.fractal_octaves = octaves
	return noise

## The middle of the canyon bends one way in the west and the other way in the east, so nobody can see from base to base.
static func bend(x: float) -> float:
	return 12.0*sin(PI*clampf(x/118.0,-1.0,1.0))

## How far inside the walls a spot is, in metres. Negative is inside the rock.
static func depth(x: float, z: float) -> float:
	var across := z-bend(x)
	if not _wander: _wander = _noise(41,.021,3)
	var side := signf(across) if absf(across) > .01 else 1.0
	# Sampled along the wall, and the same for the spot half a turn away.
	var wobble := _wander.get_noise_2d(x*side,70.0)*9.0
	var a := LENGTH-absf(x)
	var b := WIDTH+wobble-absf(across)
	const ROUND := 30.0
	if a < ROUND and b < ROUND: return ROUND-Vector2(ROUND-a,ROUND-b).length()
	return minf(a,b)

static func _even(noise: FastNoiseLite, x: float, z: float) -> float:
	return (noise.get_noise_2d(x,z)+noise.get_noise_2d(-x,-z))*.5

## Where the hills of King of the Hill lie, which need a level floor: how far along, how far across, and the radius.
const LEVEL := [[0.0,0.0,6.5],[-30.0,-45.0,4.2],[-46.0,41.5,3.6]]
static var _levels := []

## The height the formula gives. The ground itself is flat between whole metres: see ground().
static func height(x: float, z: float) -> float:
	var h := _shape_of(x,z)
	if _levels.is_empty():
		for spot: Array in LEVEL:
			var at := Vector2(spot[0],bend(spot[0])+spot[1])
			_levels.append([at,spot[2],_shape_of(at.x,at.y)])
	for spot: Array in _levels:
		var away := minf(Vector2(x,z).distance_to(spot[0]),Vector2(-x,-z).distance_to(spot[0]))
		if away < spot[1]+4.0: h = lerpf(spot[2],h,smoothstep(spot[1]+.8,spot[1]+4.0,away))
	return h

static func _shape_of(x: float, z: float) -> float:
	if not _rough:
		_rough = _noise(7,.030,3)
		_strata = _noise(93,.055,3)
	var inside := depth(x,z)
	var h := _even(_rough,x,z)*2.6
	for mound: Array in MOUNDS:
		for side: int in ([1] if mound[0] == 0 else [1,-1]):
			var away: float = Vector2(x-mound[0]*side,z-mound[1]*side).length()/mound[2]
			# Flat enough on top to fight on.
			if away < 1.0: h += mound[3]*(1.0-smoothstep(.18,1.0,away))
	# Level ground for the bases and the yards in front of them.
	for side: int in [1,-1]:
		var local := Vector2(x-BASE.x*side,z-BASE.z*side)*side
		var yard := Vector2(maxf(0.0,absf(local.x-6.0)-18.0),maxf(0.0,absf(local.y)-16.0)).length()
		h = lerpf(0.0,h,smoothstep(0.0,16.0,yard))
		# The floor slab lies in a shallow bed.
		if absf(local.x) < 10.6 and absf(local.y) < 9.6: h = -.3
	if inside < 8.0: h += 1.3*pow(1.0-clampf(inside/8.0,0.0,1.0),2.0)
	# West of the middle the ledge runs along the north wall and the Slot along the south one. Half a turn swaps them.
	var across := z-bend(x)
	var along := x if across < 0 else -x
	var ramp := smoothstep(LEDGE_RUN[0],LEDGE_RUN[1],along)*(1.0-smoothstep(LEDGE_RUN[2],LEDGE_RUN[3],along))
	if ramp > 0:
		var edge := LEDGE_WIDTH+_strata.get_noise_2d(along*1.3,11.0)*1.6
		var lip := 1.0-smoothstep(edge,edge+2.4*ramp+.1,inside)
		h = lerpf(h,LEDGE*ramp+_strata.get_noise_2d(along,40.0)*.3,lip*smoothstep(0.0,.12,ramp))
	if along > RIDGE[0]-4.0 and along < RIDGE[1]+4.0:
		var middle := 14.5+_strata.get_noise_2d(along*.8,90.0)*1.4
		var half := 3.9*sqrt(maxf(0.0,minf(along-RIDGE[0],RIDGE[1]-along)/9.0)) if minf(along-RIDGE[0],RIDGE[1]-along) < 9.0 else 3.9
		if half > .4:
			var off := absf(inside-middle)-half
			var top := RIDGE_TOP+_strata.get_noise_2d(along*1.6,150.0)*3.0
			h = maxf(h,lerpf(top,h,smoothstep(-1.6,1.1,off)))
	if inside < 0: h += _wall(x,z,-inside)
	return h

## The canyon walls: three bands of hard rock with narrow shelves between them, none of them wide enough to stand on.
static func _wall(x: float, z: float, back: float) -> float:
	var rim := rim_height(x,z)
	var rise := (back+_strata.get_noise_2d(x*1.4,z*1.4)*2.2*smoothstep(0.0,3.0,back))/12.0
	if rise >= 1.0: return rim+_mesa(x,z,back)
	rise = clampf(rise,0.0,1.0)
	var step := rise*3.0
	var band := floorf(step)
	return rim*(band+minf(1.0,(step-band)*1.16))/3.0

## The rim is highest along the sides and dips at both ends, which opens up the view.
static func rim_height(x: float, z: float) -> float:
	return lerpf(31.0,20.0,smoothstep(75.0,135.0,absf(x)))+_even(_rough,x*.6+200.0,z*.6)*13.0

## Tableland and distant buttes behind the rim.
static func _mesa(x: float, z: float, back: float) -> float:
	var table := _rough.get_noise_2d(x*.16,z*.16+500.0)
	var butte := smoothstep(.16,.24,_rough.get_noise_2d(x*.13+900.0,z*.13))*smoothstep(90.0,210.0,back)
	return -6.0*smoothstep(20.0,120.0,back)+table*9.0+butte*(70.0+60.0*table)

## The height of the ground as it is built: triangles between whole metres, split from north-west to south-east.
static func ground(x: float, z: float) -> float:
	var at := Vector2(floorf(x),floorf(z))
	var f := Vector2(x,z)-at
	var nw := height(at.x,at.y)
	var se := height(at.x+1,at.y+1)
	if f.x > f.y:
		var ne := height(at.x+1,at.y)
		return nw+(ne-nw)*f.x+(se-ne)*f.y
	var sw := height(at.x,at.y+1)
	return nw+(sw-nw)*f.y+(se-sw)*f.x

static func on(x: float, z: float) -> Vector3:
	return Vector3(x,ground(x,z),z)

## Which way the ground faces.
static func normal(x: float, z: float) -> Vector3:
	return Vector3(height(x-1,z)-height(x+1,z),2.0,height(x,z-1)-height(x,z+1)).normalized()

# Worked out once, since every match on this map needs the same ground.
static var _near: ArrayMesh
static var _shape: ConcavePolygonShape3D

static func mesh() -> ArrayMesh:
	if not _near: _near = _sheet(Rect2(-HALF.x,-HALF.y,HALF.x*2,HALF.y*2),1.0,0.0,true)
	return _near

static func shape() -> ConcavePolygonShape3D:
	if not _shape: _shape = mesh().create_trimesh_shape()
	return _shape

## The country around the canyon, out to the horizon. It ducks under the detailed ground.
static func far_mesh() -> ArrayMesh:
	return _sheet(Rect2(-780,-780,1560,1560),12.0,1.0,false)

## Worn tracks between the bases, as the shader wants them: 1 in the middle of a track.
static func track(x: float, z: float) -> float:
	var best := 99.0
	for lane: float in [-15.0,15.0]:
		# Two lanes that part around the middle and meet again in front of each base.
		var middle := bend(x)+lane*cos(PI*clampf(x/150.0,-1.0,1.0))
		best = minf(best,absf(z-middle))
	return 1.0-smoothstep(1.2,4.2,best)

static func _sheet(area: Rect2, cell: float, duck: float, tracks: bool) -> ArrayMesh:
	var columns := int(area.size.x/cell)+1
	var rows := int(area.size.y/cell)+1
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var tints := PackedColorArray()
	points.resize(columns*rows)
	normals.resize(columns*rows)
	tints.resize(columns*rows)
	for row in rows:
		for column in columns:
			var x := area.position.x+column*cell
			var z := area.position.y+row*cell
			var h := height(x,z)
			# Under the detailed ground it only has to stay out of sight, and out of the canyon altogether.
			if duck > 0 and absf(x) < HALF.x and absf(z) < HALF.y: h = -30.0 if depth(x,z) > -26.0 else h-3.0
			points[row*columns+column] = Vector3(x,h,z)
			tints[row*columns+column] = Color(track(x,z) if tracks and absf(x) < 84 else 0.0,0,0)
	for row in rows:
		for column in columns:
			var w := points[row*columns+maxi(column-1,0)]
			var e := points[row*columns+mini(column+1,columns-1)]
			var n := points[maxi(row-1,0)*columns+column]
			var s := points[mini(row+1,rows-1)*columns+column]
			normals[row*columns+column] = (s-n).cross(e-w).normalized()
	var indices := PackedInt32Array()
	indices.resize((columns-1)*(rows-1)*6)
	var i := 0
	for row in rows-1:
		for column in columns-1:
			var nw := row*columns+column
			for corner: int in [nw,nw+1,nw+columns+1,nw,nw+columns+1,nw+columns]:
				indices[i] = corner
				i += 1
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = tints
	arrays[Mesh.ARRAY_INDEX] = indices
	var sheet := ArrayMesh.new()
	sheet.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return sheet
