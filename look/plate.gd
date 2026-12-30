extends StyleBox
## The surfaces of the menus, in the lines and light of the HUD: panes with two clipped corners, the lit bar of the
## shield for the main action, and strips that fade out to the right.

const Style = preload("res://look/hud_style.gd")
enum {PANE, BAR, STRIP}

var shape := PANE
var top := Color.TRANSPARENT
var bottom := Color.TRANSPARENT
var edge := Color.TRANSPARENT
## Whether light spills off the edge.
var glowing := false
var cut := 8.0

static func make(kind: int, high: Color, low: Color, rim: Color, lit := false, margin := Vector2(16,7), corner := 8.0) -> StyleBox:
	var plate = new()
	plate.shape = kind
	plate.top = high
	plate.bottom = low
	plate.edge = rim
	plate.glowing = lit
	plate.cut = corner
	plate.content_margin_left = margin.x
	plate.content_margin_right = margin.x
	plate.content_margin_top = margin.y
	plate.content_margin_bottom = margin.y
	return plate

## A pane as it looks in each state of a button. A picked one is lit from below.
static func pane(state: String, margin := Vector2(16,7), corner := 8.0) -> StyleBox:
	match state:
		"hover": return make(PANE,Color(Style.LINE,.12),Color(Style.LINE,.22),Color(Style.LINE,.9),true,margin,corner)
		"pressed": return make(PANE,Color(.03,.17,.21,.80),Color(.16,.52,.57,.80),Color(Style.GLOW,.95),true,margin,corner)
		"hover_pressed": return make(PANE,Color(.05,.22,.27,.85),Color(.22,.62,.67,.85),Color.WHITE,true,margin,corner)
		"focus": return make(PANE,Color.TRANSPARENT,Color.TRANSPARENT,Color.WHITE,true,margin,corner)
		"disabled": return make(PANE,Color(Style.SHADE,.30),Color(Style.SHADE,.30),Color(Style.LINE,.13),false,margin,corner)
	return make(PANE,Color(.01,.06,.08,.62),Color(.03,.12,.15,.62),Color(Style.LINE,.36),false,margin,corner)

## The one thing to press on a page, lit like a full shield.
static func bar(state: String) -> StyleBox:
	var margin := Vector2(26,7)
	match state:
		"disabled": return make(BAR,Color(.02,.10,.12,.45),Color(.02,.10,.12,.45),Color(Style.LINE,.2),false,margin,13)
		"hover","pressed","hover_pressed": return make(BAR,Color.WHITE,Color("#a8f4ff"),Color.WHITE,true,margin,13)
		"focus": return make(BAR,Color.TRANSPARENT,Color.TRANSPARENT,Color.WHITE,true,margin,13)
	return make(BAR,Color("#e2fffb"),Color("#5fc4bd"),Color(Style.LINE,.95),true,margin,13)

## A row that starts at a line on its left and fades away.
static func strip(state: String, margin := Vector2(16,7)) -> StyleBox:
	match state:
		"hover","pressed","focus": return make(STRIP,Color(Style.LINE,.34),Color.TRANSPARENT,Style.GLOW,true,margin)
		"faint": return make(STRIP,Color(Style.SHADE,.50),Color(Style.SHADE,.10),Color(Style.LINE,.30),false,margin)
	return make(STRIP,Color(.01,.07,.09,.72),Color.TRANSPARENT,Color(Style.LINE,.70),false,margin)

func outline(rect: Rect2) -> PackedVector2Array:
	if shape == BAR:
		var slope := minf(cut,rect.size.x*.5)
		var mid := rect.position.y+rect.size.y*.5
		return PackedVector2Array([Vector2(rect.position.x,mid),rect.position+Vector2(slope,0),Vector2(rect.end.x-slope,rect.position.y),
			Vector2(rect.end.x,mid),rect.end-Vector2(slope,0),Vector2(rect.position.x+slope,rect.end.y)])
	return Style.clipped(rect,cut)

func _draw(canvas: RID, rect: Rect2) -> void:
	if rect.size.x < 2 or rect.size.y < 2: return
	if shape == STRIP:
		RenderingServer.canvas_item_add_polygon(canvas,PackedVector2Array([rect.position,Vector2(rect.end.x,rect.position.y),rect.end,Vector2(rect.position.x,rect.end.y)]),
			PackedColorArray([top,bottom,bottom,top]))
		_line(canvas,PackedVector2Array([rect.position,Vector2(rect.position.x,rect.end.y)]),1.6)
		return
	var points := outline(rect.grow(-.5))
	if top.a > 0 or bottom.a > 0:
		var tints := PackedColorArray()
		for point in points: tints.append(top.lerp(bottom,(point.y-rect.position.y)/rect.size.y))
		RenderingServer.canvas_item_add_polygon(canvas,points,tints)
	_line(canvas,Style.closed(points),1.2)

func _line(canvas: RID, points: PackedVector2Array, width: float) -> void:
	if edge.a <= 0: return
	if glowing:
		RenderingServer.canvas_item_add_polyline(canvas,points,PackedColorArray([Color(edge,edge.a*.09)]),width+6.0,true)
		RenderingServer.canvas_item_add_polyline(canvas,points,PackedColorArray([Color(edge,edge.a*.20)]),width+2.2,true)
	RenderingServer.canvas_item_add_polyline(canvas,points,PackedColorArray([edge]),width,true)
