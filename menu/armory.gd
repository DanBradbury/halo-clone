extends HBoxContainer
## The weapons of a custom match: a plan of the map with every weapon spot on it, the starting guns and grenades,
## and what the picked spot holds. It edits `setup` in place, which has the shape Matches.preset() returns.

const Matches = preload("res://match_options.gd")
const UI = preload("res://look/ui.gd")
const Style = preload("res://look/hud_style.gd")
const Plate = preload("res://look/plate.gd")
const LEVELS := {Matches.ORIGINAL: preload("res://the_arena.gd"), Matches.TEMPLE: preload("res://four_shrines.gd"),
	Matches.JUNGLE: preload("res://overgrowth/overgrowth.gd"), Matches.SLIPSTREAM: preload("res://slipstream.gd"),
	Matches.CANYON: preload("res://canyon/canyon.gd")}
## Half the size of each map's floor pictures in metres, then their files, the name of each floor and the height it ends at.
## tools/readme_art.py makes the pictures from the same numbers.
const PLANS := {
	Matches.ORIGINAL: [Vector2(41.4,31.4),"the_arena",[["Lower floors",4.4],["Upper floor",9.0]]],
	Matches.TEMPLE: [Vector2(49.4,49.4),"four_shrines",[["Lower floor",4.6],["Upper floor",11.5]]],
	Matches.JUNGLE: [Vector2(43.4,38.4),"overgrowth",[["Ground",4.6],["Middle floor",11.4],["Top floor",16.5]]],
	Matches.SLIPSTREAM: [Vector2(73,67.5),"slipstream",[["Bottom deck",4.3],["Middle deck",10.4],["Tower roofs",16.0]]],
	Matches.CANYON: [Vector2(125,70),"copperhead",[["Canyon",14.0]]]}
const NAMES := {"br": "Battle rifle", "pistol": "Pistol", "smg": "SMG", "shotgun": "Shotgun", "sniper": "Sniper", "rocket": "Rocket launcher",
	"sword": "Sword", "repeater": "Repeater", "crystal": "Crystal seeker", "frags": "Frags", "stickies": "Stickies", "camo": "Camouflage",
	Matches.RANDOM: "Random gun", Matches.NONE: "Nothing"}
const ATLAS := preload("res://player/kill_feed_icons.svg")
const ICONS := 16
const CELLS := {"br": 0, "pistol": 1, "shotgun": 2, "sniper": 3, "rocket": 4, "sword": 5, "frags": 6, "smg": 10, "repeater": 11, "crystal": 12, "stickies": 15}
const GUN := Color("#cfe3f5")
const POWER := Color("#ffb13d")
const GRENADE := Color("#7fd68a")
const CHANCE := Color("#e58cff")
const DARK := Color("#0b151d")

var menu
var map_name := ""
var setup := {}
var spots: Array = []
var floors: Array = []
var level := 0
var picked := ""
var plan: Plan
var pins := {}
var tabs: Array[Button] = []
var starts: Array[OptionButton] = []
var title: Label
var choices := {}
var refill: OptionButton
var refill_row: Control
var spread: Button

## How each kind of item looks here. The classes below can reach another class, but not functions of this script.
class Art:
	static func tint(kind: String) -> Color:
		if kind in ["sniper","rocket","sword","camo"]: return POWER
		if kind in ["frags","stickies"]: return GRENADE
		if kind == Matches.RANDOM: return CHANCE
		return GUN if kind != Matches.NONE else UI.DIM

	static func draw_kind(canvas: Control, kind: String, area: Rect2, color: Color) -> void:
		if CELLS.has(kind):
			var cell := ATLAS.get_size()/Vector2(ICONS,1)
			var icon := Vector2(area.size.x,area.size.x*cell.y/cell.x)
			canvas.draw_texture_rect_region(ATLAS,Rect2(area.get_center()-icon*.5,icon),Rect2(Vector2(CELLS[kind]*cell.x,0),cell),color)
			return
		var middle := area.get_center()
		match kind:
			"camo":
				canvas.draw_arc(middle,7,0,TAU,24,color,2.0,true)
				canvas.draw_circle(middle,2.5,color)
			Matches.RANDOM: canvas.draw_string(Style.font(true),middle+Vector2(-20,7),"?",HORIZONTAL_ALIGNMENT_CENTER,40,20,color)
			_: canvas.draw_line(middle-Vector2(6,0),middle+Vector2(6,0),color,2.5)

## The floor being looked at. It keeps the map's proportions and puts each pin where its spot is.
class Plan extends Control:
	var half := Vector2.ONE
	var picture: Texture2D
	func area() -> Rect2:
		var across := half*2
		var room := size-Vector2(8,8)
		var fit := across*minf(room.x/across.x,room.y/across.y)
		return Rect2((size-fit)*.5,fit)
	func _notification(what: int) -> void:
		if what != NOTIFICATION_RESIZED: return
		for pin in get_children(): settle(pin)
		queue_redraw()
	func settle(pin: Control) -> void:
		var box := area()
		var at: Vector3 = pin.spot.at
		pin.size = Pin.SIZE
		pin.position = (box.position+(Vector2(at.x,at.z)/(half*2)+Vector2(.5,.5))*box.size-Pin.SIZE*.5).round()
	func _draw() -> void:
		draw_texture_rect(picture,area(),false)
		draw_rect(area(),Color(Style.LINE,.5),false,1.2)

class Pin extends Button:
	const SIZE := Vector2(40,24)
	var spot := {}
	var kind := ""
	var chosen := false
	func _draw() -> void:
		var hot := chosen or has_focus() or is_hovered()
		var color := Art.tint(kind)
		var shape := Style.clipped(Rect2(Vector2.ZERO,size),6)
		if chosen: Style.haze(self,Rect2(Vector2.ZERO,size).grow(16),Color(color,.55))
		draw_colored_polygon(shape,color if chosen else Color(DARK,.92))
		if hot: Style.glow_line(self,Style.closed(shape),Color.WHITE,1.6)
		else: draw_polyline(Style.closed(shape),Color(color,.8),1.1,true)
		Art.draw_kind(self,kind,Rect2(Vector2(3,2),size-Vector2(6,4)),DARK if chosen else color)

## One entry in the list of things a spot can hold.
class Choice extends Button:
	var kind := ""
	func _draw() -> void:
		Art.draw_kind(self,kind,Rect2(Vector2(size.x*.5-22,5),Vector2(44,20)),DARK if button_pressed else Art.tint(kind))

func build(owner_menu, level_name: String, weapons: Dictionary) -> void:
	menu = owner_menu
	map_name = level_name
	setup = weapons
	spots = LEVELS[map_name].armory()
	floors = PLANS[map_name][2]
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation",24)
	var left := _column(self,10)
	left.size_flags_stretch_ratio = .86
	var switches: HBoxContainer = menu.row(left)
	for n in floors.size():
		var tab: Button = menu.button(switches,floors[n][0],show_floor.bind(n))
		tab.toggle_mode = true
		tab.custom_minimum_size.y = 34
		tabs.append(tab)
	plan = Plan.new()
	plan.size_flags_vertical = Control.SIZE_EXPAND_FILL
	plan.half = PLANS[map_name][0]
	left.add_child(plan)
	for spot: Dictionary in spots:
		var pin := Pin.new()
		pin.spot = spot
		pin.custom_minimum_size = Pin.SIZE
		for state in ["normal","hover","pressed","focus"]: pin.add_theme_stylebox_override(state,StyleBoxEmpty.new())
		pin.pressed.connect(pick.bind(spot.key))
		plan.add_child(pin)
		pins[spot.key] = pin

	var right := _column(self,8)
	menu.caption(right,"Everyone spawns with")
	var hands: HBoxContainer = menu.row(right)
	for i in 2:
		var gun := _picker(hands,"Weapon %d" % (i+1),Matches.GUNS+[Matches.RANDOM],func(kind): return NAMES[kind])
		gun.item_selected.connect(_start_chosen.bind(i))
		starts.append(gun)
	var pouch: HBoxContainer = menu.row(right)
	for type: Array in [["grenades","Frags"],["stickies","Stickies"]]:
		var count := _picker(pouch,type[1],range(Matches.MOST_GRENADES+1),str)
		count.selected = setup[type[0]]
		count.item_selected.connect(func(index: int): setup[type[0]] = index)
	var space := Control.new()
	space.custom_minimum_size.y = 4
	right.add_child(space)
	title = menu.caption(right,"")
	var grid := GridContainer.new()
	grid.columns = 5
	for gap in ["h_separation","v_separation"]: grid.add_theme_constant_override(gap,6)
	right.add_child(grid)
	var group := ButtonGroup.new()
	for kind: String in Matches.SPOT_KINDS:
		var choice := Choice.new()
		choice.kind = kind
		choice.text = NAMES[kind]
		choice.toggle_mode = true
		choice.button_group = group
		choice.custom_minimum_size = Vector2(0,52)
		choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		choice.clip_text = true
		choice.add_theme_font_size_override("font_size",13)
		for state in ["normal","hover","pressed","hover_pressed","focus"]:
			var on: bool = state in ["pressed","hover_pressed"]
			var tint := Art.tint(kind)
			var box := Plate.pane(state,Vector2(4,4))
			if on: box = Plate.make(Plate.PANE,tint.lightened(.45),tint,Color.WHITE,true,Vector2(4,4))
			elif state == "normal": box.edge = Color(tint,.40)
			box.content_margin_top = 28
			choice.add_theme_stylebox_override(state,box)
		for state in ["font_pressed_color","font_hover_pressed_color"]: choice.add_theme_color_override(state,DARK)
		choice.pressed.connect(_kind_chosen.bind(kind))
		grid.add_child(choice)
		choices[kind] = choice
	refill_row = menu.row(right)
	refill = _picker(refill_row,"Comes back after",Matches.SPOT_SECONDS,func(seconds): return "%d seconds" % seconds)
	refill.item_selected.connect(func(index: int):
		setup.pads[picked][1] = Matches.SPOT_SECONDS[index]
		_refresh())
	var copies: HBoxContainer = menu.row(right)
	spread = menu.button(copies,"",func(): _copy_to(spots.filter(func(spot): return spot.kind == _spot(picked).kind)))
	menu.button(copies,"Copy to every spot",func(): _copy_to(spots))
	for item: Button in copies.get_children(): item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	picked = spots[0].key
	show_floor(0)
	var hint: Label = menu.label(right,"A random gun to spawn with changes every life. On the map it changes each time it comes back.",13,menu.MUTED)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

func _column(parent: Control, gap: int) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation",gap)
	parent.add_child(column)
	return column

func _picker(parent: Control, caption: String, values: Array, naming: Callable) -> OptionButton:
	menu.label(parent,caption,16,menu.MUTED)
	var picker := OptionButton.new()
	for value in values: picker.add_item(naming.call(value))
	picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(picker)
	return picker

func _spot(key: String) -> Dictionary:
	return spots.filter(func(spot): return spot.key == key)[0]

func floor_of(spot: Dictionary) -> int:
	for n in floors.size(): if spot.at.y <= floors[n][1]: return n
	return floors.size()-1

func show_floor(n: int) -> void:
	level = n
	plan.picture = load("res://menu/floors/%s_%d.png" % [PLANS[map_name][1],n])
	plan.queue_redraw()
	if floor_of(_spot(picked)) != n:
		for spot: Dictionary in spots:
			if floor_of(spot) == n:
				picked = spot.key
				break
	_refresh()

func pick(key: String) -> void:
	picked = key
	show_floor(floor_of(_spot(key)))

func _start_chosen(index: int, hand: int) -> void:
	var kind: String = (Matches.GUNS+[Matches.RANDOM])[index]
	# Nobody carries two of the same gun, so picking the other hand's trades them.
	if kind != Matches.RANDOM and setup.guns[1-hand] == kind: setup.guns[1-hand] = setup.guns[hand]
	setup.guns[hand] = kind
	_refresh()

func _kind_chosen(kind: String) -> void:
	setup.pads[picked][0] = kind
	_refresh()

func _copy_to(targets: Array) -> void:
	for spot: Dictionary in targets: setup.pads[spot.key] = setup.pads[picked].duplicate()
	_refresh()

func _refresh() -> void:
	for n in tabs.size(): tabs[n].set_pressed_no_signal(n == level)
	for i in 2: starts[i].selected = (Matches.GUNS+[Matches.RANDOM]).find(setup.guns[i])
	for spot: Dictionary in spots:
		var pin: Pin = pins[spot.key]
		pin.visible = floor_of(spot) == level
		pin.kind = setup.pads[spot.key][0]
		pin.chosen = spot.key == picked
		pin.tooltip_text = NAMES[pin.kind]
		pin.queue_redraw()
	pins[picked].move_to_front()
	var original := _spot(picked)
	title.text = "PICKED SPOT   /   NORMALLY %s" % str(NAMES[original.kind]).to_upper()
	for kind: String in choices: choices[kind].set_pressed_no_signal(kind == setup.pads[picked][0])
	for choice: Choice in choices.values(): choice.queue_redraw()
	refill.selected = Matches.SPOT_SECONDS.find(setup.pads[picked][1])
	refill.disabled = setup.pads[picked][0] == Matches.NONE
	spread.text = "Copy to all %s spots" % str(NAMES[original.kind]).to_lower().replace("smg","SMG")

## What a setup changes, in one line.
static func summary(weapons: Dictionary, mode: String, level_name: String) -> String:
	var plain: Dictionary = Matches.preset(mode,LEVELS[level_name].armory())
	var changed: int = plain.pads.keys().filter(func(key): return plain.pads[key] != weapons.pads[key]).size()
	return "Spawn with %s and %s, %d frags, %d stickies.  %d of %d weapon spots changed." % [NAMES[weapons.guns[0]],NAMES[weapons.guns[1]],
		weapons.grenades,weapons.stickies,changed,plain.pads.size()]
