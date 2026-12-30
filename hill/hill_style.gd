extends RefCounted
## Colours and the crown that stand for a hill in the world and on the HUD.

const UI = preload("res://look/ui.gd")
## Nobody has it, and not open yet.
const NEUTRAL := Color("#fff3d2")
const COMING := Color("#ffd978")
## In the world the sides need deeper colours than on the HUD, or they wash out in sunlight.
const WORLD := [Color("#ff3d1f"),Color("#1f86ff")]

static func side(team: int) -> Color:
	return NEUTRAL if team < 0 else [UI.RED_TEAM,UI.BLUE_TEAM][team]

static func glow(team: int) -> Color:
	return NEUTRAL if team < 0 else WORLD[team]

## A three-pointed crown, about twice `size` across.
static func crown(canvas: CanvasItem, at: Vector2, size: float, tint: Color) -> void:
	canvas.draw_colored_polygon(PackedVector2Array([at+Vector2(-.86,.36)*size,at+Vector2(-1,-.52)*size,at+Vector2(-.46,-.10)*size,
		at+Vector2(0,-.86)*size,at+Vector2(.46,-.10)*size,at+Vector2(1,-.52)*size,at+Vector2(.86,.36)*size]),tint)
	canvas.draw_rect(Rect2(at+Vector2(-.86,.50)*size,Vector2(1.72,.26)*size),tint)
	for tip: Vector2 in [Vector2(-1,-.62),Vector2(0,-.96),Vector2(1,-.62)]: canvas.draw_circle(at+tip*size,.15*size,tint)

## The dial round a crown: the time a hill has left, or the countdown to one that is coming.
static func dial(canvas: CanvasItem, at: Vector2, radius: float, share: float, tint: Color, width := 2.6) -> void:
	canvas.draw_arc(at,radius,0,TAU,40,Color(tint,.24*tint.a),width,true)
	if share > .01: canvas.draw_arc(at,radius,-PI/2,-PI/2+TAU*minf(share,.999),40,tint,width,true)
