extends RefCounted
## The menu's own controls, drawn like the HUD. They behave as the ones they extend.

const Style = preload("res://look/hud_style.gd")
const UI = preload("res://look/ui.gd")
const Plate = preload("res://look/plate.gd")

## The rim of the visor around a page. The top line rises in the middle, as it does over the shield bar.
class Visor extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var mid := size.x*.5
		Style.fading_line(self,PackedVector2Array([Vector2(24,66),Vector2(mid-218,66),Vector2(mid-196,43),
			Vector2(mid+196,43),Vector2(mid+218,66),Vector2(size.x-24,66)]),Color(Style.LINE,.62),.16)
		Style.sill(self,size)

## The game's mark, as on the scoreboard.
class Mark extends Control:
	func _init() -> void:
		custom_minimum_size = Vector2(28,28)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		emblem(self,size*.5,13)
	static func emblem(canvas: CanvasItem, center: Vector2, radius: float) -> void:
		Style.haze(canvas,Rect2(center-Vector2.ONE*radius*2,Vector2.ONE*radius*4),Color(Style.LINE,.20))
		Style.glow_line(canvas,hexagon(center,radius),Style.GLOW,maxf(1.3,radius*.075))
		Style.glow_line(canvas,hexagon(center,radius*.60),Color(Style.LINE,.9),maxf(1.1,radius*.055))
		canvas.draw_colored_polygon(hexagon(center,radius*.24).slice(0,6),Style.GLOW)
	static func hexagon(center: Vector2, radius: float) -> PackedVector2Array:
		var points := PackedVector2Array()
		for i in 7: points.append(center+Vector2.from_angle(TAU*i/6.0+PI/6.0)*radius)
		return points

## A slider that fills like the shield bar.
class Meter extends HSlider:
	static var blank: Texture2D
	func _init() -> void:
		custom_minimum_size = Vector2(400,30)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		if blank == null: blank = ImageTexture.create_from_image(Image.create_empty(14,24,false,Image.FORMAT_RGBA8))
		for icon in ["grabber","grabber_highlight","grabber_disabled"]: add_theme_icon_override(icon,blank)
		for box in ["slider","grabber_area","grabber_area_highlight","focus"]: add_theme_stylebox_override(box,StyleBoxEmpty.new())
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)
		focus_entered.connect(queue_redraw)
		focus_exited.connect(queue_redraw)
	func _draw() -> void:
		var hot := has_focus() or is_mouse_over()
		var middle := size*.5
		var frame := Style.spear(middle,middle.x,14)
		draw_colored_polygon(frame,Color(.02,.10,.12,.6))
		var at := 7.0+ratio*(size.x-14.0)
		var slope := 5.0
		if at > slope*2+2:
			var fill := PackedVector2Array([Vector2(3,middle.y),Vector2(3+slope,middle.y-4),Vector2(at,middle.y-4),Vector2(at,middle.y+4),Vector2(3+slope,middle.y+4)])
			Style.lit(self,fill,Color("#e2fffb"),Color("#5fc4bd"))
		if hot: Style.glow_line(self,Style.closed(frame),Style.GLOW,1.3)
		else: draw_polyline(Style.closed(frame),Color(Style.LINE,.55),1.1,true)
		var grip := Rect2(at-4,middle.y-11,8,22)
		Style.haze(self,grip.grow(12),Color(Style.LINE,.5 if hot else .28))
		draw_colored_polygon(UI.chamfer(grip,Vector4(3,3,3,3)),Color.WHITE if hot else Style.GLOW)
	func is_mouse_over() -> bool:
		return is_inside_tree() and Rect2(Vector2.ZERO,size).has_point(get_local_mouse_position())

## An on and off switch that says which it is.
class Switch extends CheckButton:
	func _init() -> void:
		custom_minimum_size = Vector2(110,34)
		for icon in ["checked","unchecked","checked_disabled","unchecked_disabled"]: add_theme_icon_override(icon,ImageTexture.new())
		for state in ["normal","hover","pressed","hover_pressed","focus","disabled"]: add_theme_stylebox_override(state,StyleBoxEmpty.new())
	func _draw() -> void:
		var hot := has_focus() or is_hovered()
		var middle := Vector2(size.x-31,size.y*.5)
		var frame := Style.spear(middle,30,18)
		draw_colored_polygon(frame,Color(.02,.10,.12,.6))
		var knob := middle+Vector2(13 if button_pressed else -13,0)
		if button_pressed:
			Style.haze(self,Rect2(knob-Vector2(26,18),Vector2(52,36)),Color(Style.LINE,.35))
			Style.lit(self,Style.spear(knob,13,11),Color("#e2fffb"),Color("#5fc4bd"))
		else: draw_colored_polygon(Style.spear(knob,13,11),Color(Style.LINE,.30))
		if hot: Style.glow_line(self,Style.closed(frame),Style.GLOW,1.3)
		else: draw_polyline(Style.closed(frame),Color(Style.LINE,.9 if button_pressed else .45),1.1,true)
		Style.text(self,Vector2(0,size.y*.5+5),"ON" if button_pressed else "OFF",14,Style.GLOW if button_pressed else Color(Style.LINE,.65),HORIZONTAL_ALIGNMENT_RIGHT,size.x-74,true)

## A picture of a map that doubles as its button.
class MapCard extends Button:
	var picture: Texture2D
	var chosen := false
	func _init() -> void:
		for state in ["normal","hover","pressed","hover_pressed","focus","disabled"]: add_theme_stylebox_override(state,StyleBoxEmpty.new())
	func _draw() -> void:
		var hot := (has_focus() or is_hovered()) and not disabled
		var area := Rect2(Vector2.ZERO,size).grow(-1)
		var shape := Style.clipped(area,12)
		# Fill the card without stretching the picture.
		var room := picture.get_size()
		var seen := area.size*minf(room.x/area.size.x,room.y/area.size.y)
		var spots := PackedVector2Array()
		for point in shape: spots.append(((room-seen)*.5+(point-area.position)/area.size*seen)/room)
		var light := .26 if disabled else (1.0 if chosen or hot else .74)
		draw_colored_polygon(shape,Color(light,light,light),spots,picture)
		var fold := area.position.y+area.size.y*.36
		var foot := PackedVector2Array([Vector2(area.position.x,fold),Vector2(area.end.x,fold),Vector2(area.end.x,area.end.y-12),area.end-Vector2(12,0),Vector2(area.position.x,area.end.y)])
		var tint := Color(.03,.20,.25) if chosen else Style.SHADE
		draw_polygon(foot,PackedColorArray([Color(tint,0),Color(tint,0),Color(tint,.93),Color(tint,.95),Color(tint,.95)]))
		if chosen or hot: Style.glow_line(self,Style.closed(shape),Color.WHITE if hot else Style.GLOW,1.8)
		else: draw_polyline(Style.closed(shape),Color(Style.LINE,.14 if disabled else .40),1.1,true)
