extends RefCounted
## In-game interface style: translucent steel-cyan panels with clipped corners,
## glowing edges and condensed lettering. It matches the world's white-cyan energy accent.

const ICE := Color("#9be6ff")
const GLOW := Color("#d8f8ff")
const FILL := Color(.04, .13, .19, .60)
const FILL_DARK := Color(.02, .06, .09, .70)
const EDGE := Color(.62, .9, 1.0, .85)
const DIM := Color("#86aebf")
const EMPTY := Color(.45, .65, .75, .24)
const ALERT := Color("#ff6a4a")
const HEALTH := Color("#ffb35c")
const RED_TEAM := Color("#ff9f86")
const BLUE_TEAM := Color("#8fc6ff")
const OLIVE_BG := Color("#0f1615")

static var _font: Font
static var _bold: Font

## Condensed system lettering where available; the engine font otherwise.
static func font(bold := false) -> Font:
	if _font == null:
		var regular := SystemFont.new()
		regular.font_names = PackedStringArray(["Bahnschrift", "DIN Alternate", "Roboto Condensed", "Arial Narrow", "Liberation Sans Narrow", "sans-serif"])
		regular.font_stretch = 87
		regular.font_weight = 500
		regular.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
		_font = regular
		var heavy := regular.duplicate() as SystemFont
		heavy.font_weight = 700
		_bold = heavy
	return _bold if bold else _font

## Corner cuts in order: top-left, top-right, bottom-right, bottom-left.
static func chamfer(rect: Rect2, cuts := Vector4(8, 8, 8, 8)) -> PackedVector2Array:
	var a := rect.position
	var b := rect.end
	return PackedVector2Array([
		Vector2(a.x + cuts.x, a.y), Vector2(b.x - cuts.y, a.y), Vector2(b.x, a.y + cuts.y),
		Vector2(b.x, b.y - cuts.z), Vector2(b.x - cuts.z, b.y), Vector2(a.x + cuts.w, b.y),
		Vector2(a.x, b.y - cuts.w), Vector2(a.x, a.y + cuts.x)])

static func panel(canvas: CanvasItem, rect: Rect2, cuts := Vector4(8, 8, 8, 8), fade := 1.0, fill := FILL, edge := EDGE) -> void:
	var shape := chamfer(rect, cuts)
	canvas.draw_colored_polygon(shape, Color(fill, fill.a * fade))
	var outline := shape.duplicate()
	outline.append(shape[0])
	# A soft wide pass under the crisp line gives the edge its glow.
	canvas.draw_polyline(outline, Color(edge, edge.a * .18 * fade), 4.0, true)
	canvas.draw_polyline(outline, Color(edge, edge.a * fade), 1.4, true)

static func text(canvas: CanvasItem, pos: Vector2, value: String, size: int, color: Color, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0, bold := false) -> void:
	var f := font(bold)
	canvas.draw_string(f, pos + Vector2(0, 1.5), value, align, width, size, Color(0, 0, 0, .45 * color.a))
	canvas.draw_string(f, pos, value, align, width, size, color)

static func text_width(value: String, size: int, bold := false) -> float:
	return font(bold).get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x

## Bold capitals with extra room between letters. Returns the width drawn.
static func spaced(canvas: CanvasItem, at: Vector2, value: String, size: int, color: Color, gap: float, centered := false) -> float:
	var width := -gap
	for letter in value: width += text_width(letter, size, true) + gap
	var x := at.x - (width * .5 if centered else 0.0)
	for letter in value:
		text(canvas, Vector2(x, at.y), letter, size, color, HORIZONTAL_ALIGNMENT_LEFT, -1, true)
		x += text_width(letter, size, true) + gap
	return width

## A slanted bar segment, like a parallelogram cell in a meter.
static func cell(canvas: CanvasItem, rect: Rect2, slant: float, color: Color) -> void:
	canvas.draw_colored_polygon(PackedVector2Array([
		rect.position + Vector2(slant, 0), Vector2(rect.end.x, rect.position.y),
		rect.end - Vector2(slant, 0), Vector2(rect.position.x, rect.end.y)]), color)

## A chamfered StyleBox for Control-based UI.
static func box(bg: Color, outline: Color, cut := 7, border := 1, margin := Vector2(14, 9)) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = outline
	style.set_border_width_all(border)
	style.set_corner_radius_all(cut)
	style.corner_detail = 1
	style.anti_aliasing = true
	style.content_margin_left = margin.x
	style.content_margin_right = margin.x
	style.content_margin_top = margin.y
	style.content_margin_bottom = margin.y
	return style
