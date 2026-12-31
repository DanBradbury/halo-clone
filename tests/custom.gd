extends SceneTree
## godot --headless --path . --script res://tests/custom.gd
## A match with the host's own starting weapons and weapon spots, on a mode's rules: the setup page, the match and a guest in it.

const Game = preload("res://main.gd")
const Menu = preload("res://menu.gd")
const Matches = preload("res://match_options.gd")
const Armory = preload("res://menu/armory.gd")
const CTF := "Capture the Flag"
# Never the settings of whoever runs this.
const SETTINGS := "user://custom_test.cfg"
var failures: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func expect(ok: bool, message: String) -> void:
	if not ok: failures.append(message)

func until(done: Callable, seconds := 8.0) -> bool:
	var end := Time.get_ticks_msec()+int(seconds*1000)
	while Time.get_ticks_msec() < end:
		if done.call(): return true
		await process_frame
	return false

func open(title: String) -> Game:
	var game := Game.new()
	game.name = title
	set_multiplayer(SceneMultiplayer.new(),NodePath("/root/"+title))
	game.menu.save_file = SETTINGS
	root.add_child(game)
	return game

func click(item: Control) -> void:
	for down in [true,false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = item.get_global_rect().get_center()
		event.global_position = event.position
		event.pressed = down
		root.push_input(event)
		await process_frame

func kind_at(game: Game, key: String) -> String:
	return game.arena.pickup_nodes[key].get_meta("weapon") if game.arena.pickup_nodes.has(key) else ""

func check_maps() -> void:
	for map: String in Matches.MAPS:
		var spots: Array = Armory.LEVELS[map].armory()
		var arena: Node3D = Armory.LEVELS[map].new()
		root.add_child(arena)
		expect(arena.pickup_nodes.keys() == spots.map(func(spot): return spot.key),map+": spots differ from the map")
		for spot: Dictionary in spots:
			var item: Node3D = arena.pickup_nodes[spot.key]
			expect(item.get_meta("weapon") == spot.kind and item.get_meta("respawn") == spot.seconds,map+": wrong item at "+spot.key)
			expect(Vector2(item.position.x-spot.at.x,item.position.z-spot.at.z).length() < .01,map+": wrong place for "+spot.key)
			expect(spot.seconds in Matches.SPOT_SECONDS and spot.kind in Matches.SPOT_KINDS,map+": cannot be chosen: "+spot.key)
			var half: Vector2 = Armory.PLANS[map][0]
			expect(absf(spot.at.x) < half.x and absf(spot.at.z) < half.y,map+": off the plan: "+spot.key)
		arena.free()
		for n in Armory.PLANS[map][2].size(): expect(ResourceLoader.exists("res://menu/floors/%s_%d.png" % [Armory.PLANS[map][1],n]),map+": no picture of floor %d" % n)

func check_clean() -> void:
	var spots: Array = Armory.LEVELS[Matches.ORIGINAL].armory()
	var plain := Matches.preset("Death Match",spots)
	expect(Matches.clean({},"Death Match",spots) == plain,"An empty setup changed something")
	expect(Matches.clean({"guns": ["br","br"],"grenades": "x","stickies": 90,"pads": {"rocket_0": ["nuke",5],"sword_0": ["br",-1],"sniper_0": 3,"odd": ["br",5]}},"Death Match",spots)
		== {"guns": ["br","pistol"],"grenades": 2,"stickies": 2,"pads": plain.pads},"Nonsense got through")
	for i in 200:
		var hand := Matches.draw([Matches.RANDOM,"sword"])
		expect(hand[0] in Matches.GUNS and hand[0] != "sword" and hand[1] == "sword","Bad draw "+str(hand))
		hand = Matches.draw([Matches.RANDOM,Matches.RANDOM])
		expect(hand[0] in Matches.GUNS and hand[1] in Matches.GUNS and hand[0] != hand[1],"Bad draw "+str(hand))

## Makes a setup the way a player would, and returns it.
func check_page() -> Dictionary:
	root.size = Vector2i(1280,720)
	var menu := Menu.new()
	menu.save_file = SETTINGS
	root.add_child(menu)
	Menu.Gamepad.active = false
	menu.new_match()
	menu.choose_size(4)
	menu.choose_map(Matches.TEMPLE)
	menu.choose_mode(CTF)
	menu.show_weapons()
	menu.finish_weapons()
	expect(menu.screen == "create" and menu.host_weapons.is_empty(),"Looking without changing anything made a custom match")
	menu.show_weapons()
	for i in 4: await process_frame
	var editor: Armory = menu.body.get_child(1)
	for map_floor in 2:
		editor.show_floor(map_floor)
		for pin in editor.pins.values(): expect(not pin.visible or editor.plan.get_global_rect().grow(6).encloses(pin.get_global_rect()),"Pin outside the plan: "+pin.spot.key)
	await click(editor.tabs[0])
	expect(editor.level == 0,"Floor tab")
	await click(editor.pins.shotgun_2)
	expect(editor.picked == "shotgun_2","Clicked a pin and nothing happened")
	await click(editor.choices["rocket"])
	expect(menu.host_weapons.pads.shotgun_2 == ["rocket",60],"Wrong spot: "+str(menu.host_weapons.pads.shotgun_2))
	editor.pick("smg_0")
	editor._kind_chosen(Matches.NONE)
	expect(editor.refill.disabled,"An empty spot still asks for a time")
	await click(editor.spread)
	for n in 4: expect(menu.host_weapons.pads["smg_%d" % n][0] == Matches.NONE,"Not copied to smg_%d" % n)
	editor.pick("sniper_0")
	editor._kind_chosen(Matches.RANDOM)
	editor.refill.item_selected.emit(Matches.SPOT_SECONDS.find(5))
	# Choosing the other hand's gun trades them.
	editor._start_chosen(Matches.GUNS.find("pistol"),0)
	expect(menu.host_weapons.guns == ["pistol","br"],"Same gun twice: "+str(menu.host_weapons.guns))
	editor._start_chosen(Matches.GUNS.find("shotgun"),0)
	editor._start_chosen(Matches.GUNS.size(),1)
	menu.host_weapons.stickies = 1
	menu.finish_weapons()
	var made := menu.host_weapons.duplicate(true)
	expect(made.guns == ["shotgun",Matches.RANDOM] and made.pads.sniper_0 == [Matches.RANDOM,5],"Setup lost on the way back")
	menu.choose_mode("Oddball")
	expect(menu.host_weapons == made,"Another mode dropped the custom weapons")
	menu.choose_map(Matches.JUNGLE)
	expect(menu.host_weapons.guns == made.guns and menu.host_weapons.pads == Matches.preset("Oddball",Armory.LEVELS[Matches.JUNGLE].armory()).pads,"Wrong weapons after changing the map")
	menu.choose_mode(Matches.SHOTTY_SNIPER)
	expect(menu.host_weapons.is_empty(),"Shotty/Sniper kept other weapons")
	# The last setup for a map and mode is remembered.
	menu.new_match()
	menu.choose_size(4)
	menu.choose_map(Matches.TEMPLE)
	menu.choose_mode(CTF)
	expect(menu.host_weapons.is_empty(),"A fresh match started out custom")
	menu.show_weapons()
	expect(menu.host_weapons == made,"Setup not remembered")
	menu.queue_free()
	return made

func check_match(made: Dictionary) -> void:
	var host := open("Host")
	var guest := open("Guest")
	host._host("Custom",4,Matches.TEMPLE,CTF,0,"Normal","LAN",made)
	expect(host.connected and host.objectives != null,"Not a Capture the Flag match")
	if not host.connected: return
	expect(host.discovery.info.mode == CTF+" (custom)","Listing")
	guest._join("127.0.0.1",Game.PORT)
	expect(await until(func(): return guest.connected and host.teams.size() == 2 and guest.teams.size() == 2),"Guest never got in")
	var id: int = guest.multiplayer.get_unique_id()
	host.set_physics_process(false)
	guest.set_physics_process(false)
	for game: Game in [host,guest]:
		expect(kind_at(game,"shotgun_2") == "rocket",game.name+": spot not changed")
		expect(kind_at(game,"shotgun_1") == "shotgun",game.name+": wrong spot changed")
		expect(not game.arena.pickup_nodes.has("smg_0"),game.name+": empty spot is there")
		expect(game.arena.pickup_nodes.sniper_0.get_meta("respawn") == 5,game.name+": wrong time")
	expect(await until(func(): return kind_at(host,"sniper_0") == kind_at(guest,"sniper_0")),"Random spot differs for the guest")
	# Everyone draws their own second gun, a new one each life, and both sides agree on it.
	var seen := {}
	var theirs = host.actors.get_node(str(id))
	var own = guest.actors.get_node(str(id))
	for life in 12:
		theirs.respawn_at(theirs.position,0)
		expect(await until(func(): return own.inventory == theirs.inventory and own.travel_revision == theirs.travel_revision),"Guest holds other guns than the host thinks")
		expect(theirs.inventory[0] == "shotgun" and theirs.inventory[1] != "shotgun" and theirs.inventory.size() == 2,"Wrong start "+str(theirs.inventory))
		expect(theirs.grenades == 2 and theirs.stickies == 1,"Wrong grenades")
		seen[theirs.inventory[1]] = true
	expect(seen.size() > 2,"The random gun never changes")
	# A random spot changes when it refills, for everyone.
	seen = {}
	for i in 12:
		host._use_pad("sniper_0")
		expect(host.cooldowns.sniper_0-Time.get_ticks_msec() in range(4000,5001),"Wrong refill time")
		host.cooldowns.sniper_0 = 0
		host._physics_process(.016)
		var now := kind_at(host,"sniper_0")
		expect(host.arena.pickup_nodes.sniper_0.visible,"Random spot never refilled")
		expect(await until(func(): return kind_at(guest,"sniper_0") == now and guest.arena.pickup_nodes.sniper_0.visible),"Guest missed the new gun")
		seen[now] = true
	expect(seen.size() > 2,"The random spot never changes")
	guest._leave()
	host._leave()
	expect(host.custom.is_empty(),"Custom weapons outlived the match")
	host._host("Plain",4,Matches.TEMPLE,CTF)
	expect(host.actors.get_node("1").inventory == ["br","pistol"] and kind_at(host,"smg_0") == "smg","Custom weapons leaked into the next match")
	host._leave()
	host.queue_free()
	guest.queue_free()

func run() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS))
	check_maps()
	check_clean()
	var made := await check_page()
	await check_match(made)
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS))
	for failure in failures: printerr(failure)
	print("Custom matches: ",failures.size()," failures")
	quit(int(not failures.is_empty()))
