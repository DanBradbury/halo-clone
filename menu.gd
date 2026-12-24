extends CanvasLayer

const Matches = preload("res://match_options.gd")

signal host_requested(server_name: String, size: int, map: String, mode: String, bots: int, difficulty: String)
signal bot_difficulty_changed(difficulty: String)
signal add_bot_requested
signal remove_bot_requested
signal join_requested(address: String, port: int)
signal refresh_requested
signal leave_requested
signal resume_requested

const CHART = preload("res://menu/chart.gd")
const UI = preload("res://look/ui.gd")
const BASE := Color("#0d1413")
const PANEL := Color("#16211f")
const BORDER := Color("#344a4d")
const TEXT := Color("#e6f2f0")
const MUTED := Color("#8ea6a5")
# The accent keeps its historical name; it is now the shared white-cyan energy colour.
const LIME := UI.ICE
const SAVE := "user://controls.cfg"
var actions := {
	"move_forward": ["Move forward",KEY_W], "move_backward": ["Move backward",KEY_S],
	"move_left": ["Move left",KEY_A], "move_right": ["Move right",KEY_D],
	"jump": ["Jump",KEY_SPACE], "walk": ["Walk",KEY_SHIFT], "crouch": ["Crouch",KEY_CTRL],
	"fire": ["Fire",-MOUSE_BUTTON_LEFT], "zoom": ["Zoom",-MOUSE_BUTTON_RIGHT],
	"grenade": ["Throw frag",KEY_G], "melee": ["Melee",KEY_F], "reload": ["Reload",KEY_R], "swap_weapon": ["Switch weapon",KEY_Q],
	"interact": ["Pick up weapon",KEY_E], "scoreboard": ["Scoreboard",KEY_TAB]
}
var config := ConfigFile.new()
var screen := ""
var in_match := false
var frame: ColorRect
var body: VBoxContainer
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
var host_name := "Arena lobby"
var awaiting := ""
var bind_button: Button
var theme_ui := Theme.new()

func _ready() -> void:
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS
	config.load(SAVE)
	# Honor secondary bindings saved before frag grenades were introduced.
	var occupied := []
	for action in actions:
		if action != "grenade":
			occupied.append(actions[action][1])
			occupied.append(int(config.get_value("secondary",action,0)))
	for candidate in range(KEY_G, KEY_Z + 1):
		if candidate not in occupied:
			actions["grenade"][1] = candidate
			break
	for action in actions:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		add_binding(action, actions[action][1])
		var saved := int(config.get_value("secondary",action,0))
		if saved != 0:
			add_binding(action,saved)
	for setting in ["fov","sensitivity_x","sensitivity_y"]:
		var default_value := 100.0 if setting == "fov" else 5.0
		var min_value := 60.0 if setting == "fov" else 0.0
		var max_value := 140.0 if setting == "fov" else 20.0
		ProjectSettings.set_setting("arena/"+setting,clampf(float(config.get_value("general",setting,default_value)),min_value,max_value))
	var volume := clampf(float(config.get_value("general","volume",80.0)),0.0,100.0)
	ProjectSettings.set_setting("arena/volume",volume)
	_set_volume(volume)
	theme_ui.default_font_size = 16
	theme_ui.default_font = UI.font()
	for state in ["normal","hover","pressed","focus","disabled"]:
		var color := PANEL
		if state == "hover" or state == "focus":
			color = Color("#1e3236")
		elif state == "pressed":
			color = Color("#284349")
		theme_ui.set_stylebox(state,"Button",style(color,LIME if state == "focus" else BORDER))
	theme_ui.set_stylebox("normal","LineEdit",style(BASE,BORDER))
	theme_ui.set_stylebox("focus","LineEdit",style(BASE,LIME))
	theme_ui.set_stylebox("panel","Tree",style(BASE,BORDER))
	theme_ui.set_stylebox("selected","Tree",style(Color("#1c3940"),LIME))
	theme_ui.set_stylebox("selected_focus","Tree",style(Color("#1c3940"),LIME))
	theme_ui.set_constant("v_separation","Tree",12)
	show_home()

func style(bg: Color, outline: Color) -> StyleBoxFlat:
	return UI.box(bg, outline, 7)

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

func _input(event: InputEvent) -> void:
	if awaiting != "":
		var code := 0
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
			config.save(SAVE)
			bind_button.text = key_name(code)
			awaiting = ""
			set_status("")
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if not visible and in_match:
			show_pause()
		elif screen == "pause":
			resume_game()
		elif screen == "settings" and in_match:
			show_pause()
		elif screen == "direct" or screen == "create":
			show_browser()
		elif not in_match:
			show_home()

func _page(id: String, section: String) -> void:
	screen = id
	awaiting = ""
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if is_instance_valid(frame):
		remove_child(frame)
		frame.queue_free()
	frame = ColorRect.new()
	frame.color = BASE
	frame.theme = theme_ui
	add_child(frame)
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var margin := MarginContainer.new()
	frame.add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for edge in ["left","right"]:
		margin.add_theme_constant_override("margin_"+edge,32)
	for edge in ["top","bottom"]:
		margin.add_theme_constant_override("margin_"+edge,20)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation",12)
	margin.add_child(column)
	var header := row(column)
	var mark := ColorRect.new()
	mark.color = LIME
	mark.custom_minimum_size = Vector2(6,24)
	header.add_child(mark)
	label(header,"VECTOR FALL",20,TEXT)
	spacer(header)
	label(header,section.to_upper()+"    /    PLAYTEST",14,MUTED)
	column.add_child(HSeparator.new())
	body = VBoxContainer.new()
	body.add_theme_constant_override("separation",12)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(body)
	notice = label(column,"",14,LIME)
	notice.visible = false

func label(parent: Control, value: String, font_size: int = 16, color: Color = TEXT) -> Label:
	var item := Label.new()
	item.text = value
	item.add_theme_font_size_override("font_size",font_size)
	item.add_theme_color_override("font_color",color)
	parent.add_child(item)
	return item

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

func button(parent: Control, title: String, callback: Callable, primary: bool = false) -> Button:
	var item := Button.new()
	item.text = title
	item.custom_minimum_size.y = 42
	if primary:
		for state in ["normal","hover","pressed","focus"]:
			var fill := LIME if state == "normal" else Color("#cdf4ff")
			item.add_theme_stylebox_override(state,style(fill,TEXT if state == "focus" else fill))
			item.add_theme_color_override("font_"+state+"_color",BASE)
		item.add_theme_color_override("font_color",BASE)
		item.add_theme_color_override("font_hover_pressed_color",BASE)
	item.pressed.connect(callback)
	parent.add_child(item)
	return item

func show_home() -> void:
	in_match = false
	_page("home","Main menu")
	var hero := row(body)
	hero.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var nav := VBoxContainer.new()
	nav.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nav.add_theme_constant_override("separation",12)
	hero.add_child(nav)
	spacer(nav)
	label(nav,"MULTIPLAYER   /   ARENA FPS",14,LIME)
	var title := label(nav,"VECTOR\nFALL",clampi(roundi(get_viewport().get_visible_rect().size.y / 10),48,88))
	title.add_theme_constant_override("line_spacing",-15)
	button(nav,"Server browser",open_browser,true)
	button(nav,"Create match",new_match)
	button(nav,"Settings",show_settings)
	button(nav,"Quit game",func(): get_tree().quit())
	spacer(nav)
	var feature := VBoxContainer.new()
	feature.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	feature.size_flags_stretch_ratio = 1.55
	hero.add_child(feature)
	var chart := CHART.new()
	chart.size_flags_vertical = Control.SIZE_EXPAND_FILL
	feature.add_child(chart)
	var caption := row(feature)
	label(caption,"THE ARENA",22)
	spacer(caption)
	label(caption,"2—10 PLAYERS",14,MUTED)

func enter_match() -> void:
	in_match = true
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
	spacer(body)
	label(body,"Match menu",38)
	button(body,"Resume game",resume_game,true)
	if multiplayer.is_server():
		var bots := row(body)
		label(bots,"Bots in match   %d" % match_bots)
		spacer(bots)
		var remove := button(bots,"Remove bot",func(): remove_bot_requested.emit())
		remove.disabled = match_bots == 0
		var add := button(bots,"Add bot",func(): add_bot_requested.emit())
		add.disabled = free_slots == 0
		var skill := row(body)
		label(skill,"Bot difficulty")
		spacer(skill)
		skill.add_child(difficulty_picker(host_difficulty,func(level: String):
			host_difficulty = level
			bot_difficulty_changed.emit(level)))
	button(body,"Settings",show_settings)
	button(body,"Leave match",func(): leave_requested.emit())
	spacer(body)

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
	label(heading,"Server browser",36)
	spacer(heading)
	button(heading,"Create match",new_match,true)
	var filters := row(body)
	label(filters,"LOCAL NETWORK",14,LIME)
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
		server_table.set_column_title(i,titles[i])
		server_table.set_column_title_alignment(i,HORIZONTAL_ALIGNMENT_LEFT)
		server_table.set_column_expand_ratio(i,[4,2,3,2,1][i])
	server_empty = Label.new()
	listing.add_child(server_empty)
	server_empty.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	server_empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	server_empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	server_empty.mouse_filter = Control.MOUSE_FILTER_IGNORE
	server_empty.text = "No local lobbies found.\nCreate a match or connect by address."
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
		previous = "%s:%s" % [previous_data.get("address",""),previous_data.get("port",27660)]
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
		if previous == "%s:%s" % [item.get("address",""),item.get("port",27660)]:
			line.select(0)
	server_empty.visible = entries.is_empty()
	join_button.disabled = not can_join_selected()

func join_selected() -> void:
	if not can_join_selected():
		return
	var item: Dictionary = server_table.get_selected().get_metadata(0)
	join_requested.emit(str(item.address),int(item.get("port",27660)))

func show_direct() -> void:
	_page("direct","Multiplayer")
	label(body,"Direct connect",36)
	label(body,"Server address",16,MUTED)
	var address := LineEdit.new()
	address.placeholder_text = "IP address or hostname"
	body.add_child(address)
	label(body,"Game port",16,MUTED)
	var port := SpinBox.new()
	port.min_value = 1
	port.max_value = 65535
	port.value = 27660
	body.add_child(port)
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
	create_page()

func create_page() -> void:
	_page("create","Match setup")
	label(body,"Create match",36)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(scroll)
	var form := VBoxContainer.new()
	form.add_theme_constant_override("separation",10)
	form.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(form)
	label(form,"Server name",16,MUTED)
	var field := LineEdit.new()
	field.max_length = 48
	field.text = host_name
	form.add_child(field)
	label(form,"Lobby size",16,MUTED)
	var sizes := row(form)
	for count in [2,4,8,10]:
		var b := button(sizes,str(count),choose_size.bind(count),count == host_size)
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
		var skill := row(form)
		label(skill,"Bot difficulty",16,MUTED)
		skill.add_child(difficulty_picker(host_difficulty,func(level: String): host_difficulty = level))
	label(form,"Map",16,MUTED)
	var maps := row(form)
	for map_name in Matches.MAPS:
		var b := button(maps,map_name,choose_map.bind(map_name),host_map == map_name)
		b.disabled = host_size == 0 or (map_name == Matches.TEMPLE and host_size > 8)
	label(form,"Mode",16,MUTED)
	var modes := row(form)
	for mode in Matches.modes(host_map):
		var b := button(modes,mode,choose_mode.bind(mode),host_mode == mode)
		b.disabled = host_map == ""
	var foot := row(body)
	button(foot,"Back",show_browser)
	spacer(foot)
	var start := button(foot,"Start game",func(): host_requested.emit(host_name.strip_edges(),host_size,host_map,host_mode,host_bots,host_difficulty),true)
	start.disabled = host_mode == "" or host_name.strip_edges().is_empty()
	field.text_changed.connect(func(value: String):
		host_name = value
		start.disabled = host_mode == "" or value.strip_edges().is_empty()
	)

func difficulty_picker(current: String, chosen: Callable) -> OptionButton:
	var picker := OptionButton.new()
	for level in Matches.BOT_DIFFICULTIES:
		picker.add_item(level)
	picker.selected = maxi(0,Matches.BOT_DIFFICULTIES.find(current))
	picker.item_selected.connect(func(index: int): chosen.call(Matches.BOT_DIFFICULTIES[index]))
	return picker

func choose_size(value: int) -> void:
	host_size = value
	if host_map == Matches.TEMPLE and value > 8:
		host_map = ""
		host_mode = ""
	host_bots = mini(host_bots, value - 1)
	create_page()

func choose_map(value := Matches.ORIGINAL) -> void:
	host_map = value
	if host_mode not in Matches.modes(value):
		host_mode = ""
	create_page()

func choose_mode(value: String) -> void:
	host_mode = value
	create_page()

func show_settings(tab: String = "General") -> void:
	_page("settings","Preferences")
	label(body,"Settings",36)
	var tabs := row(body)
	for title in ["General","Key bindings","Video","Audio"]:
		button(tabs,title,show_settings.bind(title),tab == title)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(scroll)
	var settings := VBoxContainer.new()
	settings.add_theme_constant_override("separation",10)
	settings.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(settings)
	match tab:
		"General":
			slider(settings,"Field of view","fov",60,140,1)
			slider(settings,"Horizontal look sensitivity","sensitivity_x",0,20,0.01)
			slider(settings,"Vertical look sensitivity","sensitivity_y",0,20,0.01)
		"Key bindings":
			var header := row(settings)
			var action_label := label(header,"ACTION",14,MUTED)
			action_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			label(header,"DEFAULT",14,MUTED).custom_minimum_size.x = 100
			label(header,"SECONDARY",14,MUTED).custom_minimum_size.x = 140
			for action in actions:
				var controls := row(settings)
				var name_label := label(controls,actions[action][0])
				name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				label(controls,key_name(actions[action][1]),16,MUTED).custom_minimum_size.x = 100
				var bind := Button.new()
				bind.custom_minimum_size = Vector2(140,36)
				bind.text = key_name(int(config.get_value("secondary",action,0)))
				bind.pressed.connect(listen_for_key.bind(action,bind))
				controls.add_child(bind)
		"Audio":
			slider(settings,"Master volume (%)","volume",0,100,1)
		_:
			label(settings,tab+" settings are in development.",16,MUTED)
	var foot := row(body)
	button(foot,"Back",func():
		if in_match:
			show_pause()
		else:
			show_home()
	)

func listen_for_key(action: String, control: Button) -> void:
	awaiting = action
	bind_button = control
	control.text = "Press a key…"
	set_status("Press a key or mouse button. Esc cancels.")

func _set_volume(percent: float) -> void:
	AudioServer.set_bus_mute(0,percent <= 0)
	if percent > 0:
		AudioServer.set_bus_volume_db(0,linear_to_db(percent / 100.0))

func slider(parent: Control, title: String, key: String, low: float, high: float, step_size: float) -> void:
	var heading := row(parent)
	label(heading,title)
	spacer(heading)
	var value := float(ProjectSettings.get_setting("arena/"+key))
	var readout := label(heading,str(int(value)) if step_size == 1 else "%.2f" % value,18,LIME)
	var control := HSlider.new()
	control.min_value = low
	control.max_value = high
	control.step = step_size
	control.value = value
	control.custom_minimum_size.y = 30
	parent.add_child(control)
	control.value_changed.connect(func(new_value: float):
		readout.text = str(int(new_value)) if step_size == 1 else "%.2f" % new_value
		ProjectSettings.set_setting("arena/"+key,new_value)
		if key == "volume":
			_set_volume(new_value)
		config.set_value("general",key,new_value)
		config.save(SAVE)
	)
