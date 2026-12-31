extends SceneTree
## godot --headless --path . --script res://tests/menu_scroll.gd
## Picking a size, map, mode or video preset leaves the page where it was, and the performance bar follows its setting.

const Menu = preload("res://menu.gd")
const Gamepad = preload("res://player/gamepad.gd")
const PerfBar = preload("res://look/perf_bar.gd")
# Never the settings of whoever runs this.
const SETTINGS := "user://menu_scroll_test.cfg"
var failures: Array[String] = []
var menu: Menu

func _initialize() -> void:
	run.call_deferred()

func expect(ok: bool, message: String) -> void:
	if not ok: failures.append(message)

func settle() -> void:
	for i in 4: await process_frame

func find_button(text: String) -> Button:
	for item in menu.scroll.find_children("*","Button",true,false):
		if item.text == text and not item.disabled: return item
	return null

## A real press and release at the button's middle, or as near to it as the list shows.
func click(item: Control) -> void:
	var at := item.get_global_rect().intersection(menu.scroll.get_global_rect()).get_center()
	for down in [true,false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = at
		event.global_position = at
		event.pressed = down
		root.push_input(event)
		await process_frame

func check_pick(what: String, text: String, at: int, chosen: Callable) -> void:
	menu.scroll.scroll_vertical = at
	await settle()
	var before := menu.scroll.scroll_vertical
	expect(at == 0 or before > 0,what+": the page has nothing to scroll")
	var page := menu.scroll
	await click(find_button(text))
	expect(menu.scroll != page and chosen.call(),what+": click missed")
	expect(menu.scroll.scroll_vertical == before,"%s: moved from %d to %d" % [what,before,menu.scroll.scroll_vertical])
	await settle()
	expect(menu.scroll.scroll_vertical == before,"%s: drifted from %d to %d" % [what,before,menu.scroll.scroll_vertical])

func run() -> void:
	root.size = Vector2i(1280,720)
	menu = Menu.new()
	menu.save_file = SETTINGS
	root.add_child(menu)
	Gamepad.active = false
	menu.new_match()
	menu.choose_size(4)
	await settle()
	for at in [0,20,9999]:
		menu.host_mode = ""
		await check_pick("Map from %d" % at,"",at,func(): return menu.host_map != "")
		# At the very top the modes are still below the fold.
		if at > 0: await check_pick("Mode from %d" % at,"Death Match",at,func(): return menu.host_mode == "Death Match")
		# Scrolled to the very end, the sizes are above the top of the page.
		if at < 9999: await check_pick("Size from %d" % at,"6",at,func(): return menu.host_size == 6)
	menu.show_browser()
	menu.new_match()
	menu.choose_size(4)
	await settle()
	expect(menu.scroll.scroll_vertical == 0,"A fresh setup page kept the old position")
	# Keys and controllers still bring what they land on into view.
	var key := InputEventKey.new()
	key.keycode = KEY_TAB
	key.pressed = true
	root.push_input(key)
	menu.choose_map()
	await settle()
	find_button("Death Match").grab_focus()
	await settle()
	expect(menu.scroll.scroll_vertical > 0,"Keyboard focus was left out of view")

	var bar := PerfBar.new()
	root.add_child(bar)
	ProjectSettings.set_setting("arena/show_fps",false)
	await settle()
	expect(not bar.visible,"Performance bar shown while off")
	ProjectSettings.set_setting("arena/show_fps",true)
	var until := Time.get_ticks_msec()+600
	while Time.get_ticks_msec() < until: await process_frame
	expect(bar.visible and not bar.items.is_empty() and bar.items[0][0] == "FPS" and int(bar.items[0][1]) > 0,"Performance bar has no frame rate")
	expect(not bar.items.any(func(item): return item[0] == "Ping(ms)"),"Ping shown without a host to measure")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS))
	for failure in failures: printerr(failure)
	print("Menu scroll: ",failures.size()," failures")
	quit(int(not failures.is_empty()))
