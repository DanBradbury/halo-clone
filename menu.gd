extends CanvasLayer

const Matches = preload("res://match_options.gd")

signal host_requested(server_name: String, size: int, map: String, mode: String, bots: int, difficulty: String, access: String, weapons: Dictionary)
signal bot_difficulty_changed(difficulty: String)
signal add_bot_requested
signal remove_bot_requested
signal join_requested(address: String, port: int)
signal lobby_requested(lobby: int)
signal invite_requested
signal refresh_requested
signal leave_requested
signal resume_requested

const Gamepad = preload("res://player/gamepad.gd")
const Quality = preload("res://look/quality.gd")
const Armory = preload("res://menu/armory.gd")
const VEIL = preload("res://look/veil.gdshader")
const PREVIEWS := {
	Matches.ORIGINAL: "res://menu/the_arena.jpg", Matches.TEMPLE: "res://menu/four_shrines.jpg",
	Matches.JUNGLE: "res://menu/overgrowth.jpg", Matches.SLIPSTREAM: "res://menu/slipstream.jpg"}
const BLURB := {
	Matches.ORIGINAL: "Dueling ground on the sea. Two mirrored bases, one reactor. 2 to 10 players.",
	Matches.TEMPLE: "Storm-lit temple with gates and lifts. Best with 6 to 8 players, up to 16.",
	Matches.JUNGLE: "Four jungle districts on three floors. Best with 6 to 8 players, up to 16.",
	Matches.SLIPSTREAM: "Wind station with enclosed halls and exposed sky bridges. Best with 8 to 16 players."}
const UI = preload("res://look/ui.gd")
const Style = preload("res://look/hud_style.gd")
const Plate = preload("res://look/plate.gd")
const Widgets = preload("res://menu/widgets.gd")
const BASE := Color("#04141a")
const TEXT := Color("#effaff")
const MUTED := Color("#a9c8d4")
const ACCENT := Style.LINE
## Pages with little on them keep to the left, and the scene shows beside them.
const NARROW := ["home","pause","settings","direct"]
const COLUMN := 780.0
var save_file := "user://controls.cfg"
var actions := {
	"move_forward": ["Move forward",KEY_W], "move_backward": ["Move backward",KEY_S],
	"move_left": ["Move left",KEY_A], "move_right": ["Move right",KEY_D],
	"jump": ["Jump",KEY_SPACE], "walk": ["Walk",KEY_SHIFT], "crouch": ["Crouch",KEY_CTRL],
	"fire": ["Fire",-MOUSE_BUTTON_LEFT], "zoom": ["Zoom",-MOUSE_BUTTON_RIGHT],
	"grenade": ["Throw grenade",KEY_G], "switch_grenade": ["Switch grenade",KEY_C], "melee": ["Melee",KEY_F], "reload": ["Reload",KEY_R], "swap_weapon": ["Switch weapon",KEY_Q],
	"interact": ["Pick up weapon",KEY_E], "scoreboard": ["Scoreboard",KEY_TAB]
}
var config := ConfigFile.new()
var screen := ""
var in_match := false
var frame: ColorRect
var body: VBoxContainer
## The list on the current page, if it has one, and which page and tab it belongs to.
var scroll: ScrollContainer
var scroll_key := ""
var notice: Label
var server_table: Tree
var server_empty: Label
var join_button: Button
var entries: Array = []
var host_bots := 0
# Bots start at Normal; Insane is the original, sharpest aim.
var host_difficulty := "Normal"
var match_bots := 0
var free_slots := 0
var host_size := 0
var host_map := ""
var host_mode := ""
## The host's own weapons, or empty to play the mode as it is. The last ones for each map and mode are kept in the settings.
var host_weapons := {}
var host_name := "Arena lobby"
var host_access := "Public"
## Whether Steam is there to host and find matches, and whether this match is in one of its lobbies.
var online := false
var in_lobby := false
var awaiting := ""
var bind_button: Button
# Which place on the controller page is waiting for a button, or -1 when it is a key that is awaited.
var pad_slot := -1
var pad_buttons := {}
var theme_ui := Theme.new()

func _ready() -> void:
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS
	if config.load(save_file) == ERR_FILE_NOT_FOUND and save_file.begins_with("user://"): _bring_settings()
	# Honor secondary bindings saved before grenades, and later a second type, were introduced.
	for added: Array in [["grenade",range(KEY_G, KEY_Z + 1)],["switch_grenade",[KEY_C,KEY_V,KEY_X]+range(KEY_G, KEY_Z + 1)]]:
		var occupied := []
		for action in actions:
			if action != added[0]:
				occupied.append(actions[action][1])
				occupied.append(int(config.get_value("secondary",action,0)))
		for candidate in added[1]:
			if candidate not in occupied:
				actions[added[0]][1] = candidate
				break
	for action in actions:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		add_binding(action, actions[action][1])
		var saved := int(config.get_value("secondary",action,0))
		if saved != 0:
			add_binding(action,saved)
	var saved_pad := {}
	for action in Gamepad.DEFAULTS: saved_pad[action] = config.get_value("pad",action,[])
	Gamepad.restore(saved_pad)
	Gamepad.bind_actions()
	Input.joy_connection_changed.connect(_pad_changed)
	ProjectSettings.set_setting("arena/pad_assist",bool(config.get_value("general","pad_assist",true)))
	ProjectSettings.set_setting("arena/pad_invert",bool(config.get_value("general","pad_invert",false)))
	for setting in ["fov","sensitivity_x","sensitivity_y","pad_x","pad_y"]:
		var default_value := 100.0 if setting == "fov" else 5.0
		var min_value := 60.0 if setting == "fov" else 0.0
		var max_value := 140.0 if setting == "fov" else 20.0
		ProjectSettings.set_setting("arena/"+setting,clampf(float(config.get_value("general",setting,default_value)),min_value,max_value))
	var volume := clampf(float(config.get_value("general","volume",80.0)),0.0,100.0)
	ProjectSettings.set_setting("arena/volume",volume)
	_set_volume(volume)
	Quality.restore(config,get_viewport())
	ProjectSettings.set_setting("arena/show_fps",bool(config.get_value("video","show_fps",false)))
	_dress()
	show_home()

## The game was called Vector Fall, and Godot keeps settings in a folder named after the game.
## The next change saves them in the new one.
func _bring_settings() -> void:
	config.load(OS.get_user_data_dir().get_base_dir().path_join("Vector Fall").path_join(save_file.get_file()))

## Everything the menus are made of, in the look of the HUD.
func _dress() -> void:
	var look := theme_ui
	look.default_font_size = 16
	look.default_font = Style.font()
	for state in ["normal","hover","pressed","hover_pressed","focus","disabled"]: look.set_stylebox(state,"Button",Plate.pane(state))
	look.set_color("font_color","Button",TEXT)
	for state in ["hover","pressed","hover_pressed","focus"]: look.set_color("font_%s_color" % state,"Button",Color.WHITE)
	look.set_color("font_disabled_color","Button",Color(MUTED,.40))
	look.set_constant("modulate_arrow","OptionButton",1)
	look.set_constant("arrow_margin","OptionButton",12)
	# An open list belongs to the page, not to the picked state of a button.
	look.set_stylebox("pressed","OptionButton",Plate.pane("hover"))
	look.set_stylebox("normal","LineEdit",Plate.pane("normal"))
	look.set_stylebox("focus","LineEdit",Plate.pane("focus"))
	look.set_color("font_color","LineEdit",TEXT)
	look.set_color("font_placeholder_color","LineEdit",Color(MUTED,.6))
	look.set_color("caret_color","LineEdit",ACCENT)
	look.set_color("selection_color","LineEdit",Color(ACCENT,.35))
	var solid := Color(.012,.07,.09,.98)
	look.set_stylebox("panel","PopupMenu",Plate.make(Plate.PANE,solid,solid,Color(ACCENT,.8),false,Vector2(8,8)))
	look.set_stylebox("hover","PopupMenu",Plate.strip("hover",Vector2(8,4)))
	look.set_color("font_color","PopupMenu",MUTED)
	look.set_color("font_hover_color","PopupMenu",Color.WHITE)
	look.set_constant("v_separation","PopupMenu",8)
	look.set_constant("item_start_padding","PopupMenu",8)
	look.set_constant("item_end_padding","PopupMenu",16)
	look.set_stylebox("panel","TooltipPanel",Plate.make(Plate.PANE,solid,solid,Color(ACCENT,.6),false,Vector2(10,4),5))
	look.set_color("font_color","TooltipLabel",TEXT)
	look.set_stylebox("panel","Tree",Plate.make(Plate.PANE,Color(Style.SHADE,.62),Color(Style.SHADE,.42),Color(ACCENT,.30),false,Vector2(14,10),12))
	for state in ["normal","hover","pressed"]:
		look.set_stylebox("title_button_"+state,"Tree",Plate.make(Plate.PANE,Color.TRANSPARENT,Color.TRANSPARENT,Color.TRANSPARENT,false,Vector2(8,8)))
	for state in ["selected","selected_focus"]: look.set_stylebox(state,"Tree",Plate.strip("hover"))
	for state in ["hovered","hovered_dimmed"]: look.set_stylebox(state,"Tree",Plate.strip("faint"))
	for state in ["cursor","cursor_unfocused","focus"]: look.set_stylebox(state,"Tree",StyleBoxEmpty.new())
	look.set_font("title_button_font","Tree",Style.caption_font())
	look.set_font_size("title_button_font_size","Tree",13)
	look.set_color("title_button_color","Tree",ACCENT)
	look.set_color("font_color","Tree",TEXT)
	for state in ["font_selected_color","font_hovered_color","font_hovered_selected_color"]: look.set_color(state,"Tree",Color.WHITE)
	look.set_color("guide_color","Tree",Color(ACCENT,.13))
	look.set_constant("v_separation","Tree",16)
	look.set_constant("inner_item_margin_left","Tree",8)
	for part in ["scroll","grabber","grabber_highlight","grabber_pressed"]:
		var bar := StyleBoxFlat.new()
		bar.bg_color = Color(ACCENT,{"scroll": .10,"grabber": .55}.get(part,.95))
		# Drawn narrower than the room it takes, so it stands clear of the page.
		bar.content_margin_left = 10
		bar.expand_margin_left = -8
		bar.content_margin_right = 2
		look.set_stylebox(part,"VScrollBar",bar)

func add_binding(action: String, code: int) -> void:
	var e := event_from_code(code)
	if not InputMap.action_has_event(action,e):
		InputMap.action_add_event(action,e)

func event_from_code(code: int) -> InputEvent:
	if code < 0:
		var mouse := InputEventMouseButton.new()
		mouse.button_index = -code
		return mouse
	var key := InputEventKey.new()
	key.physical_keycode = code
	return key

func key_name(code: int) -> String:
	if code == 0:
		return "Assign"
	if code < 0:
		match -code:
			MOUSE_BUTTON_LEFT: return "Mouse 1"
			MOUSE_BUTTON_RIGHT: return "Mouse 2"
			MOUSE_BUTTON_MIDDLE: return "Mouse 3"
		return "Mouse %d" % -code
	if DisplayServer.get_name() == "headless":
		return OS.get_keycode_string(code)
	return OS.get_keycode_string(DisplayServer.keyboard_get_keycode_from_physical(code))

## A controller that drops out mid-match should not leave its pilot standing there.
func _pad_changed(device: int, connected: bool) -> void:
	if connected or not Gamepad.active or device != Gamepad.device: return
	Gamepad.active = false
	if in_match and not visible: show_pause()

func _input(event: InputEvent) -> void:
	Gamepad.note(event)
	# A click lands on something already in view, so only keys and controllers pull the list to the focus.
	if is_instance_valid(scroll):
		if event is InputEventMouseButton: scroll.follow_focus = false
		elif event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion: scroll.follow_focus = true
	if awaiting != "" and pad_slot >= 0:
		_hear_pad(event)
		return
	if awaiting != "":
		var code := 0
		if event is InputEventJoypadButton and event.pressed and event.button_index in [JOY_BUTTON_B,JOY_BUTTON_START]:
			bind_button.text = key_name(int(config.get_value("secondary",awaiting,0)))
			awaiting = ""
			set_status("")
			get_viewport().set_input_as_handled()
			return
		if event is InputEventKey and event.pressed and not event.echo:
			if event.keycode == KEY_ESCAPE:
				bind_button.text = key_name(int(config.get_value("secondary",awaiting,0)))
				awaiting = ""
				get_viewport().set_input_as_handled()
				return
			code = event.physical_keycode
		elif event is InputEventMouseButton and event.pressed:
			code = -int(event.button_index)
		if code != 0:
			get_viewport().set_input_as_handled()
			for action in actions:
				if actions[action][1] == code or (action != awaiting and int(config.get_value("secondary",action,0)) == code):
					set_status("Already assigned to %s." % actions[action][0])
					return
			var old := int(config.get_value("secondary",awaiting,0))
			if old != 0:
				InputMap.action_erase_event(awaiting,event_from_code(old))
			add_binding(awaiting,code)
			config.set_value("secondary",awaiting,code)
			config.save(save_file)
			bind_button.text = key_name(code)
			awaiting = ""
			set_status("")
		return
	if event is InputEventJoypadButton or event is InputEventJoypadMotion:
		if event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_START and in_match:
			get_viewport().set_input_as_handled()
			if visible: resume_game()
			else: show_pause()
			return
		# In play every other button belongs to the pilot, B included.
		if not visible: return
		if Gamepad.active and get_viewport().gui_get_focus_owner() == null:
			_focus_first()
			if not event.is_action_pressed("ui_cancel"):
				get_viewport().set_input_as_handled()
				return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if not visible and in_match:
			show_pause()
		elif screen == "pause":
			resume_game()
		elif screen == "settings" and in_match:
			show_pause()
		elif screen == "weapons":
			finish_weapons()
		elif screen == "direct" or screen == "create":
			show_browser()
		elif not in_match:
			show_home()

func _focusable() -> Array:
	return frame.find_children("*","Control",true,false).filter(func(item: Control):
		return item.focus_mode == Control.FOCUS_ALL and item.is_visible_in_tree() and not (item is BaseButton and item.disabled))

## Where a controller starts on a page. Pages are rebuilt whenever a choice changes, so it stays on that choice.
func _focus_first(index := -1, text := "") -> void:
	var items := _focusable()
	if items.is_empty(): return
	var pick: Control = items[clampi(index,0,items.size()-1)]
	if not text.is_empty() and not (pick is Button and pick.text == text):
		for item in items:
			if item is Button and item.text == text:
				pick = item
				break
	pick.grab_focus()

func _page(id: String, section: String) -> void:
	var index := -1
	var text := ""
	if id == screen and is_instance_valid(frame):
		var chosen := get_viewport().gui_get_focus_owner()
		index = _focusable().find(chosen)
		if chosen is Button: text = chosen.text
	if Gamepad.active: _focus_first.call_deferred(index,text)
	screen = id
	awaiting = ""
	pad_slot = -1
	pad_buttons.clear()
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if is_instance_valid(frame):
		remove_child(frame)
		frame.queue_free()
	frame = ColorRect.new()
	# Menus sit over the live scene. Home keeps the right side clear; the working pages dim all of it.
	var veil := ShaderMaterial.new()
	veil.shader = VEIL
	if id != "home":
		veil.set_shader_parameter("left",.93)
		veil.set_shader_parameter("right",.86 if not in_match else .62)
	if id in NARROW and id != "home":
		veil.set_shader_parameter("right",.38)
		veil.set_shader_parameter("reach",.66 if id == "pause" else 1.05)
	frame.material = veil
	frame.theme = theme_ui
	add_child(frame)
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var visor := Widgets.Visor.new()
	frame.add_child(visor)
	visor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var margin := MarginContainer.new()
	frame.add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for edge in ["left","right"]:
		margin.add_theme_constant_override("margin_"+edge,48)
	for edge in ["top","bottom"]:
		margin.add_theme_constant_override("margin_"+edge,30)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation",12)
	margin.add_child(column)
	var header := row(column)
	header.add_child(Widgets.Mark.new())
	label(header,"ARCBREAK",17,TEXT).add_theme_font_override("font",Style.title_font())
	spacer(header)
	caption(header,"%s   |   Playtest %s" % [section,ProjectSettings.get_setting("application/config/version","")],MUTED)
	var gap := Control.new()
	gap.custom_minimum_size.y = 4
	column.add_child(gap)
	body = VBoxContainer.new()
	body.add_theme_constant_override("separation",12)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(body)
	notice = label(column,"",15,UI.HEALTH)
	notice.visible = false

## A scrolling column for a page. Pages are rebuilt whenever a choice changes, so a rebuilt one stays where it was.
func _scroll_list(key: String) -> VBoxContainer:
	var at := scroll.scroll_vertical if is_instance_valid(scroll) and scroll_key == key else 0
	scroll_key = key
	scroll = ScrollContainer.new()
	scroll.follow_focus = true
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(scroll)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation",10)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	if at > 0: _hold_scroll(scroll,at)
	return list

## The list has no length until it is laid out, so the position goes back in as the length arrives, before anything is drawn.
func _hold_scroll(list: ScrollContainer, at: int) -> void:
	var restore := func(): list.scroll_vertical = at
	var bar := list.get_v_scroll_bar()
	var tree := get_tree()
	bar.changed.connect(restore)
	for i in 2: await tree.process_frame
	if is_instance_valid(list): bar.changed.disconnect(restore)

func label(parent: Control, value: String, font_size: int = 16, color: Color = TEXT) -> Label:
	var item := Label.new()
	item.text = value
	item.add_theme_font_size_override("font_size",font_size)
	item.add_theme_color_override("font_color",color)
	item.add_theme_color_override("font_shadow_color",Color(Style.SHADE,.7))
	parent.add_child(item)
	return item

## The name of a page.
func title(parent: Control, value: String, font_size := 34) -> Label:
	var item := label(parent,value.to_upper(),font_size)
	item.add_theme_font_override("font",Style.title_font())
	return item

## Small capitals that name a group of settings.
func caption(parent: Control, value: String, color := ACCENT) -> Label:
	var item := label(parent,value.to_upper(),13,color)
	item.add_theme_font_override("font",Style.caption_font())
	item.add_theme_color_override("font_outline_color",Color(Style.SHADE,.62))
	item.add_theme_constant_override("outline_size",5)
	return item

## One setting: its name on the left of a strip, and whatever changes it goes on the right.
func setting(parent: Control, name_of_it: String, height := 46.0) -> HBoxContainer:
	var plate := PanelContainer.new()
	plate.add_theme_stylebox_override("panel",Plate.strip("faint",Vector2(16,3)))
	plate.custom_minimum_size.y = height
	plate.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(plate)
	var line := row(plate)
	label(line,name_of_it).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return line

func row(parent: Control) -> HBoxContainer:
	var item := HBoxContainer.new()
	item.add_theme_constant_override("separation",12)
	parent.add_child(item)
	return item

func spacer(parent: Control) -> void:
	var space := Control.new()
	space.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	space.size_flags_vertical = Control.SIZE_EXPAND_FILL
	space.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(space)

func button(parent: Control, name_of_it: String, callback: Callable, primary: bool = false) -> Button:
	var item := Button.new()
	item.text = name_of_it
	item.custom_minimum_size.y = 42
	if primary: _light(item)
	item.pressed.connect(callback)
	parent.add_child(item)
	return item

## Lights a button up as the main one on the page.
func _light(item: Button) -> void:
	for state in ["normal","hover","pressed","hover_pressed","focus","disabled"]: item.add_theme_stylebox_override(state,Plate.bar(state))
	for state in ["","hover_","pressed_","hover_pressed_","focus_"]: item.add_theme_color_override("font_%scolor" % state,BASE)
	item.add_theme_font_override("font",Style.font(true))

## One of several to pick from. The picked one is lit.
func option(parent: Control, value: String, callback: Callable, chosen: bool) -> Button:
	var item := button(parent,value,callback)
	if chosen:
		item.add_theme_stylebox_override("normal",Plate.pane("pressed"))
		item.add_theme_stylebox_override("hover",Plate.pane("hover_pressed"))
		item.add_theme_font_override("font",Style.font(true))
	return item

## A wide home-screen entry with a line of explanation; it slides out a little under the pointer.
func entry(parent: Control, name_of_it: String, note: String, callback: Callable, primary := false) -> Button:
	var inset := MarginContainer.new()
	parent.add_child(inset)
	var item := button(inset,"",callback,primary)
	item.custom_minimum_size = Vector2(400,58)
	if not primary:
		for state in ["normal","hover","pressed","focus"]: item.add_theme_stylebox_override(state,Plate.strip(state))
	var texts := VBoxContainer.new()
	texts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	texts.add_theme_constant_override("separation",-3)
	texts.alignment = BoxContainer.ALIGNMENT_CENTER
	item.add_child(texts)
	texts.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	texts.offset_left = 24
	var heading := label(texts,name_of_it,21,BASE if primary else TEXT)
	heading.add_theme_font_override("font",Style.title_font())
	var lines := [heading]
	if not note.is_empty(): lines.append(label(texts,note,14,Color(BASE,.85) if primary else MUTED))
	for line: Label in lines:
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if primary: line.add_theme_color_override("font_shadow_color",Color.TRANSPARENT)
	var slide := func(to: int) -> void:
		var tween := item.create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tween.tween_method(func(v: float): inset.add_theme_constant_override("margin_left",roundi(v)),float(inset.get_theme_constant("margin_left")),float(to),.14)
	item.mouse_entered.connect(slide.bind(14))
	item.mouse_exited.connect(slide.bind(0))
	return item

func show_home() -> void:
	in_match = false
	_page("home","Main menu")
	var nav := VBoxContainer.new()
	nav.size_flags_vertical = Control.SIZE_EXPAND_FILL
	nav.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	nav.add_theme_constant_override("separation",9)
	body.add_child(nav)
	spacer(nav)
	caption(nav,"Competitive arena shooter")
	var name_size := clampi(roundi(get_viewport().get_visible_rect().size.y / 7.2),64,140)
	var wordmark := title(nav,"Arc\nBreak",name_size)
	wordmark.add_theme_constant_override("line_spacing",-roundi(name_size*.66))
	var gap := Control.new()
	gap.custom_minimum_size.y = 8
	nav.add_child(gap)
	entry(nav,"PLAY","Find a match online or on your network" if online else "Find a match on your network",open_browser,true)
	entry(nav,"CREATE MATCH","Host a lobby or fight bots",new_match)
	entry(nav,"SETTINGS","Controls, video and audio",show_settings)
	entry(nav,"QUIT","Leave the game",func(): get_tree().quit())
	spacer(nav)

func enter_match() -> void:
	in_match = true
	awaiting = ""
	pad_slot = -1
	get_viewport().gui_release_focus()
	visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func resume_game() -> void:
	enter_match()
	resume_requested.emit()

func set_bot_slots(count: int, free: int) -> void:
	match_bots = count
	free_slots = free
	if in_match and visible and screen == "pause":
		show_pause()

func show_pause() -> void:
	in_match = true
	_page("pause","Match menu")
	var nav := VBoxContainer.new()
	nav.custom_minimum_size.x = 520
	nav.size_flags_vertical = Control.SIZE_EXPAND_FILL
	nav.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	nav.add_theme_constant_override("separation",9)
	body.add_child(nav)
	spacer(nav)
	title(nav,"Match menu",38)
	entry(nav,"RESUME","",resume_game,true)
	if in_lobby: entry(nav,"INVITE FRIENDS","",func(): invite_requested.emit())
	if multiplayer.is_server():
		var bots := setting(nav,"Bots in match   %d" % match_bots)
		var remove := button(bots,"Remove bot",func(): remove_bot_requested.emit())
		remove.disabled = match_bots == 0
		var add := button(bots,"Add bot",func(): add_bot_requested.emit())
		add.disabled = free_slots == 0
		for item: Button in [remove,add]:
			item.custom_minimum_size.y = 36
			item.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var picker := difficulty_picker(host_difficulty,func(level: String):
			host_difficulty = level
			bot_difficulty_changed.emit(level))
		picker.custom_minimum_size = Vector2(150,36)
		picker.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		setting(nav,"Bot difficulty").add_child(picker)
	entry(nav,"SETTINGS","",show_settings)
	entry(nav,"LEAVE MATCH","",func(): leave_requested.emit())
	spacer(nav)

func set_status(value: String) -> void:
	if is_instance_valid(notice):
		notice.text = value
		notice.visible = not value.is_empty()

func open_browser() -> void:
	show_browser()
	refresh_requested.emit()

func show_browser() -> void:
	_page("browser","Multiplayer")
	var heading := row(body)
	title(heading,"Server browser")
	spacer(heading)
	button(heading,"Create match",new_match,true).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var filters := row(body)
	caption(filters,"Steam and local network" if online else "Local network")
	spacer(filters)
	button(filters,"Direct connect",show_direct)
	button(filters,"Refresh",func(): refresh_requested.emit())
	var listing := Control.new()
	listing.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(listing)
	server_table = Tree.new()
	listing.add_child(server_table)
	server_table.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	server_table.columns = 5
	server_table.column_titles_visible = true
	server_table.hide_root = true
	server_table.select_mode = Tree.SELECT_ROW
	var titles := ["Server name","Map","Mode","Players","Ping"]
	for i in range(titles.size()):
		server_table.set_column_title(i,titles[i].to_upper())
		server_table.set_column_title_alignment(i,HORIZONTAL_ALIGNMENT_LEFT)
		server_table.set_column_expand_ratio(i,[4,2,3,2,1][i])
	server_empty = Label.new()
	listing.add_child(server_empty)
	server_empty.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	server_empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	server_empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	server_empty.mouse_filter = Control.MOUSE_FILTER_IGNORE
	server_empty.text = "No matches found.\nCreate one and invite friends." if online else "No local lobbies found.\nCreate a match or connect by address."
	server_empty.modulate = MUTED
	var foot := row(body)
	button(foot,"Back",show_home)
	spacer(foot)
	join_button = button(foot,"Join server",join_selected,true)
	server_table.item_selected.connect(func(): join_button.disabled = not can_join_selected())
	server_table.item_activated.connect(join_selected)
	set_servers(entries)

func can_join_selected() -> bool:
	var selected := server_table.get_selected()
	if not selected:
		return false
	var data: Dictionary = selected.get_metadata(0)
	return int(data.get("players",0)) < int(data.get("capacity",0)) or int(data.get("bots",0)) > 0

func set_servers(value: Array) -> void:
	entries = value.duplicate(true)
	if screen != "browser" or not is_instance_valid(server_table):
		return
	var previous := ""
	var selected := server_table.get_selected()
	if selected:
		var previous_data: Dictionary = selected.get_metadata(0)
		previous = entry_key(previous_data)
	server_table.clear()
	var root := server_table.create_item()
	join_button.disabled = true
	for item in entries:
		var line := server_table.create_item(root)
		line.set_metadata(0,item)
		var ping := int(item.get("ping",-1))
		var fields := [item.get("name","Arena lobby"),item.get("map","The Arena"),item.get("mode","Death Match"),"%d / %d" % [item.get("players",0),item.get("capacity",0)],"%d ms" % ping if ping >= 0 else "—"]
		var bot_count := int(item.get("bots",0))
		if bot_count > 0:
			fields[3] += " (%d AI)" % bot_count
		for i in range(5):
			line.set_text(i,str(fields[i]))
		if previous == entry_key(item):
			line.select(0)
	server_empty.visible = entries.is_empty()
	join_button.disabled = not can_join_selected()

func entry_key(item: Dictionary) -> String:
	return "%s:%s:%s" % [item.get("lobby",0),item.get("address",""),item.get("port",27660)]

func join_selected() -> void:
	if not can_join_selected():
		return
	var item: Dictionary = server_table.get_selected().get_metadata(0)
	if item.has("lobby"): lobby_requested.emit(int(item.lobby))
	else: join_requested.emit(str(item.address),int(item.get("port",27660)))

func show_direct() -> void:
	_page("direct","Multiplayer")
	title(body,"Direct connect")
	var form := VBoxContainer.new()
	form.custom_minimum_size.x = COLUMN
	form.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	form.add_theme_constant_override("separation",10)
	body.add_child(form)
	caption(form,"Server address")
	var address := LineEdit.new()
	address.placeholder_text = "IP address or hostname"
	address.custom_minimum_size.y = 42
	form.add_child(address)
	caption(form,"Game port")
	var port := SpinBox.new()
	port.min_value = 1
	port.max_value = 65535
	port.value = 27660
	port.custom_minimum_size.y = 42
	form.add_child(port)
	spacer(body)
	var foot := row(body)
	button(foot,"Back",show_browser)
	spacer(foot)
	var join := button(foot,"Join server",func(): join_requested.emit(address.text.strip_edges(),int(port.value)),true)
	join.disabled = true
	address.text_changed.connect(func(value: String): join.disabled = value.strip_edges().is_empty())
	address.text_submitted.connect(func(_value: String):
		if not join.disabled:
			join.pressed.emit()
	)
	address.grab_focus()

func new_match() -> void:
	host_bots = 0
	host_size = 0
	host_map = ""
	host_mode = ""
	host_weapons = {}
	create_page()

func create_page() -> void:
	_page("create","Match setup")
	title(body,"Create match")
	var form := _scroll_list("create")
	caption(form,"Server name")
	var field := LineEdit.new()
	field.max_length = 48
	field.text = host_name
	form.add_child(field)
	if online:
		caption(form,"Who can join")
		var doors := row(form)
		for access in ["Public","Friends only","LAN"]:
			option(doors,access,choose_access.bind(access),host_access == access)
	caption(form,"Lobby size")
	var sizes := row(form)
	for count in Matches.SIZES:
		var b := option(sizes,str(count),choose_size.bind(count),count == host_size)
		b.custom_minimum_size.x = 70
	if host_size > 0:
		var bots := row(form)
		label(bots,"Starting bots",16,MUTED)
		var count := OptionButton.new()
		for n in host_size:
			count.add_item(str(n))
		count.selected = host_bots
		count.item_selected.connect(func(index: int): host_bots = index)
		bots.add_child(count)
		label(bots,"   Bot difficulty",16,MUTED)
		bots.add_child(difficulty_picker(host_difficulty,func(level: String): host_difficulty = level))
	caption(form,"Map")
	var maps := row(form)
	for map_name: String in Matches.MAPS:
		map_card(maps,map_name)
	caption(form,"Mode")
	var modes := HFlowContainer.new()
	modes.add_theme_constant_override("h_separation",12)
	modes.add_theme_constant_override("v_separation",10)
	form.add_child(modes)
	for mode in Matches.modes(host_map):
		var b := option(modes,mode,choose_mode.bind(mode),host_mode == mode)
		b.disabled = host_map == ""
	caption(form,"Weapons")
	var arms := row(form)
	option(arms,"Standard",choose_standard,host_mode != "" and host_weapons.is_empty()).disabled = host_mode == ""
	option(arms,"Customize…" if host_weapons.is_empty() else "Custom, edit…",show_weapons,not host_weapons.is_empty()).disabled = host_mode == ""
	if not host_weapons.is_empty(): label(form,Armory.summary(host_weapons,host_mode,host_map),15,MUTED)
	var foot := row(body)
	button(foot,"Back",show_browser)
	spacer(foot)
	var start := button(foot,"Start game",func(): host_requested.emit(host_name.strip_edges(),host_size,host_map,host_mode,host_bots,host_difficulty,host_access if online else "LAN",host_weapons),true)
	start.disabled = host_mode == "" or host_name.strip_edges().is_empty()
	field.text_changed.connect(func(value: String):
		host_name = value
		start.disabled = host_mode == "" or value.strip_edges().is_empty()
	)

func map_card(parent: Control, map_name: String) -> void:
	var card := Widgets.MapCard.new()
	card.chosen = host_map == map_name
	card.picture = load(PREVIEWS[map_name])
	card.disabled = host_size == 0 or host_size > Matches.ROOM[map_name]
	card.custom_minimum_size = Vector2(260,190)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.pressed.connect(choose_map.bind(map_name))
	parent.add_child(card)
	var texts := VBoxContainer.new()
	texts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	texts.add_theme_constant_override("separation",-2)
	card.add_child(texts)
	texts.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	texts.offset_left = 14
	texts.offset_right = -14
	texts.offset_top = -86
	var fade := .45 if card.disabled else 1.0
	title(texts,map_name,17).add_theme_color_override("font_color",Color(TEXT,fade))
	var blurb := label(texts,BLURB[map_name],12,Color(MUTED,fade))
	blurb.add_theme_constant_override("line_spacing",-3)
	blurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

func difficulty_picker(current: String, chosen: Callable) -> OptionButton:
	var picker := OptionButton.new()
	for level in Matches.BOT_DIFFICULTIES:
		picker.add_item(level)
	picker.selected = maxi(0,Matches.BOT_DIFFICULTIES.find(current))
	picker.item_selected.connect(func(index: int): chosen.call(Matches.BOT_DIFFICULTIES[index]))
	return picker

func choose_access(value: String) -> void:
	host_access = value
	create_page()

func choose_size(value: int) -> void:
	host_size = value
	if host_map != "" and value > Matches.ROOM[host_map]:
		host_map = ""
		host_mode = ""
		host_weapons = {}
	host_bots = mini(host_bots, value - 1)
	create_page()

func choose_map(value := Matches.ORIGINAL) -> void:
	host_map = value
	if host_mode not in Matches.modes(value):
		host_mode = ""
		host_weapons = {}
	_refit_weapons()
	create_page()

func choose_mode(value: String) -> void:
	host_mode = value
	# These modes are all about their weapons, so picking one means wanting those.
	if Matches.LOADOUTS.has(value): host_weapons = {}
	_refit_weapons()
	create_page()

## Custom weapons survive a change of mode. On another map only the starting weapons still make sense.
func _refit_weapons() -> void:
	if host_weapons.is_empty(): return
	var spots: Array = Armory.LEVELS[host_map].armory()
	if spots.any(func(spot): return not host_weapons.pads.has(spot.key)) or spots.size() != host_weapons.pads.size(): host_weapons.erase("pads")
	host_weapons = Matches.clean(host_weapons,host_mode,spots)

func choose_standard() -> void:
	host_weapons = {}
	create_page()

func show_weapons() -> void:
	if host_weapons.is_empty():
		var saved = config.get_value("weapons",host_map+"/"+host_mode,{})
		host_weapons = Matches.clean(saved if saved is Dictionary else {},host_mode,Armory.LEVELS[host_map].armory())
	_page("weapons","Match setup")
	var heading := row(body)
	title(heading,"Custom weapons",28)
	label(heading,"%s on %s" % [host_mode,host_map],16,MUTED)
	var editor := Armory.new()
	body.add_child(editor)
	editor.build(self,host_map,host_weapons)
	var foot := row(body)
	button(foot,"Reset to standard %s" % host_mode,func():
		host_weapons = Matches.preset(host_mode,Armory.LEVELS[host_map].armory())
		show_weapons())
	spacer(foot)
	button(foot,"Done",finish_weapons,true)

func finish_weapons() -> void:
	# Nothing changed is the same as not customizing.
	if host_weapons == Matches.preset(host_mode,Armory.LEVELS[host_map].armory()): host_weapons = {}
	config.set_value("weapons",host_map+"/"+host_mode,host_weapons if not host_weapons.is_empty() else null)
	config.save(save_file)
	create_page()

func show_settings(tab: String = "General") -> void:
	_page("settings","Preferences")
	title(body,"Settings")
	var tabs := row(body)
	for page in ["General","Key bindings","Controller","Video","Audio"]:
		option(tabs,page,show_settings.bind(page),tab == page)
	var settings := _scroll_list("settings/"+tab)
	settings.add_theme_constant_override("separation",6)
	scroll.custom_minimum_size.x = COLUMN+20
	scroll.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	match tab:
		"General":
			slider(settings,"Field of view","fov",60,140,1)
			slider(settings,"Horizontal look sensitivity","sensitivity_x",0,20,0.01)
			slider(settings,"Vertical look sensitivity","sensitivity_y",0,20,0.01)
		"Key bindings":
			column_names(settings,"Action",[["Default",110],["Secondary",150]])
			for action in actions:
				var controls := setting(settings,actions[action][0],42)
				label(controls,key_name(actions[action][1]),16,ACCENT).custom_minimum_size.x = 110
				var bind := Button.new()
				bind.custom_minimum_size = Vector2(150,34)
				bind.text = key_name(int(config.get_value("secondary",action,0)))
				bind.pressed.connect(listen_for_key.bind(action,bind))
				controls.add_child(bind)
		"Controller":
			slider(settings,"Horizontal stick sensitivity","pad_x",0,20,0.1)
			slider(settings,"Vertical stick sensitivity","pad_y",0,20,0.1)
			toggle(settings,"Aim assist","pad_assist",true,func(on: bool): ProjectSettings.set_setting("arena/pad_assist",on),"general")
			toggle(settings,"Invert vertical look","pad_invert",false,func(on: bool): ProjectSettings.set_setting("arena/pad_invert",on),"general")
			pad_page(settings)
		"Audio":
			slider(settings,"Master volume (%)","volume",0,100,1)
		"Video":
			video_settings(settings)
	var foot := row(body)
	button(foot,"Back",func():
		if in_match:
			show_pause()
		else:
			show_home()
	)

## Names over the columns of a list of settings, each with its width.
func column_names(parent: Control, first: String, others: Array) -> void:
	var inset := MarginContainer.new()
	for side in ["left","right"]: inset.add_theme_constant_override("margin_"+side,16)
	parent.add_child(inset)
	var line := row(inset)
	caption(line,first).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for other: Array in others: caption(line,other[0]).custom_minimum_size.x = other[1]

const PRESET_NOTES := {
	"Competitive": "Highest frame rate. Clean image with no bloom, haze, ambient shading or dust.",
	"Balanced": "Adds ambient shading and smoother edges.",
	"High": "Adds volumetric light and softer shadows.",
	"Cinematic": "Adds bounce light, reflections and the sharpest shadows."}

func video_settings(parent: Control) -> void:
	choice(parent,"Quality","preset",Quality.PRESETS,Quality.preset,func(id: String): Quality.choose(id,get_viewport()))
	label(parent,"     "+PRESET_NOTES[Quality.preset],14,MUTED)
	choice(parent,"Display mode","window",Quality.WINDOWS,str(config.get_value("video","window","Windowed")),Quality.window)
	var caps := Quality.FRAME_CAPS.map(func(n): return "Unlimited" if n == 0 else str(n))
	var cap := int(config.get_value("video","cap",0))
	choice(parent,"Frame rate limit","cap",caps,"Unlimited" if cap == 0 else str(cap),func(id: String): Quality.frame_cap(int(id)),func(id: String): return int(id))
	toggle(parent,"Vertical sync","vsync",true,Quality.vsync)
	toggle(parent,"Show performance bar","show_fps",false,func(on: bool): ProjectSettings.set_setting("arena/show_fps",on))
	var scale := float(config.get_value("video","scale",100.0))
	var control := meter(parent,"Render scale (%)",50,100,5,scale)
	var readout := meter_value(control,str(int(scale)))
	control.value_changed.connect(func(value: float):
		readout.text = str(int(value))
		Quality.render_scale(value,get_viewport())
		_save_video("scale",value))

func _save_video(key: String, value: Variant, section := "video") -> void:
	config.set_value(section,key,value)
	config.save(save_file)

func choice(parent: Control, name_of_it: String, key: String, options: Array, current: String, apply: Callable, stored := Callable()) -> void:
	var line := setting(parent,name_of_it)
	var picker := OptionButton.new()
	picker.custom_minimum_size = Vector2(210,36)
	picker.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for option: String in options: picker.add_item(option)
	picker.selected = maxi(0,options.find(current))
	line.add_child(picker)
	picker.item_selected.connect(func(index: int):
		var id: String = options[index]
		apply.call(id)
		_save_video(key,stored.call(id) if stored.is_valid() else id)
		if key == "preset": show_settings("Video"))

func toggle(parent: Control, name_of_it: String, key: String, fallback: bool, apply: Callable, section := "video") -> void:
	var line := setting(parent,name_of_it)
	var control := Widgets.Switch.new()
	control.button_pressed = bool(config.get_value(section,key,fallback))
	line.add_child(control)
	control.toggled.connect(func(on: bool):
		apply.call(on)
		_save_video(key,on,section))

## Every action with its two buttons. Moving, looking and the match menu cannot be changed.
func pad_page(parent: Control) -> void:
	column_names(parent,"Buttons",[["First",200],["Second",200]])
	for action in Gamepad.buttons:
		var line := setting(parent,Gamepad.TITLES[action],42)
		pad_buttons[action] = []
		for slot in 2:
			var bind := Button.new()
			bind.custom_minimum_size = Vector2(200,34)
			bind.pressed.connect(listen_for_pad.bind(action,slot))
			line.add_child(bind)
			pad_buttons[action].append(bind)
	for line in [["Move","Left stick"],["Look","Right stick"],["Match menu",Gamepad.title(JOY_BUTTON_START)]]:
		var fixed := setting(parent,line[0],42)
		label(fixed,line[1],16,ACCENT).custom_minimum_size.x = 200
		label(fixed,"").custom_minimum_size.x = 200
	button(parent,"Reset buttons",func():
		Gamepad.reset()
		if config.has_section("pad"): config.erase_section("pad")
		config.save(save_file)
		_end_pad("Buttons are back to the defaults."))
	_end_pad()

func listen_for_pad(action: String, slot: int) -> void:
	_end_pad()
	awaiting = action
	pad_slot = slot
	pad_buttons[action][slot].text = "Press a button…"
	var note := "Press a controller button or trigger. %s or Esc cancels." % Gamepad.title(JOY_BUTTON_START)
	if Gamepad.buttons[action][1] != Gamepad.NONE: note += " Press the current one to remove it."
	if action == "interact": note += " On the reload button, pick up becomes a hold."
	set_status(note)
	_keep_in_view(pad_buttons[action][slot])

## The status line takes its room from the list, which can push the button being set out of sight.
func _keep_in_view(control: Control) -> void:
	for i in 2: await get_tree().process_frame
	if not is_instance_valid(control): return
	var up: Node = control.get_parent()
	while up != null and not up is ScrollContainer: up = up.get_parent()
	if up != null: up.ensure_control_visible(control)

func _end_pad(status := "") -> void:
	awaiting = ""
	pad_slot = -1
	for action in pad_buttons:
		for slot in 2: pad_buttons[action][slot].text = Gamepad.slot_title(action,slot)
	set_status(status)

func _hear_pad(event: InputEvent) -> void:
	# A click elsewhere calls it off and still counts as a click.
	if event is InputEventMouseButton and event.pressed: _end_pad()
	if event is InputEventMouse: return
	get_viewport().set_input_as_handled()
	if (event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE) or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_START):
		_end_pad()
		return
	var code := Gamepad.code_of(event)
	if code == Gamepad.NONE: return
	var problem := Gamepad.assign(awaiting,pad_slot,code)
	if problem.is_empty():
		for action in Gamepad.buttons: config.set_value("pad",action,Gamepad.buttons[action])
		config.save(save_file)
	_end_pad(problem)

func listen_for_key(action: String, control: Button) -> void:
	awaiting = action
	bind_button = control
	control.text = "Press a key…"
	set_status("Press a key or mouse button. Esc cancels.")

func _set_volume(percent: float) -> void:
	AudioServer.set_bus_mute(0,percent <= 0)
	if percent > 0:
		AudioServer.set_bus_volume_db(0,linear_to_db(percent / 100.0))

## Sliders move in fine steps for the mouse. A controller gets forty across.
func _pad_steps(control: HSlider) -> void:
	control.gui_input.connect(func(event: InputEvent):
		if not (event is InputEventJoypadButton or event is InputEventJoypadMotion): return
		for way in {"ui_left": -1.0,"ui_right": 1.0}:
			# A stick reports every little movement, but only counts once each time it is pushed over.
			if event.is_action(way) and Input.is_action_just_pressed(way):
				control.value += maxf(control.step,(control.max_value-control.min_value)/40.0)*(-1.0 if way == "ui_left" else 1.0)
				control.accept_event())

func meter(parent: Control, name_of_it: String, low: float, high: float, step_size: float, value: float) -> HSlider:
	var line := setting(parent,name_of_it)
	var control := Widgets.Meter.new()
	control.min_value = low
	control.max_value = high
	control.step = step_size
	control.value = value
	line.add_child(control)
	return control

## The number beside a slider.
func meter_value(control: HSlider, value: String) -> Label:
	var readout := label(control.get_parent(),value,18,Style.GLOW)
	readout.add_theme_font_override("font",Style.font(true))
	readout.custom_minimum_size.x = 58
	readout.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	return readout

func slider(parent: Control, name_of_it: String, key: String, low: float, high: float, step_size: float) -> void:
	var value := float(ProjectSettings.get_setting("arena/"+key))
	var control := meter(parent,name_of_it,low,high,step_size,value)
	var readout := meter_value(control,str(int(value)) if step_size == 1 else "%.2f" % value)
	_pad_steps(control)
	control.value_changed.connect(func(new_value: float):
		readout.text = str(int(new_value)) if step_size == 1 else "%.2f" % new_value
		ProjectSettings.set_setting("arena/"+key,new_value)
		if key == "volume":
			_set_volume(new_value)
		config.set_value("general",key,new_value)
		config.save(save_file)
	)
