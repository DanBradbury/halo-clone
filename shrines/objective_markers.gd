extends Control
## Waypoints over flags and the skull, with their distance. Off-screen ones slide along the edge of the view.

const Style = preload("res://look/hud_style.gd")
const SKULL = preload("res://shrines/skull_icon.svg")
const EDGE := 54.0
var game

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hide()

func _process(_delta: float) -> void:
	if visible: queue_redraw()

static func draw_flag(canvas: CanvasItem, at: Vector2, scale_by: float, tint: Color) -> void:
	var cloth := PackedVector2Array([Vector2(-3,-8),Vector2(8,-8),Vector2(5,-4),Vector2(8,0),Vector2(-3,0)])
	for i in cloth.size(): cloth[i] = at+cloth[i]*scale_by
	canvas.draw_colored_polygon(cloth,tint)
	canvas.draw_line(at+Vector2(-4,-9)*scale_by,at+Vector2(-4,8)*scale_by,tint,1.7*scale_by,true)

## Moves a mark that slid into a corner up or down until it is off the HUD's readouts there.
func _clear_of_readouts(at: Vector2) -> Vector2:
	var unit := clampf(minf(size.x/1100.0,size.y/650.0),.70,1.65)
	var from_side := minf(at.x,size.x-at.x)/unit
	var left := at.x < size.x*.5
	if from_side > (210.0 if left else 250.0): return at
	# The kill feed is on the left, the weapons on the right; the motion tracker is taller than the score.
	return Vector2(at.x,clampf(at.y,(150.0 if left else 205.0)*unit,size.y-(245.0 if left else 165.0)*unit))

func _draw() -> void:
	if not game or not game.objectives: return
	var camera := get_viewport().get_camera_3d()
	var me = game.actors.get_node_or_null(str(multiplayer.get_unique_id()))
	if not camera or not me or not me.alive: return
	var middle := size*.5
	for mark: Array in game.objectives.waypoints(me):
		var away: float = camera.global_position.distance_to(mark[0])
		if away < 4.0: continue
		var at := camera.unproject_position(mark[0])
		var behind := camera.is_position_behind(mark[0])
		var frame := Rect2(Vector2(EDGE,EDGE+44),size-Vector2(EDGE*2,EDGE*2+44))
		var outside := behind or not frame.has_point(at)
		if outside:
			var out := at-middle
			if behind: out = -out
			if behind and absf(out.y) < size.y*.3: out.y = size.y*.5
			if out.length() < 1.0: out = Vector2.DOWN
			var limit := frame.size*.5
			at = frame.get_center()+out*minf(limit.x/maxf(absf(out.x),.01),limit.y/maxf(absf(out.y),.01))
			at = _clear_of_readouts(at)
		# Never in the way of a shot: markers near the crosshair fade almost out.
		var strength := .92*clampf(at.distance_to(middle)/110.0,.22,1.0)
		var tint: Color = (mark[2] as Color).lerp(Color.WHITE,.28)
		tint.a = strength
		draw_circle(at,15,Color(.02,.05,.07,.55*strength))
		draw_arc(at,15,0,TAU,28,Color(tint,.75*strength),1.6,true)
		if mark[3]: draw_texture_rect(SKULL,Rect2(at-Vector2(9.5,9.5),Vector2(19,19)),false,tint)
		else: draw_flag(self,at+Vector2(-1,.5),.95,tint)
		if outside:
			var arrow := (at-frame.get_center()).normalized()
			var side := arrow.orthogonal()*5.0
			draw_colored_polygon(PackedVector2Array([at+arrow*26,at+arrow*18+side,at+arrow*18-side]),tint)
		Style.text(self,at+Vector2(-60,30),mark[1],12,tint,HORIZONTAL_ALIGNMENT_CENTER,120,true)
		Style.text(self,at+Vector2(-60,44),"%d m" % roundi(away),11,Color(1,1,1,.7*strength),HORIZONTAL_ALIGNMENT_CENTER,120,false)
