extends Control
## Announces what happens to the flags, the skull and the hill, and keeps track of who holds the skull for the HUD.

const HUD = preload("res://player/hud.gd")
const Style = preload("res://look/hud_style.gd")
const Markers = preload("res://shrines/objective_markers.gd")
const Matches = preload("res://match_options.gd")
const HillStyle = preload("res://hill/hill_style.gd")
const SKULL = preload("res://shrines/skull_icon.svg")
const BONE := Color("#f4d79a")
const OPPONENT := Color("#ffac87")
const EVENT_SECONDS := 3.8

var holder_text := ""
var held_locally := false
var opponent_holds := false
var progress := 0
var headline := ""
var detail := ""
var previous := ""
var accent := BONE
var remaining := 0.0
## Capture the Flag shares the event card but has no holder to follow.
var flags := false
## So does King of the Hill, whose own readout sits where the card would be.
var hill := false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hide()

func update_status(game) -> void:
	var objective = game.objectives
	flags = game.mode == "Capture the Flag"
	hill = game.mode == Matches.HILL
	if flags or hill: return
	var holder: int = objective.holders[0]
	var local_id := multiplayer.get_unique_id()
	held_locally = holder == local_id
	opponent_holds = holder != 0 and not held_locally
	progress = game.scores.get(local_id,0)
	if held_locally:
		holder_text = "You hold the skull"
	elif opponent_holds:
		holder_text = "%s holds the skull" % game._player_name(holder)
	elif objective.spots[0].is_equal_approx(objective.homes[0]):
		holder_text = "Skull at center"
	else:
		holder_text = "Skull loose"

func show_event(title: String, message: String, tint: Color) -> void:
	previous = headline + "   /   " + detail if remaining > 0 and not headline.is_empty() else ""
	headline = title
	detail = message
	accent = tint
	remaining = EVENT_SECONDS
	queue_redraw()

func clear_events() -> void:
	remaining = 0.0
	headline = ""
	detail = ""
	previous = ""
	queue_redraw()

func _process(delta: float) -> void:
	if remaining > 0.0:
		remaining = maxf(0.0,remaining-delta)
		queue_redraw()

func _text(at: Vector2, value: String, font_size: int, tint: Color, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	Style.text(self,at,value,font_size,tint,align,width,font_size >= 17)

func _draw() -> void:
	var scale_factor := clampf(minf(size.x/1100.0,size.y/650.0),.70,1.65)
	draw_set_transform(Vector2.ZERO,0,Vector2.ONE*scale_factor)
	var bounds := size / scale_factor
	if remaining <= 0.0: return
	var fade := clampf(remaining/.4,0,1)
	var card_width := minf(350.0,bounds.x-48)
	var left := (bounds.x-card_width)*.5
	var top := 78.0 if bounds.x > 950 else 118.0
	if hill: top += 40.0
	top += (1.0-clampf((EVENT_SECONDS-remaining)/.15,0,1))*-5
	Style.strip(self,Rect2(left-40,top,card_width+80,52),Color(Style.SHADE,.58*fade),90,90)
	for y: float in [top,top+52]: Style.fading_line(self,PackedVector2Array([Vector2(left-30,y),Vector2(left+card_width+30,y)]),Color(accent,.8*fade),.35)
	if flags: Markers.draw_flag(self,Vector2(left+26,top+26),1.5,Color(accent,fade))
	elif hill: HillStyle.crown(self,Vector2(left+26,top+27),12.5,Color(accent,fade))
	else: draw_texture_rect(SKULL,Rect2(left+13,top+13,26,26),false,Color(accent,fade))
	_text(Vector2(left+51,top+22),headline,19,Color(accent,fade))
	_text(Vector2(left+51,top+41),detail,14,Color(HUD.WHITE,fade))
	if not previous.is_empty():
		_text(Vector2(left,top+68),previous,12,Color(HUD.DIM,fade),HORIZONTAL_ALIGNMENT_CENTER,card_width)
