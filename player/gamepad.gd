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

const BUTTONS := {
	"jump": [JOY_BUTTON_A], "melee": [JOY_BUTTON_B,JOY_BUTTON_RIGHT_SHOULDER], "reload": [JOY_BUTTON_X], "swap_weapon": [JOY_BUTTON_Y],
	"grenade": [JOY_BUTTON_LEFT_SHOULDER], "crouch": [JOY_BUTTON_LEFT_STICK], "scoreboard": [JOY_BUTTON_BACK]}
const AXES := {
	"move_left": [JOY_AXIS_LEFT_X,-1.0], "move_right": [JOY_AXIS_LEFT_X,1.0], "move_forward": [JOY_AXIS_LEFT_Y,-1.0], "move_backward": [JOY_AXIS_LEFT_Y,1.0],
	"zoom": [JOY_AXIS_TRIGGER_LEFT,1.0], "fire": [JOY_AXIS_TRIGGER_RIGHT,1.0]}
## Menus. Not all of these are on a controller by default. The shoulder buttons step through a page,
## which gets out of lists and fields that keep the stick to themselves.
const MENU_BUTTONS := {
	"ui_accept": JOY_BUTTON_A, "ui_cancel": JOY_BUTTON_B, "ui_focus_next": JOY_BUTTON_RIGHT_SHOULDER, "ui_focus_prev": JOY_BUTTON_LEFT_SHOULDER,
	"ui_up": JOY_BUTTON_DPAD_UP, "ui_down": JOY_BUTTON_DPAD_DOWN, "ui_left": JOY_BUTTON_DPAD_LEFT, "ui_right": JOY_BUTTON_DPAD_RIGHT}
const MENU_AXES := {
	"ui_left": [JOY_AXIS_LEFT_X,-1.0], "ui_right": [JOY_AXIS_LEFT_X,1.0], "ui_up": [JOY_AXIS_LEFT_Y,-1.0], "ui_down": [JOY_AXIS_LEFT_Y,1.0]}
## What the settings page shows, in order.
const LAYOUT := [["Move","Left stick"],["Look","Right stick"],["Fire","Right trigger"],["Zoom","Left trigger"],["Jump","A"],["Melee","B or right bumper"],
	["Reload","X"],["Pick up weapon, take or throw flag","Hold X"],["Switch weapon","Y"],["Throw frag","Left bumper"],["Crouch","Click left stick"],["Scoreboard","Back"],["Match menu","Start"]]

## Whether the last thing touched was a controller, and which one.
static var active := false
static var device := 0
static var held := 0.0

var target
var last_seen := Vector2.ZERO

static func bind_actions() -> void:
	for action in BUTTONS:
		for button in BUTTONS[action]: _bind(action,_button(button))
	for action in AXES:
		_bind(action,_axis(AXES[action]))
	for action in ["fire","zoom"]: InputMap.action_set_deadzone(action,.35)
	for action in MENU_BUTTONS: _bind(action,_button(MENU_BUTTONS[action]))
	for action in MENU_AXES: _bind(action,_axis(MENU_AXES[action]))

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

## True once when X has been held long enough to mean "pick up" rather than "reload".
static func held_interact(delta: float) -> bool:
	if not active or not Input.is_joy_button_pressed(device,JOY_BUTTON_X):
		held = 0.0
		return false
	var before := held
	held += delta
	return before < HOLD_TIME and held >= HOLD_TIME

static func interact_hint() -> String:
	if active: return "HOLD X"
	var bindings := InputMap.action_get_events("interact")
	return bindings[0].as_text().trim_suffix(" (Physical)") if not bindings.is_empty() else ""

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
	var ignored: Array[RID] = [pilot.get_rid()]
	for part in [.6,.9]:
		var hit: Dictionary = pilot.ray(eye,other.global_position+Vector3.UP*other.capsule.height*part,ignored)
		if hit.get("collider") == other: return true
	return false
