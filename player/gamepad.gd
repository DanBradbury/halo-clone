extends RefCounted
## Controller input for the local pilot: stick look, and an aim assist that only ever helps a stick.
##
## The assist turns the pilot's own view, so nothing about it is sent to the server and no shot is ever bent.
## It has two parts. Near an enemy the look slows down, and while a stick is held the view follows part of
## the enemy's movement across the screen. It never turns the view towards someone who is not moving.

const DEAD := .14
const FULL := .96
# Low deflections aim, high ones turn.
const CURVE := 2.0
# Radians per second with the stick all the way over, at the default sensitivity of 5.
const TURN := Vector2(3.6,2.2)
const HOLD_TIME := .30

const HALF_WIDTH := .38
# How far outside a body the assist still reaches, in radians. It fades out towards the edge.
const CONE := .065
const SLOW := .5
const FOLLOW := Vector2(.5,.3)
# How far off each weapon helps, in metres. Past this it could hardly hit anyway.
const REACH := {"sword": 10.0, "flag": 4.0, "shotgun": 14.0, "repeater": 15.0, "sniper": 90.0}
const DEFAULT_REACH := 45.0

## A button is known by its number, a trigger by TRIGGER plus its axis.
const TRIGGER := 100
const NONE := -1
const PULL := .35
const LEFT_TRIGGER := TRIGGER+JOY_AXIS_TRIGGER_LEFT
const RIGHT_TRIGGER := TRIGGER+JOY_AXIS_TRIGGER_RIGHT
## Two places per action, the second usually empty. Start, the sticks and the menus stay as they are.
const DEFAULTS := {
	"fire": [RIGHT_TRIGGER,NONE], "zoom": [LEFT_TRIGGER,NONE], "jump": [JOY_BUTTON_A,NONE], "melee": [JOY_BUTTON_B,JOY_BUTTON_RIGHT_SHOULDER],
	"reload": [JOY_BUTTON_X,NONE], "interact": [JOY_BUTTON_X,NONE], "swap_weapon": [JOY_BUTTON_Y,NONE], "grenade": [JOY_BUTTON_LEFT_SHOULDER,NONE],
	"switch_grenade": [JOY_BUTTON_DPAD_LEFT,NONE],
	"crouch": [JOY_BUTTON_LEFT_STICK,NONE], "scoreboard": [JOY_BUTTON_BACK,NONE]}
const TITLES := {
	"fire": "Fire", "zoom": "Zoom", "jump": "Jump", "melee": "Melee", "reload": "Reload", "interact": "Pick up weapon, take or throw flag",
	"swap_weapon": "Switch weapon", "grenade": "Throw grenade", "switch_grenade": "Switch grenade", "crouch": "Crouch", "scoreboard": "Scoreboard"}
const NAMES := {
	JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y", JOY_BUTTON_BACK: "Back", JOY_BUTTON_START: "Start",
	JOY_BUTTON_LEFT_STICK: "Click left stick", JOY_BUTTON_RIGHT_STICK: "Click right stick",
	JOY_BUTTON_LEFT_SHOULDER: "Left bumper", JOY_BUTTON_RIGHT_SHOULDER: "Right bumper",
	JOY_BUTTON_DPAD_UP: "D-pad up", JOY_BUTTON_DPAD_DOWN: "D-pad down", JOY_BUTTON_DPAD_LEFT: "D-pad left", JOY_BUTTON_DPAD_RIGHT: "D-pad right",
	LEFT_TRIGGER: "Left trigger", RIGHT_TRIGGER: "Right trigger"}
## What is printed on a PlayStation controller instead.
const PLAYSTATION := {
	JOY_BUTTON_A: "Cross", JOY_BUTTON_B: "Circle", JOY_BUTTON_X: "Square", JOY_BUTTON_Y: "Triangle", JOY_BUTTON_BACK: "Create", JOY_BUTTON_START: "Options",
	JOY_BUTTON_LEFT_STICK: "L3", JOY_BUTTON_RIGHT_STICK: "R3", JOY_BUTTON_LEFT_SHOULDER: "L1", JOY_BUTTON_RIGHT_SHOULDER: "R1",
	JOY_BUTTON_TOUCHPAD: "Touchpad", LEFT_TRIGGER: "L2", RIGHT_TRIGGER: "R2"}
const AXES := {
	"move_left": [JOY_AXIS_LEFT_X,-1.0], "move_right": [JOY_AXIS_LEFT_X,1.0], "move_forward": [JOY_AXIS_LEFT_Y,-1.0], "move_backward": [JOY_AXIS_LEFT_Y,1.0]}
## Menus. Not all of these are on a controller by default. The shoulder buttons step through a page,
## which gets out of lists and fields that keep the stick to themselves.
const MENU_BUTTONS := {
	"ui_accept": JOY_BUTTON_A, "ui_cancel": JOY_BUTTON_B, "ui_focus_next": JOY_BUTTON_RIGHT_SHOULDER, "ui_focus_prev": JOY_BUTTON_LEFT_SHOULDER,
	"ui_up": JOY_BUTTON_DPAD_UP, "ui_down": JOY_BUTTON_DPAD_DOWN, "ui_left": JOY_BUTTON_DPAD_LEFT, "ui_right": JOY_BUTTON_DPAD_RIGHT}
const MENU_AXES := {
	"ui_left": [JOY_AXIS_LEFT_X,-1.0], "ui_right": [JOY_AXIS_LEFT_X,1.0], "ui_up": [JOY_AXIS_LEFT_Y,-1.0], "ui_down": [JOY_AXIS_LEFT_Y,1.0]}
## Whether the last thing touched was a controller, and which one.
static var active := false
static var device := 0
static var held := 0.0
static var buttons := DEFAULTS.duplicate(true)

var target
var last_seen := Vector2.ZERO

static func bind_actions() -> void:
	apply()
	for action in AXES: _bind(action,_axis(AXES[action]))
	for action in MENU_BUTTONS: _bind(action,_button(MENU_BUTTONS[action]))
	for action in MENU_AXES: _bind(action,_axis(MENU_AXES[action]))

## Puts the current buttons to work in place of whatever was there.
static func apply() -> void:
	for action in buttons:
		InputMap.action_set_deadzone(action,PULL)
		for event in InputMap.action_get_events(action):
			if event is InputEventJoypadButton or event is InputEventJoypadMotion: InputMap.action_erase_event(action,event)
		for code in buttons[action]:
			# A button shared with reload has to be held to pick up, which held_interact() looks after.
			if code == NONE or (action == "interact" and code in buttons.reload): continue
			_bind(action,_axis([code-TRIGGER,1.0]) if code >= TRIGGER else _button(code))

static func bindable(code: Variant) -> bool:
	if not code is int: return false
	if code >= TRIGGER: return code in [LEFT_TRIGGER,RIGHT_TRIGGER]
	return code >= 0 and code < JOY_BUTTON_SDL_MAX and code not in [JOY_BUTTON_START,JOY_BUTTON_GUIDE]

## The button or trigger an event presses, or NONE.
static func code_of(event: InputEvent) -> int:
	var code := NONE
	if event is InputEventJoypadButton and event.pressed: code = event.button_index
	elif event is InputEventJoypadMotion and event.axis_value > .5: code = TRIGGER+event.axis
	return code if bindable(code) else NONE

static func playstation(joy_name: String) -> bool:
	for word in ["dualsense","dualshock","playstation","sony","ps3","ps4","ps5"]:
		if joy_name.to_lower().contains(word): return true
	return false

static func title(code: int, joy_name := Input.get_joy_name(device)) -> String:
	if code == NONE: return "Assign"
	if playstation(joy_name) and PLAYSTATION.has(code): return PLAYSTATION[code]
	return NAMES.get(code,"Button %d" % code)

## What a place on the settings page reads.
static func slot_title(action: String, slot: int) -> String:
	var code: int = buttons[action][slot]
	var hold: bool = action == "interact" and code != NONE and code in buttons.reload
	return "Hold "+title(code) if hold else title(code)

## Gives an action a button. An action that had it gets the old one in return, so nothing is left without a button.
## Only reload and pick up may share. Returns why not, or nothing when it is done.
static func assign(action: String, slot: int, code: int) -> String:
	var next := buttons.duplicate(true)
	var old: int = next[action][slot]
	var partner: String = {"reload": "interact","interact": "reload"}.get(action,"")
	if old == code:
		# Pressing what is already there takes it off again, as long as another is left.
		if next[action][1-slot] == NONE: return ""
		next[action][slot] = NONE
	else:
		next[action][slot] = code
		if next[action][1-slot] == code: next[action][1-slot] = old
		var gift := old
		if old != NONE and not partner.is_empty() and old in next[partner]:
			# Pick up goes along with reload. The other way round, reload keeps the button.
			if action == "reload" and code not in next.interact: next.interact[next.interact.find(old)] = code
			else: gift = NONE
		for other in next:
			if other == action or other == partner or code not in next[other]: continue
			next[other][next[other].find(code)] = gift
			if next[other][0] == NONE and next[other][1] == NONE:
				return "%s is the only button for %s. Give that another one first." % [title(code),TITLES[other].to_lower()]
	for each in next:
		if next[each][0] == NONE: next[each].reverse()
	buttons = next
	apply()
	return ""

static func reset() -> void:
	buttons = DEFAULTS.duplicate(true)
	apply()

## Takes saved buttons, or the defaults if anything about them does not add up.
static func restore(saved: Dictionary) -> void:
	buttons = DEFAULTS.duplicate(true)
	for action in buttons:
		var pair = saved.get(action)
		if pair is Array and pair.size() == 2: buttons[action] = pair.duplicate()
	# Buttons saved before there was a second grenade may already use this one's default.
	if not saved.get("switch_grenade") is Array or saved.switch_grenade.is_empty():
		var used := []
		for pair in saved.values(): if pair is Array: used.append_array(pair)
		for code in [JOY_BUTTON_DPAD_LEFT,JOY_BUTTON_DPAD_RIGHT,JOY_BUTTON_DPAD_UP,JOY_BUTTON_DPAD_DOWN,JOY_BUTTON_RIGHT_STICK]:
			if code in used: continue
			buttons.switch_grenade = [code,NONE]
			break
	var owner := {}
	for action in buttons:
		var pair: Array = buttons[action]
		var fine: bool = bindable(pair[0]) and (pair[1] is int and pair[1] == NONE or bindable(pair[1])) and pair[0] != pair[1]
		for code in pair:
			if not fine: break
			if code == NONE: continue
			var before: String = owner.get(code,"")
			if not before.is_empty() and not (before == "reload" and action == "interact"): fine = false
			owner[code] = action
		if not fine:
			buttons = DEFAULTS.duplicate(true)
			return

static func _button(index: int) -> InputEventJoypadButton:
	var press := InputEventJoypadButton.new()
	press.button_index = index
	return press

static func _axis(way: Array) -> InputEventJoypadMotion:
	var motion := InputEventJoypadMotion.new()
	motion.axis = way[0]
	motion.axis_value = way[1]
	return motion

static func _bind(action: String, event: InputEvent) -> void:
	event.device = -1
	if not InputMap.action_has_event(action,event): InputMap.action_add_event(action,event)

## Keeps track of what is being played with. A stick has to move for real, since most rest slightly off centre.
static func note(event: InputEvent) -> void:
	if event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf(event.axis_value) > .4):
		active = true
		device = event.device
	elif event is InputEventKey or event is InputEventMouseButton or (event is InputEventMouseMotion and event.relative.length() > 2.0):
		active = false

static func _down(code: int) -> bool:
	if code >= TRIGGER: return Input.get_joy_axis(device,code-TRIGGER) > PULL
	return Input.is_joy_button_pressed(device,code)

## True once when a button shared with reload has been held long enough to mean "pick up".
## A button already down when play resumes counts for nothing until it is let go.
static func held_interact(playing: bool, delta: float) -> bool:
	if not active or not buttons.interact.any(func(code): return code != NONE and code in buttons.reload and _down(code)):
		held = 0.0
		return false
	var before := held
	held = held+delta if playing else HOLD_TIME
	return before < HOLD_TIME and held >= HOLD_TIME and playing

static func interact_hint() -> String:
	if active: return slot_title("interact",0).to_upper()
	for event in InputMap.action_get_events("interact"):
		if event is InputEventKey or event is InputEventMouseButton: return event.as_text().trim_suffix(" - Physical")
	return ""

static func setting(key: String, fallback: Variant) -> Variant:
	return ProjectSettings.get_setting("arena/"+key,fallback)

static func look_stick() -> Vector2:
	return Vector2(Input.get_joy_axis(device,JOY_AXIS_RIGHT_X),Input.get_joy_axis(device,JOY_AXIS_RIGHT_Y))

static func shape(stick: Vector2) -> Vector2:
	var amount := clampf(inverse_lerp(DEAD,FULL,stick.length()),0.0,1.0)
	return stick.normalized()*pow(amount,CURVE)

## Turns the pilot's view for one frame. `stick` is the raw right stick.
func look(pilot, stick: Vector2, moving: bool, delta: float) -> void:
	var push := shape(stick)
	var help := _assist(pilot) if bool(setting("pad_assist",true)) else {}
	var rate := Vector2(float(setting("pad_x",5.0)),float(setting("pad_y",5.0)))/5.0*TURN
	if pilot.aiming: rate *= minf(1.0,1.2/pilot.magnification())
	if not help.is_empty(): rate *= lerpf(1.0,SLOW,help.near)
	var turn := Vector2(-push.x*rate.x,-push.y*rate.y*(-1.0 if setting("pad_invert",false) else 1.0))*delta
	if not help.is_empty() and (moving or not push.is_zero_approx()):
		turn += help.drift*FOLLOW*help.near
	pilot.rotation.y = wrapf(pilot.rotation.y+turn.x,-PI,PI)
	pilot.pitch = clampf(pilot.pitch+turn.y,-1.54,1.54)

func release() -> void:
	target = null

## The enemy nearest the crosshair: how `near` it is, from 0 to 1, and its `drift` across the view since the last frame.
func _assist(pilot) -> Dictionary:
	var best
	var best_near := 0.0
	var best_seen := Vector2.ZERO
	var eye: Vector3 = pilot.eye()
	var cone: float = CONE/(pilot.magnification() if pilot.aiming else 1.0)
	for other in pilot.get_tree().get_nodes_in_group("arena_players"):
		if not pilot.enemy(other) or other.cloak_left > 0: continue
		var to: Vector3 = other.global_position-eye
		if to.length() > REACH.get(pilot.weapon,DEFAULT_REACH): continue
		var flat := maxf(Vector2(to.x,to.z).length(),.2)
		var height: float = other.capsule.height
		var yaw := atan2(-to.x,-to.z)
		# Anywhere from the feet to the helmet counts as on target, so aiming at the head is never dragged down.
		var up: float = clampf(pilot.pitch,atan2(to.y,flat),atan2(to.y+height,flat))-pilot.pitch
		var aside := maxf(0.0,absf(wrapf(yaw-pilot.rotation.y,-PI,PI))-atan2(HALF_WIDTH,flat))*cos(pilot.pitch)
		var near := 1.0-Vector2(aside,up).length()/cone
		if near <= best_near or not _in_sight(pilot,eye,other): continue
		best = other
		best_near = near
		best_seen = Vector2(yaw,atan2(to.y+height*.6,flat))
	var drift := Vector2.ZERO
	if best != null and is_instance_valid(target) and best == target:
		# A respawn or a gate moves someone further than this in one frame. Those are not followed.
		drift = Vector2(wrapf(best_seen.x-last_seen.x,-PI,PI),best_seen.y-last_seen.y)
		if drift.length() > .2: drift = Vector2.ZERO
	target = best
	last_seen = best_seen
	return {} if best == null else {"near": minf(1.0,best_near),"drift": drift}

## Chest or helmet: someone peeking over cover can still be tracked.
func _in_sight(pilot, eye: Vector3, other) -> bool:
	var ignored: Array[RID] = pilot.own_bodies()
	for part in [.6,.9]:
		var hit: Dictionary = pilot.ray(eye,other.global_position+Vector3.UP*other.capsule.height*part,ignored)
		if hit.get("collider") == other: return true
	return false
