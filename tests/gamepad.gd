extends SceneTree
## godot --headless --fixed-fps 60 --path . --script res://tests/gamepad.gd
## Controller bindings, menus without a mouse, stick look, and an aim assist that knows its limits.

const Menu = preload("res://menu.gd")
const Pilot = preload("res://player.gd")
const Gamepad = preload("res://player/gamepad.gd")
const STEP := 1.0/60.0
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
	root.add_child(menu)
	for action in Gamepad.BUTTONS.keys()+Gamepad.AXES.keys():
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
	# One of the page's own would save to the settings of whoever runs this.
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

func run() -> void:
	await menus()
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
