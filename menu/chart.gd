extends Control

const INK := Color("#111a19")
const GRID := Color("#24332f")
const MINT := Color("#9be6ff")
const PALE := Color("#b9cbc6")
var origin: Vector2
var unit: float

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	resized.connect(queue_redraw)

func point(x: float, z: float, h: float) -> Vector2:
	return origin + Vector2((x - z) * unit, (x + z) * unit * 0.46 - h * unit)

func block(x: float, z: float, h: float, w: float, d: float, height: float, top: Color) -> void:
	var a := point(x, z, h + height)
	var b := point(x + w, z, h + height)
	var c := point(x + w, z + d, h + height)
	var e := point(x, z + d, h + height)
	var down := Vector2.DOWN * height * unit
	for face in [[a,b,c,e], [e,c,c+down,e+down], [b,b+down,c+down,c]]:
		var poly := PackedVector2Array(face)
		var shade := top
		if poly[0] == e:
			shade = top.darkened(0.38)
		elif poly[0] == b:
			shade = top.darkened(0.60)
		draw_colored_polygon(poly, shade)
		poly.append(poly[0])
		draw_polyline(poly, INK, 1, true)

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), INK)
	for i in range(0, ceili(size.x), 24):
		draw_line(Vector2(i, 0), Vector2(i, size.y), GRID, 1)
	for i in range(0, ceili(size.y), 24):
		draw_line(Vector2(0, i), Vector2(size.x, i), GRID, 1)
	unit = minf(size.x / 29, size.y / 20)
	origin = Vector2(size.x * 0.5, size.y * 0.54)
	var slab := Color("#4f5a4e")
	var deck := Color("#77806c")
	block(-6.5,-5.5,-0.85,13,11,0.7, slab)
	block(-6,-5,0,12,10,0.15, Color("#414a40"))
	block(-6,-5,0.15,12,1.0,1.5,deck)
	block(-6,-4,0.15,1.1,8,1.5,deck)
	block(-5,-3.8,0.15,3.4,1.7,0.8,slab)
	block(1.6,-3.8,0.15,3.4,1.7,0.8,slab)
	block(-1,-1,0.15,2,2,0.85,deck)
	block(-0.85,-0.85,1.7,1.7,1.7,0.18,MINT)
	block(-5,2,0.15,3.4,1.7,0.8,slab)
	block(1.6,2,0.15,3.4,1.7,0.8,slab)
	for i in range(4):
		block(-1.15,1.9 + i * 0.5,0.15,2.3,0.5,0.3 + i * 0.3,deck)
	block(5,-4,0.15,1.1,8,1.5,deck)
	block(-6,4,0.15,12,1,1.5,deck)
	var focus := point(0,0,2.0)
	draw_line(focus + Vector2.UP * 6, focus + Vector2(unit * 1.7,-unit * 2.7), MINT, 1,true)
	var elbow := focus + Vector2(unit * 1.7,-unit * 2.7)
	draw_line(elbow, elbow + Vector2.RIGHT * unit * 2.4, MINT, 1,true)
	draw_circle(focus,3,MINT)
	for corner in [Vector2(12,12),Vector2(size.x-12,12),Vector2(12,size.y-12),size-Vector2(12,12)]:
		var sx := 1.0 if corner.x < size.x * 0.5 else -1.0
		var sy := 1.0 if corner.y < size.y * 0.5 else -1.0
		draw_line(corner,corner+Vector2(sx*8,0),PALE,1)
		draw_line(corner,corner+Vector2(0,sy*8),PALE,1)
