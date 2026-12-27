extends SceneTree
## godot --headless --fixed-fps 60 --path . --script res://tests/gamepad.gd
## Controller bindings, menus without a mouse, stick look, and an aim assist that knows its limits.

const Menu = preload("res://menu.gd")
const Pilot = preload("res://player.gd")
const Gamepad = preload("res://player/gamepad.gd")
const STEP := 1.0/60.0
# Never the settings of whoever runs this.
const SETTINGS := "user://gamepad_test.cfg"
var failures: Array[String] = []
var me: Pilot
var foe: Pilot

func _initialize() -> void:
	run.call_deferred()

func expect(ok: bool, message: String) -> void:
	if not ok: failures.append(message)

func press(index: int) -> void:
	for down in [true,false]:
		var event := InputEventJoypadButton.new()
		event.button_index = index
		event.pressed = down
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		await process_frame
		await process_frame

func pilot(id: int, at: Vector3) -> Pilot:
	var p := Pilot.new()
	p.peer_id = id
	root.add_child(p)
	p.set_physics_process(false)
	p.set_process(false)
	p.global_position = at
	return p

func settle() -> void:
	for i in 2: await physics_frame

## Aims at the foe's chest, off to one side by `aside` radians.
func aim(aside := 0.0) -> void:
	var to: Vector3 = foe.global_position+Vector3.UP*1.1-me.eye()
	me.rotation.y = atan2(-to.x,-to.z)+aside
	me.pitch = atan2(to.y,Vector2(to.x,to.z).length())
	me.gamepad.release()

## How far one frame of stick turns the view.
func turned(stick: Vector2) -> float:
	var before := me.rotation.y
	me.gamepad.look(me,stick,false,STEP)
	return absf(wrapf(me.rotation.y-before,-PI,PI))

## The share of a strafing foe's movement that the view follows.
func followed(stick := Vector2.ZERO, moving := true) -> float:
	foe.position = Vector3(0,0,-12)
	aim()
	me.gamepad.look(me,stick,moving,STEP)
	var before := me.rotation.y
	for i in 20:
		foe.position.x += .04
		await physics_frame
		me.gamepad.look(me,stick,moving,STEP)
	var to := foe.position-me.eye()
	return wrapf(me.rotation.y-before,-PI,PI)/atan2(-to.x,-to.z)

func menus() -> void:
	var menu := Menu.new()
	menu.save_file = SETTINGS
	root.add_child(menu)
	for action in Gamepad.DEFAULTS.keys()+Gamepad.AXES.keys():
		if action == "interact": continue
		expect(InputMap.action_get_events(action).any(func(e): return e is InputEventJoypadButton or e is InputEventJoypadMotion),action+": not on the controller")
	var focus := func() -> Control: return root.gui_get_focus_owner()
	await press(JOY_BUTTON_DPAD_DOWN)
	expect(Gamepad.active and focus.call() != null,"no focus on the home page")
	var first: Control = focus.call()
	await press(JOY_BUTTON_DPAD_DOWN)
	expect(focus.call() != first,"the D-pad did not move on the home page")
	await press(JOY_BUTTON_A)
	expect(menu.screen == "create","A did not open the match page")
	menu.new_match()
	await process_frame
	await process_frame
	for i in 3: await press(JOY_BUTTON_DPAD_RIGHT)
	var at: Control = focus.call()
	expect(at != null,"no focus on the match page")
	menu.choose_size(4)
	await process_frame
	await process_frame
	expect(focus.call() != null and focus.call() != at,"focus lost when the page was rebuilt")
	await press(JOY_BUTTON_B)
	expect(menu.screen == "browser","B did not go back")
	menu.show_settings("Controller")
	await process_frame
	await process_frame
	expect(focus.call() != null,"no focus on the settings page")
	var slide := HSlider.new()
	slide.max_value = 20.0
	slide.step = .1
	slide.value = 5.0
	menu._pad_steps(slide)
	menu.body.add_child(slide)
	slide.grab_focus()
	await press(JOY_BUTTON_DPAD_RIGHT)
	expect(is_equal_approx(slide.value,5.5),"slider moved to %.2f" % slide.value)
	# In a match B is a blow, and only Start opens and closes the menu.
	menu.enter_match()
	await press(JOY_BUTTON_B)
	await press(JOY_BUTTON_A)
	expect(not menu.visible,"B or A touched the menu during play")
	await press(JOY_BUTTON_START)
	expect(menu.visible and menu.screen == "pause","Start did not open the match menu")
	await press(JOY_BUTTON_START)
	expect(not menu.visible,"Start did not close the match menu")
	expect(Gamepad.interact_hint() == "HOLD X","prompt does not name the controller button")
	var key := InputEventKey.new()
	key.physical_keycode = KEY_W
	Gamepad.note(key)
	expect(not Gamepad.active and Gamepad.interact_hint() == "E","prompt did not go back to the keyboard")
	menu.queue_free()
	await process_frame

func pull(axis: int, value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = value
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	await process_frame

func on(action: String) -> Array:
	return Gamepad.buttons[action]

## What a press of a button sets off, out of everything that can be moved.
func sets_off(index: int) -> Array:
	var event := InputEventJoypadButton.new()
	event.button_index = index
	event.pressed = true
	return Gamepad.DEFAULTS.keys().filter(func(action): return InputMap.event_is_action(event,action))

func remapping() -> void:
	const A := JOY_BUTTON_A
	const B := JOY_BUTTON_B
	const X := JOY_BUTTON_X
	const Y := JOY_BUTTON_Y
	const LB := JOY_BUTTON_LEFT_SHOULDER
	const RB := JOY_BUTTON_RIGHT_SHOULDER
	const NONE := Gamepad.NONE
	Gamepad.reset()
	expect(sets_off(X) == ["reload"],"X does more than reload on a press")
	# Trading places.
	expect(Gamepad.assign("jump",0,LB).is_empty() and on("jump") == [LB,NONE] and on("grenade") == [A,NONE],"jump and frag did not trade")
	expect(sets_off(A) == ["grenade"] and sets_off(LB) == ["jump"],"the trade never reached the input map")
	# Taking someone's only button without one to give back is refused, and changes nothing.
	var before: Dictionary = Gamepad.buttons.duplicate(true)
	expect(not Gamepad.assign("jump",1,Y).is_empty() and Gamepad.buttons == before,"switch weapon lost its only button")
	expect(Gamepad.assign("crouch",1,B).is_empty() and on("melee") == [RB,NONE],"melee did not fall back to its other button")
	expect(Gamepad.assign("crouch",1,B).is_empty() and on("crouch")[1] == NONE and sets_off(B).is_empty(),"a button could not be removed")
	expect(Gamepad.assign("crouch",0,on("crouch")[0]).is_empty() and on("crouch")[0] != NONE,"the only button was removed")
	# Pick up follows reload, shares with it, or gets a button of its own.
	Gamepad.reset()
	Gamepad.assign("reload",0,RB)
	expect(on("reload") == [RB,NONE] and on("interact") == [RB,NONE] and on("melee") == [B,X],"pick up did not follow reload")
	expect(Gamepad.slot_title("interact",0) == "Hold Right bumper","shared pick up is not shown as a hold")
	Gamepad.assign("interact",0,JOY_BUTTON_DPAD_UP)
	expect(sets_off(JOY_BUTTON_DPAD_UP) == ["interact"] and Gamepad.slot_title("interact",0) == "D-pad up","pick up on its own button is not a press")
	Gamepad.assign("interact",0,RB)
	expect(on("reload") == [RB,NONE] and sets_off(RB) == ["reload"],"reload and pick up cannot share again")
	expect(Gamepad.title(X,"DualSense Wireless Controller") == "Square" and Gamepad.title(X,"Xbox Series Controller") == "X","wrong button names")
	# Holding it, but not when it was already down as play resumed.
	Gamepad.active = true
	var down := InputEventJoypadButton.new()
	down.button_index = RB
	down.pressed = true
	Input.parse_input_event(down)
	Input.flush_buffered_events()
	expect(not Gamepad.held_interact(true,.2) and Gamepad.held_interact(true,.2) and not Gamepad.held_interact(true,.2),"a hold did not pick up once")
	Gamepad.held = 0.0
	expect(not Gamepad.held_interact(false,.1) and not Gamepad.held_interact(true,.5),"a button held through a menu picked up")
	down = down.duplicate()
	down.pressed = false
	Input.parse_input_event(down)
	Input.flush_buffered_events()
	# Nonsense in the file gives the defaults.
	for bad in [{"jump": [JOY_BUTTON_START,NONE]},{"jump": [B,NONE]},{"jump": ["A",NONE]},{"jump": [NONE,NONE]},{"jump": [NONE,A]}]:
		Gamepad.restore(bad)
		expect(Gamepad.buttons == Gamepad.DEFAULTS,"accepted %s" % bad)
	# On the page, with presses.
	Gamepad.reset()
	var menu := Menu.new()
	menu.save_file = SETTINGS
	root.add_child(menu)
	menu.show_settings("Controller")
	await process_frame
	await process_frame
	var spot: Button = menu.pad_buttons["jump"][0]
	spot.grab_focus()
	await press(A)
	expect(menu.awaiting == "jump","A did not start listening")
	await press(JOY_BUTTON_START)
	expect(menu.awaiting == "" and on("jump")[0] == A and menu.screen == "settings","Start did not cancel")
	await press(A)
	await press(B)
	expect(menu.screen == "settings" and on("jump")[0] == B and on("melee")[0] == A and spot.text == "B","B was not taken as the new button")
	expect(menu.awaiting == "" and root.gui_get_focus_owner() == spot,"focus moved or it is still listening")
	await press(A)
	await press(A)
	expect(menu.awaiting == "" and on("jump")[0] == A,"giving A back started listening again")
	await press(A)
	await pull(JOY_AXIS_LEFT_Y,1.0)
	await pull(JOY_AXIS_LEFT_Y,0.0)
	expect(menu.awaiting == "jump" and root.gui_get_focus_owner() == spot,"a stick got through while listening")
	menu.enter_match()
	expect(menu.awaiting == "","still listening as a match begins")
	menu.show_settings("Controller")
	menu.listen_for_pad("jump",0)
	# Fire is down while its trigger is given away, and must not stay down.
	await pull(JOY_AXIS_TRIGGER_RIGHT,1.0)
	await pull(JOY_AXIS_TRIGGER_RIGHT,0.0)
	expect(on("jump")[0] == Gamepad.RIGHT_TRIGGER and on("fire")[0] == A,"a trigger was not taken")
	expect(not Input.is_action_pressed("fire") and not Input.is_action_pressed("jump"),"a moved button is stuck down")
	menu.queue_free()
	await process_frame
	# It is still there next time, until it is reset.
	Gamepad.buttons = Gamepad.DEFAULTS.duplicate(true)
	menu = Menu.new()
	menu.save_file = SETTINGS
	root.add_child(menu)
	expect(on("jump")[0] == Gamepad.RIGHT_TRIGGER and sets_off(A) == ["fire"],"buttons were not saved")
	menu.show_settings("Controller")
	for item in menu.body.find_children("*","Button",true,false):
		if item.text == "Reset buttons": item.pressed.emit()
	expect(Gamepad.buttons == Gamepad.DEFAULTS and sets_off(A) == ["jump"] and menu.pad_buttons["jump"][0].text == "A","reset did not work")
	var saved := ConfigFile.new()
	saved.load(SETTINGS)
	expect(not saved.has_section("pad"),"reset left buttons in the file")
	menu.queue_free()
	await process_frame
	DirAccess.remove_absolute(SETTINGS)

func run() -> void:
	if FileAccess.file_exists(SETTINGS): DirAccess.remove_absolute(SETTINGS)
	await menus()
	await remapping()
	ProjectSettings.set_setting("arena/pad_x",5.0)
	ProjectSettings.set_setting("arena/pad_y",5.0)
	ProjectSettings.set_setting("arena/pad_invert",false)
	ProjectSettings.set_setting("arena/pad_assist",true)
	me = pilot(-1,Vector3.ZERO)
	foe = pilot(-2,Vector3(0,0,-12))
	me.weapon = "br"
	await settle()
	# The stick.
	expect(Gamepad.shape(Vector2(.1,.05)) == Vector2.ZERO,"a resting stick drifts")
	expect(is_equal_approx(Gamepad.shape(Vector2(0,1)).y,1.0),"full stick is not full speed")
	expect(Gamepad.shape(Vector2(.5,0)).x < .3,"no fine control at half stick")
	me.rotation.y = PI*.5
	me.pitch = 0
	me.gamepad.look(me,Vector2(1,-1),false,STEP)
	expect(me.rotation.y < PI*.5 and me.pitch > 0,"right and up went the wrong way")
	me.rotation.y = PI*.5
	var open := turned(Vector2(1,0))
	me.aiming = true
	me.rotation.y = PI*.5
	expect(turned(Vector2(1,0)) < open*.7,"zoom does not steady the stick")
	me.aiming = false
	# Slower over a target, but only as fast as before well away from it.
	aim()
	var over := turned(Vector2(1,0))
	expect(over < open*.6 and over > open*.4,"look over a target runs at %.2f" % (over/open))
	aim(.4)
	expect(is_equal_approx(turned(Vector2(1,0)),open),"slowed far from any target")
	# A stick follows a strafing target part of the way. Hands off, nothing happens.
	var share: float = await followed()
	expect(share > .35 and share < .6,"followed %.2f of a strafe" % share)
	share = await followed(Vector2.ZERO,false)
	expect(is_zero_approx(share),"aimed by itself")
	foe.position = Vector3(0,0,-12)
	await settle()
	aim(.03)
	var still := me.rotation.y
	for i in 30: me.gamepad.look(me,Vector2.ZERO,true,STEP)
	expect(is_equal_approx(me.rotation.y,still),"pulled towards someone standing still")
	aim()
	me.pitch = atan2(foe.position.y+1.75-me.eye().y,12.0)
	still = me.pitch
	for i in 30: me.gamepad.look(me,Vector2.ZERO,true,STEP)
	expect(is_equal_approx(me.pitch,still),"dragged off the head")
	# No help against the hidden, teammates, the far off, or when it is switched off.
	aim()
	foe.cloak_left = 5
	expect(is_equal_approx(turned(Vector2(1,0)),open),"gave away a cloaked enemy")
	foe.cloak_left = 0
	me.team = 1
	foe.team = 1
	aim()
	expect(is_equal_approx(turned(Vector2(1,0)),open),"helped aim at a teammate")
	me.team = -1
	foe.team = -1
	me.weapon = "sword"
	aim()
	expect(is_equal_approx(turned(Vector2(1,0)),open),"helped a sword from out of reach")
	me.weapon = "br"
	ProjectSettings.set_setting("arena/pad_assist",false)
	aim()
	expect(is_equal_approx(turned(Vector2(1,0)),open),"still on when switched off")
	ProjectSettings.set_setting("arena/pad_assist",true)
	var wall := StaticBody3D.new()
	var box := CollisionShape3D.new()
	box.shape = BoxShape3D.new()
	box.shape.size = Vector3(6,6,.5)
	wall.add_child(box)
	wall.position = Vector3(0,1,-6)
	root.add_child(wall)
	await settle()
	aim()
	expect(is_equal_approx(turned(Vector2(1,0)),open),"gave away someone behind a wall")
	for failure in failures: printerr(failure)
	print("Gamepad: ",failures.size()," failures")
	quit(int(not failures.is_empty()))
