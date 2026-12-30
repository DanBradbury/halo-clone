extends RefCounted
## How the player's HUD, the menus and the scoreboard are drawn: thin glowing lines and open lettering straight over the world,
## with soft shadows behind them instead of boxes, so they stay readable against a bright sky.

const UI = preload("res://look/ui.gd")
const FACE := preload("res://look/fonts/Saira.ttf")
const LINE := Color("#8fe6f0")
const GLOW := Color("#dcfaff")
const SHADE := Color(.0, .025, .045)
const MARGIN := 40.0

static var _regular: Font
static var _bold: Font
static var _title: Font
static var _caption: Font
static var _blob: Texture2D

static func font(bold := false) -> Font:
	if _regular == null:
		_regular = _cut(500)
		_bold = _cut(650)
	return _bold if bold else _regular

## Wide and heavy, for the names of pages.
static func title_font() -> Font:
	if _title == null: _title = _cut(700,118,1)
	return _title

## Small capitals over a group of things, with room between the letters.
static func caption_font() -> Font:
	if _caption == null: _caption = _cut(620,108,1)
	return _caption

static func _cut(weight: int, width := 104, gap := 0) -> Font:
	var cut := FontVariation.new()
	cut.base_font = FACE
	var tags := TextServerManager.get_primary_interface()
	cut.variation_opentype = {tags.name_to_tag("wght"): weight, tags.name_to_tag("wdth"): width}
	cut.spacing_glyph = gap
	# Player names can hold letters this face does not have.
	var spare: Array[Font] = [UI.font(weight > 600)]
	cut.fallbacks = spare
	return cut

static func text(canvas: CanvasItem, at: Vector2, value: String, size: int, color: Color, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0, bold := false) -> void:
	var f := font(bold)
	canvas.draw_string_outline(f,at+Vector2(0,.8),value,align,width,size,5,Color(SHADE,.62*color.a))
	canvas.draw_string(f,at,value,align,width,size,color)

static func text_width(value: String, size: int, bold := false) -> float:
	return font(bold).get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x

## A soft round patch of colour: dark behind readouts, bright around anything that glows.
static func haze(canvas: CanvasItem, rect: Rect2, color: Color) -> void:
	if _blob == null:
		var ramp := Gradient.new()
		ramp.offsets = PackedFloat32Array([0.0,.35,.7,1.0])
		ramp.colors = PackedColorArray([Color.WHITE,Color(1,1,1,.68),Color(1,1,1,.18),Color(1,1,1,0)])
		var blob := GradientTexture2D.new()
		blob.gradient = ramp
		blob.fill = GradientTexture2D.FILL_RADIAL
		blob.fill_from = Vector2(.5,.5)
		blob.fill_to = Vector2(1,.5)
		blob.width = 128
		blob.height = 128
		_blob = blob
	canvas.draw_texture_rect(_blob,rect,false,color)

## A crisp line with light spilling off it.
static func glow_line(canvas: CanvasItem, points: PackedVector2Array, color: Color, width := 1.3) -> void:
	canvas.draw_polyline(points,Color(color,color.a*.09),width+6.0,true)
	canvas.draw_polyline(points,Color(color,color.a*.20),width+2.2,true)
	canvas.draw_polyline(points,color,width,true)

## The same line, fading out toward both of its ends.
static func fading_line(canvas: CanvasItem, points: PackedVector2Array, color: Color, reach := .3) -> void:
	var length := 0.0
	for i in range(1,points.size()): length += points[i].distance_to(points[i-1])
	var path := PackedVector2Array()
	var tints := PackedColorArray()
	var walked := 0.0
	for i in points.size():
		var steps := 1 if i == 0 else 10
		var from := points[maxi(i-1,0)]
		for step in steps:
			var at := from.lerp(points[i],(step+1.0)/steps)
			if not path.is_empty(): walked += at.distance_to(path[-1])
			path.append(at)
			var along := walked/length
			tints.append(Color(color,color.a*smoothstep(0.0,reach,minf(along,1.0-along))))
	var soft := tints.duplicate()
	for i in soft.size(): soft[i].a *= .16
	canvas.draw_polyline_colors(path,soft,6.0,true)
	canvas.draw_polyline_colors(path,tints,1.2,true)

## The rim of the visor along the bottom of the view.
static func sill(canvas: CanvasItem, bounds: Vector2) -> void:
	var mid := bounds.x*.5
	var low := bounds.y-14.0
	fading_line(canvas,PackedVector2Array([Vector2(mid-300,low),Vector2(mid-150,low),Vector2(mid-128,low-14),
		Vector2(mid+128,low-14),Vector2(mid+150,low),Vector2(mid+300,low)]),Color(LINE,.34),.4)

## A band of colour that is solid in the middle and fades to nothing at the ends given a fade length.
static func strip(canvas: CanvasItem, rect: Rect2, color: Color, fade_left := 0.0, fade_right := 0.0) -> void:
	var stops := [[rect.position.x,0.0 if fade_left > 0 else 1.0],[rect.position.x+fade_left,1.0],[rect.end.x-fade_right,1.0],[rect.end.x,0.0 if fade_right > 0 else 1.0]]
	for i in 3:
		var a: Array = stops[i]
		var b: Array = stops[i+1]
		if b[0]-a[0] < .01: continue
		var near := Color(color,color.a*a[1])
		var far := Color(color,color.a*b[1])
		canvas.draw_polygon(PackedVector2Array([Vector2(a[0],rect.position.y),Vector2(b[0],rect.position.y),Vector2(b[0],rect.end.y),Vector2(a[0],rect.end.y)]),PackedColorArray([near,far,far,near]))

## A bar that comes to a point at both ends.
static func spear(center: Vector2, half: float, height: float) -> PackedVector2Array:
	var slope := minf(half,height*.62)
	var h := height*.5
	return PackedVector2Array([center+Vector2(-half,0),center+Vector2(-half+slope,-h),center+Vector2(half-slope,-h),
		center+Vector2(half,0),center+Vector2(half-slope,h),center+Vector2(-half+slope,h)])

## A bar with its long side on top, made to hang under another.
static func keel(center: Vector2, half: float, height: float) -> PackedVector2Array:
	var h := height*.5
	var slope := minf(half,height*.7)
	return PackedVector2Array([center+Vector2(-half,-h),center+Vector2(half,-h),center+Vector2(half-slope,h),center+Vector2(-half+slope,h)])

## A pane with its top left and bottom right corners clipped.
static func clipped(rect: Rect2, cut: float) -> PackedVector2Array:
	return PackedVector2Array([rect.position+Vector2(cut,0),Vector2(rect.end.x,rect.position.y),rect.end-Vector2(0,cut),
		rect.end-Vector2(cut,0),Vector2(rect.position.x,rect.end.y),rect.position+Vector2(0,cut)])

static func lit(canvas: CanvasItem, shape: PackedVector2Array, top: Color, bottom: Color) -> void:
	var high := INF
	var low := -INF
	for point in shape:
		high = minf(high,point.y)
		low = maxf(low,point.y)
	var tints := PackedColorArray()
	for point in shape: tints.append(top.lerp(bottom,(point.y-high)/maxf(low-high,.01)))
	canvas.draw_polygon(shape,tints)

static func closed(shape: PackedVector2Array) -> PackedVector2Array:
	var ring := shape.duplicate()
	ring.append(shape[0])
	return ring

## A message in the middle of the screen. "E   TAKE SNIPER" draws the part before the gap as a key.
static func prompt(canvas: CanvasItem, center: Vector2, value: String, tint: Color) -> void:
	var cut := value.find("   ")
	var key := value.left(cut) if cut > 0 else ""
	var words := value.substr(cut+3).strip_edges() if cut > 0 else value
	var key_width := maxf(text_width(key,13,true)+12.0,20.0) if cut > 0 else 0.0
	var width := text_width(words,14,true)+(key_width+9.0 if cut > 0 else 0.0)
	strip(canvas,Rect2(center.x-width*.5-46,center.y-14,width+92,28),Color(SHADE,.52*tint.a),70,70)
	var x := center.x-width*.5
	if cut > 0:
		var cap := UI.chamfer(Rect2(x,center.y-10,key_width,20),Vector4(4,4,4,4))
		canvas.draw_colored_polygon(cap,Color(LINE,.16*tint.a))
		glow_line(canvas,closed(cap),Color(LINE,.9*tint.a),1.1)
		text(canvas,Vector2(x,center.y+4.8),key,13,Color(GLOW,tint.a),HORIZONTAL_ALIGNMENT_CENTER,key_width,true)
		x += key_width+9.0
	text(canvas,Vector2(x,center.y+5),words,14,tint,HORIZONTAL_ALIGNMENT_LEFT,-1,true)

## A team emblem: a stacked chevron for red, a split diamond for blue.
static func emblem(canvas: CanvasItem, center: Vector2, team: int, size: float, color: Color) -> void:
	if team == 0:
		for step: float in [-.3,.25]:
			var y := center.y+step*size
			canvas.draw_colored_polygon(PackedVector2Array([
				Vector2(center.x-size*.5,y+size*.22),Vector2(center.x,y-size*.22),Vector2(center.x+size*.5,y+size*.22),
				Vector2(center.x+size*.5,y+size*.42),Vector2(center.x,y),Vector2(center.x-size*.5,y+size*.42)]),color)
	else:
		for side in [-1,1]:
			canvas.draw_colored_polygon(PackedVector2Array([
				Vector2(center.x+side*size*.06,center.y-size*.5),Vector2(center.x+side*size*.46,center.y),
				Vector2(center.x+side*size*.06,center.y+size*.5)]),color)
