extends Control

const HUD = preload("res://player/hud.gd")
const UI = preload("res://look/ui.gd")
const Markers = preload("res://shrines/objective_markers.gd")
const SKULL = preload("res://shrines/skull_icon.svg")
const BONE := Color("#f4d79a")
const OPPONENT := Color("#ffac87")
const PANEL := UI.FILL_DARK
const EVENT_SECONDS := 3.8

var holder_text := ""
var score_text := ""
var held_locally := false
var opponent_holds := false
var progress := 0
var headline := ""
var detail := ""
var previous := ""
var accent := BONE
var remaining := 0.0
## Capture the Flag shares the event card but not the possession panel.
var flags := false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hide()

func update_status(game) -> void:
	var objective = game.objectives
	flags = game.mode == "Capture the Flag"
	if flags: return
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
	score_text = "YOU   %d / 60 s" % progress
	if opponent_holds:
		score_text += "     CARRIER   %d / 60 s" % game.scores.get(holder,0)
	queue_redraw()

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
	UI.text(self,at,value,font_size,tint,align,width,font_size >= 17)

func _draw() -> void:
	var scale_factor := clampf(minf(size.x/1100.0,size.y/650.0),.70,1.65)
	draw_set_transform(Vector2.ZERO,0,Vector2.ONE*scale_factor)
	var bounds := size / scale_factor
	if not flags: _draw_possession()
	if remaining <= 0.0: return
	var fade := clampf(remaining/.4,0,1)
	var card_width := minf(350.0,bounds.x-48)
	var left := (bounds.x-card_width)*.5
	var top := 71.0 if bounds.x > 950 else 111.0
	top += (1.0-clampf((EVENT_SECONDS-remaining)/.15,0,1))*-5
	UI.panel(self,Rect2(left,top,card_width,57),Vector4(10,10,10,10),fade,UI.FILL_DARK,Color(accent,.7))
	if flags: Markers.draw_flag(self,Vector2(left+26,top+28),1.5,Color(accent,fade))
	else: draw_texture_rect(SKULL,Rect2(left+13,top+15,26,26),false,Color(accent,fade))
	_text(Vector2(left+51,top+23),headline,19,Color(accent,fade))
	_text(Vector2(left+51,top+43),detail,14,Color(HUD.WHITE,fade))
	if not previous.is_empty():
		UI.panel(self,Rect2(left+12,top+61,card_width-24,21),Vector4(0,0,6,6),.85*fade,UI.FILL_DARK,Color(UI.EDGE,.25))
		_text(Vector2(left+12,top+74),previous,12,Color(HUD.DIM,fade),HORIZONTAL_ALIGNMENT_LEFT,card_width-22)

func _draw_possession() -> void:
	var x := 27.0
	var y := 70.0
	var width := maxf(247.0,UI.text_width(holder_text,17,true)+24.0) if opponent_holds else 203.0
	var tint := HUD.MINT if held_locally else (OPPONENT if opponent_holds else BONE)
	UI.panel(self,Rect2(x,y,width,77),Vector4(0,10,0,10),1.0,UI.FILL_DARK,Color(UI.EDGE,.5))
	draw_texture_rect(SKULL,Rect2(x+12,y+10,22,22),false,tint)
	_text(Vector2(x+41,y+23),"ODDBALL",13,tint)
	_text(Vector2(x+12,y+45),holder_text,17,HUD.WHITE)
	_text(Vector2(x+12,y+65),score_text,12,HUD.DIM)
	draw_rect(Rect2(x+8,y+70,width-16,3),UI.EMPTY)
	if progress > 0:
		draw_rect(Rect2(x+8,y+70,(width-16)*clampf(progress/60.0,0,1),3),HUD.MINT)
