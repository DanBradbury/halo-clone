extends CharacterBody3D

signal died(victim_id: int, killer_id: int)

const Soldier = preload("res://player/soldier.gd")
const Ragdoll = preload("res://player/ragdoll.gd")
const Models = preload("res://player/models.gd")
const Hud = preload("res://player/hud.gd")
const Sound = preload("res://player/sound.gd")
const ShieldVoice = preload("res://player/shield_voice.gd")
const Frag = preload("res://player/grenade.gd")
const Repeater = preload("res://player/repeater_tether.gd")
const HitFeedback = preload("res://player/hit_feedback.gd")
const GunFx = preload("res://player/gun_fx.gd")
const GunFeel = preload("res://player/gun_feel.gd")
const MuzzleFlash = preload("res://player/muzzle_flash.gd")
const RocketShell = preload("res://player/rocket_shell.gd")
const Look = preload("res://look/look.gd")
const Moves = preload("res://player/moves.gd")
const Gamepad = preload("res://player/gamepad.gd")
const Matches = preload("res://match_options.gd")
const FRAG_RADIUS := 6.0
const FRAG_DAMAGE := 75.0
# Grenade jumping: your own grenade going off beneath you throws you upward, like a smaller rocket jump. A blast adds
# up to BLAST_LIFT to your climb but never takes it past BLAST_CLIMB, so the timing can be a little off.
const BLAST_LIFT := 10.0
const BLAST_CLIMB := 8.5
## Your own grenade does this share of its damage to you. Your shield soaks it up first, and is not stripped outright.
const FRAG_SELF := .5
## The most of each grenade type anyone can carry.
const GRENADE_LIMIT := 2
## Metres per second along the line of sight, plus a little upward so a level throw carries.
const THROW_SPEED := 24.0
const THROW_LIFT := 3.7
# The helmet, measured from the neck joint. A sniper round through it always kills.
const HEAD_CENTER := Vector3(0,.17,0)
const HEAD_RADIUS := .18
const CAPACITY := {"br":36,"pistol":12,"shotgun":8,"rocket":2,"sniper":4,"sword":0,"smg":32,"repeater":26,"crystal":18}
const BR_SHOT_INTERVAL := 1.0 / 15.0
const BR_RECOVERY := 0.35
const BR_BURST_INTERVAL := 2.0 * BR_SHOT_INTERVAL + BR_RECOVERY
# A pellet does full damage up to SHOTGUN_CLOSE metres, then fades to SHOTGUN_FAINT of it at SHOTGUN_FAR.
const SHOTGUN_CLOSE := 4.0
const SHOTGUN_FAR := 14.0
const SHOTGUN_FAINT := .2
# Time to kill a full shield and health, all headshots to all body shots: battle rifle 1.52 to 2.07 s, pistol 1.70 to 2.27 s,
# SMG 1.10 to 1.70 s. The rifle has to stay ahead of the pistol. tests/kill_times.gd measures every weapon.
const INTERVAL := {"br":BR_BURST_INTERVAL,"pistol":.28,"shotgun":.88,"rocket":1.0,"sniper":.9,"sword":.8,"smg":.088,"repeater":.14,"crystal":.19}
# These fire once per press of the trigger. Holding it down does nothing more.
const SEMI_AUTO := ["pistol"]
# These take one round at a time. Once there is a round to fire, pressing fire ends the reload and lowers the gun.
const LOADS_SINGLY := ["shotgun","rocket"]
# These start reloading by themselves once the last loaded round is gone.
const AUTO_RELOAD := ["rocket","sniper"]
const HEIGHT := 1.90
const CROUCH_HEIGHT := 1.14
## Seconds to get all the way down, or all the way back up.
const CROUCH_TIME := .22
const RUN := 5.6
const GRAVITY := 8.0
const JUMP_SPEED := 6.0
const LIFT_GRAVITY := 16.0
const LIFT_SPEED := 10.72
const LIFT_DURATION := 1.10
# Steering on a man cannon's arc, as the speed it can add and how fast it builds up. Both grow from the first number
# to the second as the pilot comes down, so the landing is theirs to choose.
const FLIGHT_STEER := Vector2(4.5,9.0)
const FLIGHT_GRIP := Vector2(7.0,24.0)
## The most it can add along the arc. Most people arrive holding forward, and should not sail past the landing.
const FLIGHT_FORWARD := 2.0
# A lunge closes on its target fast, but climbs no harder than a good jump. `reach` is where the blow lands,
# measured between the two pilots' feet, and `windup` is the least time before it can.
const LUNGE := {
	"sword": {"speed": 29.0, "climb": 8.0, "time": .43, "reach": 1.7, "windup": 0.0},
	"melee": {"speed": 17.0, "climb": 5.0, "time": .32, "reach": 1.30, "windup": .085}}
# Damage of a precision round, wherever it lands. A shield takes the same from a headshot as from a body shot,
# but once it is down, one of these rounds to the head kills.
const PRECISION := {"br":8.0,"pistol":14.0}
# Takes a full shield and some health, so a precision headshot can finish the job. Two of them kill.
const SNIPER_BODY := 90.0
# Two blows kill, or one once the shield is down. From behind, one is always enough.
const MELEE_DAMAGE := 70
const MELEE_CLOSE := 2.5
const MELEE_RANGE := 4.2
const MELEE_REST := .70
const MELEE_SWING := .60
# How long a gun takes to come up before it can fire.
const DRAW_TIME := .25
const WALK := 3.0
const CROUCH_SPEED := 1.9
## Between a walk and a run. Anyone faster shows on motion trackers and has loud footsteps.
const QUIET_SPEED := 3.6
## Steps heard each second at a walk and at a full run. The legs turn over faster than this at both,
## which sounds like a sprint, so the sound keeps its own time.
const WALK_STEPS := 1.4
const RUN_STEPS := 2.1
const S_WALK := 1
const S_CROUCH := 2
const S_AIM := 4
const S_SHOOT := 8
## The jump key held down. Drivers brake or boost with it.
const S_BOOST := 16

const Shard = preload("res://shrines/crystal.gd")
const CloakShader = preload("res://shrines/cloak.gdshader")
var cloak_left := 0.0
var cloak_material: ShaderMaterial
var travel_revision := 0
var jet_time := 0.0
var jet_heading := Vector3.ZERO
## On the way from a man cannon to wherever it lands.
var cannon_flight := false
var cannon_heading := Vector2.ZERO
## The part of the flight's speed that came from steering.
var cannon_drift := Vector2.ZERO
## The vehicle this player is in, and which seat.
var ride: Node3D
var seat := -1
var peer_id := 1
var team := -1
var controls_enabled := true
var alive := true
var death_cause := ""
var ragdoll: Ragdoll
var ragdoll_clock := 0.0
var snapshot_peers := {}
var shield := 80.0
var health := 40.0
var grenades := 2
var stickies := 0
## The type picked with the switch key. It only counts while there is one left: see sticky_next().
var prefers_sticky := false
## How far along the next audible step is, from 0 to 1.
var step_clock := 0.0
var grenade_cooldown := 0.0
var grenade_serial := 0
## Serials that have gone off. They do not go off in the order they were thrown.
var detonated := {}
var active_grenades := {}
var tether := Repeater.new()
var hit_feedback := HitFeedback.new()
## What each life starts with, where a gun can be "random". Set by the match before the player enters the tree.
var loadout: Dictionary = Matches.STANDARD
var weapon := "br"
var inventory := ["br","pistol"]
## The gun a flag carrier goes back to once their hands are free.
var stowed := "br"
var ammo := {}
var reserve := {}
var reload_left := 0.0
# Time left bringing the gun down from a reload that was cut short.
var lower_left := 0.0
# The press that cut a reload short fires nothing, however long it is held.
var trigger_spent := false
var reload_voice: Node
var kick := 0.0
var targeted := false
var aiming := false
var kills := 0
# The true line of sight and fire. The view is drawn through feel.lens, which recoil shakes.
var camera := Camera3D.new()
## The zoom a tick ago, so that the lens can widen and narrow between ticks.
var last_fov := camera.fov
var feel := GunFeel.new()
var gamepad := Gamepad.new()
var had_controls := false
var rocket_shells: Array[Node3D] = []
var view_mount := Node3D.new()
var ammo_counter: Label3D
var support_hand: Node3D
var support_wrist: Node3D
var support_pose := Vector3.ZERO
var avatar := Soldier.new()
var body_shape := CollisionShape3D.new()
var capsule := CapsuleShape3D.new()
var world_mount: Node3D
var hud
var pitch := 0.0
var wish := Vector2.ZERO
var flags := 0
## How far down the pilot is, from 0 standing to 1 crouched. It moves at a steady rate; `lowered()` eases it.
var stance := 0.0
var net_stance := 0.0
## More down than up. This is what quiets footsteps.
var crouched := false
var air_tucked := false
var jump_queued := false
var cooldown := 0.0
# What was left of a gun's recovery when it was put away, so switching back and forth never fires it faster.
var gun_rest := {}
var swap_wanted := false
var fire_queued := false
var burst_left := 0
## Headshots in a row on one enemy who was at full shield and health for the first. Only the server counts them.
var perfect_victim := 0
var perfect_gun := ""
var perfect_hits := 0
var burst_clock := 0.0
var recovery := 0.0
var motion_push := Vector3.ZERO
var dash_target
var dash_left := 0.0
var dash_kind := "sword"
var dash_age := 0.0
var melee_rest := 0.0
var melee_wanted := 0.0
var net_clock := 0.0
var has_snapshot := false
var net_pos := Vector3.ZERO
var net_vel := Vector3.ZERO
var net_yaw := 0.0
var net_pitch := 0.0
var snapshot_age := 0.0
var rocket_list: Array[Dictionary] = []
var input_age := 0.0
var net_grounded := true
var net_aiming := false
var suit_color: Color

func local_player() -> bool:
	return multiplayer.get_unique_id() == peer_id

func _ready() -> void:
	add_to_group("arena_players")
	# Physics runs at 60 ticks a second. Drawn frames in between show the body on its way from one to the next.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
	collision_layer = 2
	# Layer 3 holds invisible walls: they stop players, while shots and grenades pass.
	# And layer 4 holds vehicles.
	collision_mask = 15
	floor_snap_length = .12
	capsule.radius = .34
	capsule.height = HEIGHT
	body_shape.shape = capsule
	body_shape.position.y = HEIGHT*.5
	add_child(body_shape)
	var tint := Color.from_hsv(fposmod(float(peer_id)*.618,1.0),.55,.66)
	if team>=0:
		tint = Color("#a24a32") if team==0 else Color("#56769a")
	suit_color = tint
	avatar.build(tint, local_player())
	avatar.landed.connect(_landed)
	add_child(avatar)
	avatar.probe = DisplayServer.get_name() != "headless"
	avatar.relaxes = true
	world_mount = avatar.weapon_mount
	avatar.visible = true
	add_child(camera)
	camera.position = Vector3(0, 1.69, -.20)
	camera.keep_aspect = Camera3D.KEEP_WIDTH
	camera.near = .025
	feel.name = "Feel"
	add_child(feel)
	if local_player():
		feel.setup(self)
		feel.mount.add_child(view_mount)
	else:
		camera.add_child(view_mount)
	view_mount.visible = local_player()
	add_child(tether)
	reset_loadout()
	if local_player():
		feel.lens.make_current()
		# Build the effects layer now, so its shaders are ready before the first shot.
		if DisplayServer.get_name() != "headless": GunFx.of(get_parent())
		var canvas := CanvasLayer.new()
		canvas.layer = 2
		add_child(canvas)
		hud = Hud.new()
		hud.actor = self
		canvas.add_child(hud)
		var shield_voice := ShieldVoice.new()
		shield_voice.name = "ShieldVoice"
		add_child(shield_voice)
	hit_feedback.name = "HitFeedback"
	add_child(hit_feedback)
	if multiplayer.is_server():
		multiplayer.peer_disconnected.connect(_forget_peer)
	else:
		_acknowledge_spawn.call_deferred()

func _acknowledge_spawn() -> void:
	if is_inside_tree() and multiplayer.has_multiplayer_peer():
		_ready_for_snapshots.rpc_id(1)

# Event RPCs may reference this actor or one of its visual children.
# A joining client can receive these only after it has created the actor.
func actor_event(event: Callable, arguments: Array) -> void:
	event.callv(arguments)
	for id in snapshot_peers:
		event.rpc_id.callv([id]+arguments)

func _forget_peer(id: int) -> void:
	snapshot_peers.erase(id)

@rpc("any_peer","call_remote","reliable")
func _ready_for_snapshots() -> void:
	if not multiplayer.is_server(): return
	var id := multiplayer.get_remote_sender_id()
	snapshot_peers[id] = true
	if ragdoll: _show_death.rpc_id(id,travel_revision,ragdoll.pose())

## `guns` are the ones the host drew for this life. Without them, random ones are drawn here.
func reset_loadout(guns := []) -> void:
	grenades = loadout.grenades
	stickies = loadout.stickies
	prefers_sticky = false
	grenade_cooldown = 0.0
	inventory = guns.duplicate() if not guns.is_empty() else Matches.draw(loadout.guns)
	# A carried flag is held like a weapon, but never has rounds.
	ammo["flag"] = 0
	reserve["flag"] = 0
	gun_rest.clear()
	for id in CAPACITY:
		ammo[id] = CAPACITY[id]
		reserve[id] = CAPACITY[id]*3
	equip(inventory[0])

func equip(id: String) -> void:
	tether.stop()
	if id == "flag" and weapon != "flag": stowed = weapon
	weapon = id
	reload_left = 0
	lower_left = 0
	trigger_spent = false
	swap_wanted = false
	fire_queued = false
	burst_left = 0
	for child in world_mount.get_children():
		child.queue_free()
	var world_model := Models.gun(id, false)
	world_mount.add_child(world_model)
	avatar.arm(world_model,id)
	if local_player():
		Models.set_cast_mode(world_model, GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY)
	if local_player():
		for child in view_mount.get_children():
			child.queue_free()
		var model := Models.gun(id, true, suit_color)
		if id == "flag": Models.flag_cloth(model,Color("#234f8a") if team == 0 else Color("#8a2c1c"))
		Models.set_cast_mode(model, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		view_mount.add_child(model)
		ammo_counter = model.find_child("Rounds",true,false)
		support_hand = model.get_node("SupportHand")
		support_wrist = support_hand.get_node_or_null("Wrist")
		feel.adopt(model)
	if cloak_left > 0: _cloak_meshes(true)

## Puts a gun in the hands, in place of the one being held.
func give_weapon(id: String) -> void:
	if not multiplayer.is_server() or not alive or not CAPACITY.has(id):
		return
	_hold(id,CAPACITY[id],CAPACITY[id]*3)

func _hold(id: String, rounds: int, stock: int) -> void:
	if not inventory.has(id): inventory[maxi(0,inventory.find(weapon))] = id
	ammo[id] = rounds
	reserve[id] = stock
	equip(id)
	_tell_slots()

## Snapshots only describe the gun in hand, so the owner hears about the other one here.
func _tell_slots() -> void:
	if peer_id > 0 and not local_player() and peer_id in multiplayer.get_peers(): _slots.rpc_id(peer_id,inventory,ammo,reserve)

@rpc("authority","call_remote","reliable")
func _slots(guns: Array, rounds: Dictionary, stock: Dictionary) -> void:
	inventory = guns.duplicate()
	ammo = rounds.duplicate()
	reserve = stock.duplicate()

## Guns found on the map, as opposed to the rifle and pistol everyone starts with.
static func special(id: String) -> bool:
	return CAPACITY.has(id) and id not in ["br","pistol"]

func rounds_left(id: String) -> int:
	return ammo[id]+reserve[id]

## The special guns this player would leave behind. Spent ones are gone; a sword never is,
## but nobody needs one off the ground when everyone spawns with it.
func droppable() -> Array:
	return inventory.filter(func(id): return special(id) and (not loadout.guns.has("sword") if id == "sword" else rounds_left(id) > 0))

## Takes a dropped gun with exactly the rounds left in it. Returns the rounds that would not fit, or -1 if none were taken.
func take_dropped(id: String, rounds: int) -> int:
	if inventory.has(id):
		var moved := mini(rounds,CAPACITY[id]*3-reserve[id])
		if moved <= 0: return -1
		reserve[id] += moved
		_tell_slots()
		return rounds-moved
	var loaded := mini(rounds,CAPACITY[id])
	_hold(id,loaded,rounds-loaded)
	return 0

func respawn_at(pos: Vector3, yaw: float) -> void:
	if not multiplayer.is_server():
		return
	if ride: ride.fleet.leave(self)
	_spawn.rpc(pos,yaw,travel_revision+1,Matches.draw(loadout.guns))

@rpc("authority","call_local","reliable")
func _spawn(pos: Vector3, yaw: float, revision := -1, guns := []) -> void:
	if revision >= 0:
		if revision < travel_revision: return
		travel_revision = revision
	set_cloak(0)
	_leave_seat()
	world_mount.visible = true
	jet_time = 0
	cannon_flight = false
	global_position = pos
	rotation.y = yaw
	pitch = 0
	hit_feedback.reset()
	feel.reset()
	avatar.reset_pose()
	velocity = Vector3.ZERO
	motion_push = Vector3.ZERO
	shield = 80
	health = 40
	perfect_hits = 0
	flags = 0
	wish = Vector2.ZERO
	cooldown = .4
	melee_rest = 0
	melee_wanted = 0
	dash_left = 0
	jump_queued = false
	air_tucked = false
	set_stance(0)
	alive = true
	death_cause = ""
	update_visibility()
	has_snapshot = false
	reset_loadout(guns)
	reset_physics_interpolation()

func update_visibility() -> void:
	if not alive: tether.stop()
	avatar.visible = alive
	view_mount.visible = alive and local_player()
	body_shape.set_deferred("disabled",not alive)
	if alive and ragdoll:
		ragdoll.hide()
		ragdoll.queue_free()
		ragdoll = null
		if local_player(): feel.lens.make_current()

func accepting_controls() -> bool:
	return alive and controls_enabled and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED

func _unhandled_input(event: InputEvent) -> void:
	if not local_player() or not accepting_controls():
		return
	if event is InputEventMouseMotion:
		var zoom_scale := .52 if aiming else 1.0
		rotation.y -= event.relative.x * float(ProjectSettings.get_setting("arena/sensitivity_x",5.0))*.00038*zoom_scale
		pitch = clampf(pitch-event.relative.y*float(ProjectSettings.get_setting("arena/sensitivity_y",5.0))*.00038*zoom_scale,-1.54,1.54)

## The view turns every drawn frame, with a stick or a mouse.
func _process(delta: float) -> void:
	if not local_player(): return
	if Gamepad.active and accepting_controls():
		var moving := Input.get_vector("move_left","move_right","move_forward","move_backward") != Vector2.ZERO
		gamepad.look(self,Gamepad.look_stick(),moving,delta)
	else: gamepad.release()
	if ride: _ride_view(delta)
	camera.rotation.x = pitch

const ACTIONS := ["jump","reload","swap_weapon","melee","fire","grenade","switch_grenade"]
## In a vehicle the crouch key moves on to another seat. Only someone with their hands free can do anything else.
const RIDE_ACTIONS := ["crouch","reload","swap_weapon","fire","grenade","switch_grenade"]

## Stands in for the keys and the mouse in tests, which have neither.
var autopilot := Callable()

func collect_input() -> void:
	wish = Vector2.ZERO
	flags = 0
	if autopilot.is_valid():
		autopilot.call()
		return
	# The button that closed a menu, or was held as a life began, is not also a jump or a blow.
	var fresh := accepting_controls() and not had_controls
	had_controls = accepting_controls()
	if had_controls:
		wish = Input.get_vector("move_left","move_right","move_forward","move_backward")
		if Input.is_action_pressed("walk"): flags |= S_WALK
		if Input.is_action_pressed("crouch"): flags |= S_CROUCH
		if Input.is_action_pressed("zoom"): flags |= S_AIM
		if Input.is_action_pressed("fire"): flags |= S_SHOOT
		if Input.is_action_pressed("jump"): flags |= S_BOOST
		for action in RIDE_ACTIONS if ride else ACTIONS:
			if not fresh and Input.is_action_just_pressed(action):
				if multiplayer.is_server():
					perform_action(action)
				else:
					action_request.rpc_id(1,action)
					if action=="jump" and not ride: jump_queued = true

@rpc("any_peer","call_remote","unreliable_ordered",1)
func input_state(movement: Vector2, buttons: int, yaw: float, tilt: float, revision := 0) -> void:
	if revision != travel_revision: return
	if not multiplayer.is_server() or multiplayer.get_remote_sender_id()!=peer_id or not alive:
		return
	if movement.is_finite() and is_finite(yaw) and is_finite(tilt):
		wish = movement.limit_length()
		flags = buttons & 31
		rotation.y = wrapf(yaw,-PI,PI)
		pitch = clampf(tilt,-1.54,1.54)
		input_age = 0

@rpc("any_peer","call_remote","reliable")
func action_request(action: String) -> void:
	if multiplayer.is_server() and multiplayer.get_remote_sender_id()==peer_id and alive:
		perform_action(action)

func perform_action(action: String) -> void:
	if ride:
		if action == "crouch": ride.fleet.shift(self)
		if action not in RIDE_ACTIONS or not hands_free(): return
	match action:
		"jump": jump_queued = true
		"grenade": throw_frag()
		"switch_grenade":
			if grenades > 0 and stickies > 0: prefers_sticky = not prefers_sticky
		"fire":
			if weapon=="flag":
				# Both hands are on the pole: all it can do is swing.
				melee_wanted = .22
			elif weapon in LOADS_SINGLY and reload_left>0:
				_cut_reload()
			elif lower_left>0:
				# A second press on the way down goes off as soon as the gun is ready.
				trigger_spent = false
				fire_queued = true
			elif weapon in SEMI_AUTO:
				# A press just before the gun has recovered still counts, so quick clicking loses no shots.
				if reload_left<=0 and cooldown<=INTERVAL[weapon]:
					fire_queued = true
					if cooldown<=0.000001: trigger()
			elif cooldown<=0.000001 and reload_left<=0:
				if weapon=="br":
					fire_queued = true
				elif weapon!="repeater":
					trigger()
		"reload": start_reload()
		"swap_weapon":
			# Remembered until the shot or swing under way is over, so one press is always enough.
			swap_wanted = weapon!="flag"
			_try_swap()
		"melee":
			# Remembered briefly, so a press just before the last blow has recovered still counts.
			melee_wanted = .22

## Only a burst, a lunge or a melee swing holds a switch up. A gun recovers from its last shot in its holster.
func _try_swap() -> void:
	if not swap_wanted or burst_left>0 or _swinging(): return
	gun_rest[weapon] = cooldown
	equip(inventory[1] if weapon==inventory[0] else inventory[0])
	cooldown = maxf(DRAW_TIME,gun_rest.get(weapon,0.0))

func _swinging() -> bool:
	return dash_left>0 or melee_rest>MELEE_REST-MELEE_SWING+.000001

## Lowers the gun with the rounds it has so far. An empty gun carries on, and so does one that is nearly down already.
func _cut_reload() -> void:
	if ammo[weapon]<=0 or (not _wants_rounds() and reload_left<=Moves.LOWER_TIME): return
	reload_left = 0
	lower_left = Moves.LOWER_TIME
	cooldown = maxf(cooldown,Moves.LOWER_TIME)
	trigger_spent = true
	actor_event(reload_sound,["close_rocket" if weapon=="rocket" else "",true])

func start_reload() -> void:
	if weapon!="sword" and reload_left<=0 and burst_left==0 and ammo[weapon]<CAPACITY.get(weapon,0) and reserve[weapon]>0:
		tether.stop()
		if weapon in SEMI_AUTO: fire_queued = false
		reload_left = Moves.duration(weapon)
		lower_left = 0
		trigger_spent = false
		# Most guns have one recording of the whole reload, timed to its length. The shotgun and
		# rocket launcher follow it with a sound for each further step.
		var cue := "reload_"+weapon
		actor_event(reload_sound,[cue if Sound.TAKES.has(cue) else "reload_open"])

@rpc("authority","call_local","reliable")
func reload_sound(cue: String, cut := false) -> void:
	# A round that never went in should not be heard going in.
	if cut and is_instance_valid(reload_voice): reload_voice.queue_free()
	reload_voice = Sound.play(self,eye(),cue,local_player())

func set_stance(amount: float) -> void:
	stance = amount
	crouched = stance > .5
	var h := lerpf(HEIGHT,CROUCH_HEIGHT,lowered())
	capsule.height = h
	body_shape.position.y = h*.5
	camera.position.y = h-.21

## The part of the way down the body is, with a soft start and stop.
func lowered() -> float:
	return smoothstep(0.0,1.0,stance)

## Moves one step toward crouching or standing. Letting go or pressing again partway turns around from there.
func try_stance(low: bool, delta: float) -> void:
	var tall := capsule.height
	if not low and stance > 0:
		# Until landing keep the feet tucked. Standing in midair could repeatedly
		# introduce artificial height, and dropping the feet could clip a ledge.
		if air_tucked and not is_on_floor(): return
		# Only rise where there is room to stand up fully, and sink again if a roof comes over on the way up.
		if test_move(global_transform,Vector3.UP*(HEIGHT-tall)):
			if not is_on_floor(): return
			low = true
	var next := move_toward(stance,float(low),delta/CROUCH_TIME)
	if next == stance: return
	set_stance(next)
	if low and not is_on_floor():
		# In the air the head stays put and the feet come up.
		move_and_collide(Vector3.UP*(tall-capsule.height))
		air_tucked = true

func simulate(delta: float) -> void:
	if cannon_flight:
		_fly(delta)
		return
	if jet_time > 0:
		jet_time = maxf(0,jet_time-delta)
		var drift := jet_heading * (4.0 if jet_time < .73 else 0.0)
		velocity = Vector3(drift.x,velocity.y-LIFT_GRAVITY*delta,drift.z)
		move_and_slide()
		if is_on_floor(): jet_time = 0
		return
	if is_on_floor():
		air_tucked = false
	try_stance((flags & S_CROUCH)!=0,delta)
	var speed := RUN
	if flags & S_WALK: speed = WALK
	if is_on_floor(): speed = lerpf(speed,CROUCH_SPEED,lowered())
	var desired := global_basis*Vector3(wish.x,0,wish.y)*speed
	var accel := 28.0 if is_on_floor() else 7.0
	if wish.is_zero_approx():
		accel = 40.0 if is_on_floor() else 0.0
	var planar := Vector2(velocity.x-motion_push.x,velocity.z-motion_push.z).move_toward(Vector2(desired.x,desired.z),accel*delta)
	motion_push = motion_push.move_toward(Vector3.ZERO,delta*13.0)
	velocity.x = planar.x+motion_push.x
	velocity.z = planar.y+motion_push.z
	if jump_queued and is_on_floor():
		# Jumping in the same instant as a blast must not lose what it gave, nor climb any faster than jumping just before.
		var rising := maxf(velocity.y,0)
		velocity.y = maxf(rising,minf(rising+JUMP_SPEED,BLAST_CLIMB))
	elif not is_on_floor():
		velocity.y -= GRAVITY*delta
	jump_queued = false
	if dash_left>0: _lunge(delta)
	move_and_slide()

## Hands off, the arc ends on its mark. The movement keys bend it sideways or cut it short, gently on the way up and
## firmly on the way down. Aiming, shooting, throwing and hitting all work. A blast pushes the pilot off course.
func _fly(delta: float) -> void:
	jump_queued = false
	motion_push = Vector3.ZERO
	velocity.y -= GRAVITY*delta
	_steer(delta)
	if dash_left > 0:
		# A blow lands on anyone within reach, but nobody lunges off the arc.
		var course := velocity
		_lunge(delta)
		velocity = course
	move_and_slide()
	if get_slide_collision_count() == 0: return
	cannon_flight = false
	if not is_on_floor():
		# Hitting something takes the speed off, which leaves a normal fall with normal control.
		var rest := Vector2(velocity.x,velocity.z).limit_length(RUN)
		velocity = Vector3(rest.x,velocity.y,rest.y)
	else:
		# Boots grip on landing: sliding on at flight speed would run off the far edge. Whoever is already
		# holding a direction sets off that way at once.
		var planar := Vector2(velocity.x,velocity.z).limit_length(RUN)
		if not wish.is_zero_approx():
			var onward := global_basis*Vector3(wish.x,0,wish.y)*planar.length()
			planar = Vector2(onward.x,onward.z)
		velocity = Vector3(planar.x,0,planar.y)

func _steer(delta: float) -> void:
	# As with any jump, letting go keeps the speed there is.
	if wish.is_zero_approx(): return
	var falling := clampf(-velocity.y/8.0,0,1)
	var push := global_basis*Vector3(wish.x,0,wish.y)
	var aim := Vector2(push.x,push.z)*lerpf(FLIGHT_STEER.x,FLIGHT_STEER.y,falling)
	aim -= cannon_heading*maxf(0,aim.dot(cannon_heading)-FLIGHT_FORWARD)
	var next := cannon_drift.move_toward(aim,lerpf(FLIGHT_GRIP.x,FLIGHT_GRIP.y,falling)*delta)
	velocity += Vector3(next.x-cannon_drift.x,0,next.y-cannon_drift.y)
	cannon_drift = next

## Swings right away, even while a gun is recovering from a shot: a burst and then a blow is the classic finish.
func _melee() -> void:
	melee_wanted = 0
	melee_rest = MELEE_REST
	cooldown = maxf(cooldown,MELEE_SWING)
	tether.stop()
	set_cloak(0)
	reload_left = 0
	fire_queued = false
	burst_left = 0
	var target = aimed_enemy(MELEE_CLOSE,.72)
	if target == null: target = aimed_enemy(MELEE_RANGE,.93)
	actor_event(effect,["melee",eye(),eye()-camera.global_basis.z*.9])
	if target != null: actor_event(begin_lunge,[target.peer_id,"melee"])

## The pilot's own machine runs the lunge too, so it feels immediate. Only the server's blow counts.
@rpc("authority","call_local","reliable")
func begin_lunge(target_id: int, kind: String) -> void:
	if not multiplayer.is_server() and not local_player(): return
	for actor in get_tree().get_nodes_in_group("arena_players"):
		if actor.peer_id == target_id:
			dash_target = actor
			dash_kind = kind
			dash_left = LUNGE[kind].time
			dash_age = 0

func _land_blow() -> void:
	if not multiplayer.is_server(): return
	if dash_kind == "sword":
		dash_target.hurt(120,peer_id,"sword",global_position)
		feedback(not dash_target.alive)
		return
	var away: Vector3 = (dash_target.global_position-global_position)*Vector3(1,0,1)
	away = away.normalized() if away.length() > .05 else -global_basis.z
	var behind: bool = (-dash_target.global_basis.z).dot(away) > .52
	var point: Vector3 = dash_target.global_position+Vector3.UP*dash_target.capsule.height*.68-away*.30
	dash_target.hurt(120 if behind else MELEE_DAMAGE,peer_id,"melee",global_position)
	if dash_target.alive: dash_target.apply_impulse(away*3.6)
	feedback(not dash_target.alive)
	actor_event(effect,["smack",point,away])

func _lunge(delta: float) -> void:
	var way: Dictionary = LUNGE[dash_kind]
	dash_left -= delta
	dash_age += delta
	var live: bool = is_instance_valid(dash_target) and dash_target.alive
	if live:
		var toward: Vector3 = dash_target.global_position-global_position
		var flat := Vector2(toward.x,toward.z).length()
		# Someone directly overhead is within reach too; capsules keep their feet further apart than that.
		var close: bool = toward.length()<way.reach or (flat<1.1 and absf(toward.y)<2.5 and _open_line(dash_target))
		# A swing that got nearly there still connects as it runs out.
		if dash_left<=0 and toward.length()<way.reach+.8 and _open_line(dash_target): close = true
		if close and dash_age>=way.windup:
			dash_left = 0
			_land_blow()
		elif close:
			velocity = Vector3(0,velocity.y,0)
		else:
			velocity = toward.normalized()*way.speed
			velocity.y = clampf(velocity.y,-way.speed,way.climb)
	if not live or dash_left<=0:
		# Air has no drag, so a lunge that kept its speed would sail right out of the map.
		dash_left = 0
		var planar := Vector2(velocity.x,velocity.z).limit_length(RUN*.6)
		velocity = Vector3(planar.x,minf(velocity.y,0.0),planar.y)

func _open_line(other: Node3D) -> bool:
	var hit := ray(eye(),other.chest(),[get_rid()])
	return hit.is_empty() or hit.collider == other

## Someone else's soldier on a client, which only follows the server's snapshots.
func _replica() -> bool:
	return not multiplayer.is_server() and not local_player()

func motion() -> Vector3:
	return net_vel if _replica() else velocity

## Moving fast enough to show on a motion tracker. Walking, crouching and standing still are not; a jump or a fall is.
func noticeable() -> bool:
	var speed := motion()
	return alive and (Vector2(speed.x,speed.z).length() > QUIET_SPEED or absf(speed.y) > QUIET_SPEED)

## How much quieter than a run this step is, in decibels. Crouched steps make no sound at all.
func step_trim() -> float:
	if crouched: return -INF
	return 0.0 if noticeable() else -11.0

# Every machine hears steps from the soldiers it animates, so none of this is sent over the network.
func _step_tick(delta: float, grounded: bool) -> void:
	if ride: return
	var speed := Vector2(motion().x,motion().z).length()
	if speed < .5:
		# The first step comes soon after setting off.
		step_clock = .5
		return
	if not grounded: return
	step_clock += delta*clampf(remap(speed,WALK,RUN,WALK_STEPS,RUN_STEPS),1.0,RUN_STEPS)
	if step_clock < 1.0: return
	step_clock -= 1.0
	var trim := step_trim()
	if trim > -INF: _boots("step",trim)

func _landed() -> void:
	# A landing takes the place of the step that comes with it.
	step_clock = 0.0
	_boots("land",0.0)

func _boots(id: String, trim: float) -> void:
	# Your own boots stay well under everyone else's.
	Sound.play(self,global_position,id,local_player(),trim-(12.0 if local_player() else 0.0))

func _physics_process(delta: float) -> void:
	var server := multiplayer.is_server()
	if cloak_left > 0:
		set_cloak(maxf(0,cloak_left-delta))
	grenade_cooldown = maxf(0,grenade_cooldown-delta)
	for serial in active_grenades.keys():
		var frag: Frag = active_grenades[serial]
		var stuck_before := frag.armed
		frag.advance(delta)
		if server and frag.armed and not stuck_before and enemy(frag.host): feedback()
		if server and frag.fuse <= 0:
			var point := frag.global_position
			var victim := frag.host
			actor_event(_finish_frag,[serial,point,frag.sticky,frag.facing if frag.resting else Vector3.ZERO])
			detonate_frag(point,"sticky_grenade" if frag.sticky else "frag_grenade",victim)
	if local_player():
		collect_input()
	aiming = (flags & S_AIM)!=0 and weapon not in ["sword","flag"] and alive and hands_free()
	camera.rotation.x = pitch
	if server:
		input_age += delta
		if peer_id > 0 and not local_player() and input_age>.4:
			wish = Vector2.ZERO
			flags = 0
		if alive:
			if ride: _ride_tick()
			else: simulate(delta)
			weapons_tick(delta)
			if global_position.y < -15: hurt(500,peer_id,"fall")
		rockets_tick(delta)
	elif alive and ride:
		snapshot_age += delta
		if not local_player():
			rotation.y = lerp_angle(rotation.y,net_yaw,minf(1,delta*24))
			pitch = net_pitch
		_ride_tick()
	elif alive and local_player():
		simulate(delta)
		if has_snapshot:
			snapshot_age += delta
			var error := net_pos+net_vel*minf(snapshot_age+.025,.1)-global_position
			if error.length()>4:
				global_position = net_pos
				reset_physics_interpolation()
			else:
				var correction := error*minf(1,delta*8)
				move_and_collide(correction)
	elif alive and has_snapshot:
		snapshot_age += delta
		global_position = global_position.lerp(net_pos+net_vel*minf(snapshot_age,.07),minf(1,delta*22))
		rotation.y = lerp_angle(rotation.y,net_yaw,minf(1,delta*24))
		pitch = net_pitch
		# Snapshots are further apart than frames, so move between them at the same rate as the server.
		if stance != net_stance: set_stance(move_toward(stance,net_stance,delta/CROUCH_TIME))
	if not server and tether.active:
		if snapshot_age > .25 or (local_player() and (not controls_enabled or (flags & S_SHOOT)==0)):
			tether.stop()
		elif local_player():
			# Follow the local crosshair between authoritative snapshots.
			tether.aim(tether.contact())
	net_clock += delta
	if net_clock>=.05:
		net_clock = fmod(net_clock,.05)
		if server:
			var frags := frag_states()
			for id in snapshot_peers:
				snapshot.rpc_id(id,global_position,velocity,rotation.y,pitch,stance,alive,shield,health,weapon,ammo[weapon],reserve[weapon],reload_left,grenades,stickies,prefers_sticky,frags,is_on_floor(),aiming,cloak_left,travel_revision,tether.target_id,tether.hit_offset,tether.active)
		elif local_player():
			input_state.rpc_id(1,wish,flags,rotation.y,pitch,travel_revision)
	if alive:
		var replica := _replica()
		if ride: _ride_pose(delta)
		if weapon=="rocket" and reload_left>0: avatar.reload_tube = clampi(ammo.rocket-int(reload_left<=Moves.ROCKET_SEATED),0,1)
		var grounded := net_grounded if replica else is_on_floor()
		if not ride: avatar.pose(delta,global_basis.inverse()*motion(),grounded,
			lowered(),net_aiming if replica else aiming,pitch,weapon,reload_left)
		_step_tick(delta,grounded)
	elif server and ragdoll and not snapshot_peers.is_empty():
		ragdoll_clock += delta
		if ragdoll_clock >= .085:
			ragdoll_clock = 0.0
			var pose := ragdoll.pose()
			for id in snapshot_peers:
				_ragdoll_pose.rpc_id(id,travel_revision,pose)
	if local_player() and alive:
		var from: Vector3 = eye() if hands_free() else ride.pivot(seat,ride.global_transform)
		var sight_hit := ray(from,from-camera.global_basis.z*camera.far,own_bodies())
		targeted = not sight_hit.is_empty() and (sight_hit.collider.hostile(self) if sight_hit.collider.is_in_group("vehicles") else enemy(sight_hit.collider) and sight_hit.collider.cloak_left <= 0)
		view_tick(delta)

@rpc("authority","call_remote","unreliable_ordered",2)
func snapshot(p: Vector3, v: Vector3, yaw: float, tilt: float, low: float, live: bool, s: float, h: float, gun_id: String, rounds: int, stock: int, loading: float, frags: int, sticky_count: int, sticky_picked: bool, projectiles: Dictionary, grounded := true, ads := false, cloak := 0.0, revision := 0, linked_id := 0, contact_offset := Vector3.ZERO, beam_active := false) -> void:
	if revision < travel_revision: return
	if revision > travel_revision:
		has_snapshot = false
		motion_push = Vector3.ZERO
		dash_left = 0
		jet_time = 0
		cannon_flight = false
		travel_revision = revision
	net_stance = low
	if not has_snapshot or alive!=live:
		if not local_player(): set_stance(low)
		global_position = p
		velocity = v
		if not has_snapshot: rotation.y = yaw
		reset_physics_interpolation()
	net_pos = p
	net_vel = v
	net_yaw = yaw
	net_pitch = tilt
	set_cloak(cloak)
	net_grounded = grounded
	net_aiming = ads
	snapshot_age = 0
	has_snapshot = true
	if alive!=live:
		alive = live
		update_visibility()
	shield = s
	health = h
	if weapon!=gun_id: equip(gun_id)
	ammo[weapon] = rounds
	reserve[weapon] = stock
	reload_left = loading
	if beam_active and weapon=="repeater" and alive and reload_left<=0 and (not local_player() or (flags & S_SHOOT)!=0):
		tether.set_link(linked_id,contact_offset)
	else:
		tether.stop()
	grenades = frags
	stickies = sticky_count
	prefers_sticky = sticky_picked
	for serial in projectiles:
		if detonated.has(serial):
			continue
		var state: Array = projectiles[serial]
		var wearer := _body_named(state[5])
		var unseen := not active_grenades.has(serial)
		var frag := get_or_create_frag(serial,state[4])
		frag.synchronize(state[0],state[1],state[2],state[3],wearer,state[6],state[7])
		if unseen: frag.reset_physics_interpolation()

func magnification() -> float:
	return 4.0 if weapon=="sniper" else (2.0 if weapon=="br" else 1.35)

func view_tick(delta: float) -> void:
	var base := clampf(float(ProjectSettings.get_setting("arena/fov",100.0)),60,140)
	var fov := rad_to_deg(2.0*atan(tan(deg_to_rad(base)*.5)/(magnification() if aiming else 1.0)))
	last_fov = camera.fov
	camera.fov = lerpf(camera.fov,fov,minf(1,delta*16))
	view_mount.visible = hands_free() and not (aiming and weapon in ["br","sniper"])
	Look.shade_view(eye(),get_world_3d().direct_space_state,delta)
	if ammo_counter:
		ammo_counter.text = "%02d" % ammo[weapon]
	# Wider blooms close faster, so every reticle settles in step with its gun.
	kick = move_toward(kick*exp(-delta*7.0),0,delta*.08)
	var moving := Vector2(velocity.x,velocity.z).length() if is_on_floor() else 0.0
	# The hands never move the line of fire: all of this hangs below the camera that aims the shots.
	var twist := Vector3(0,0.0 if aiming else .075,0)
	var offset := Vector3(.185,-.165,-.54)
	if aiming:
		offset = Vector3(0,-.123,-.32) if weapon in ["sniper","br"] else Vector3(0,-.155,-.35)
	elif weapon=="sword":
		offset = Vector3(.24,-.16,-.45)
	elif weapon=="flag":
		offset = Vector3(.235,-.125,-.46)
	elif weapon=="sniper":
		offset = Vector3(.215,-.185,-.54)
		twist.y = .125
	offset.y -= .045*avatar.throw_weight
	var handling := {}
	if avatar.reload_clock > 0:
		handling = avatar.reload_handling(weapon)
		var length := Moves.duration(weapon)
		var up := smoothstep(0.0,.20,avatar.reload_clock)*avatar.reload_raised
		if weapon != "shotgun": up *= 1.0-smoothstep(length-(Moves.ROCKET_CLOSE if weapon == "rocket" else .30),length,avatar.reload_clock)
		# Bring the gun up into view so the hands can be seen working.
		offset += (Vector3(-.03,.035,-.10) if weapon == "pistol" else Vector3(-.08,-.02,-.27) if weapon == "rocket" else Vector3(-.06,.075,-.17))*up
		offset += Basis.from_euler(handling.turn)*(handling.move as Vector3)
		twist += handling.turn
	if avatar.draw > 0:
		var low: float = avatar.draw*avatar.draw
		offset += Vector3(.02,-.30,.06)*low
		twist += Vector3(-.75,.25,.35)*low
	if avatar.action_time > 0 and avatar.action != "frag":
		var u: float = avatar.swing()
		if weapon == "sword":
			twist += Moves.track([[0.0,Vector3(.45,-.60,-.55)],[.30,Vector3(-.15,.85,.75)],[.50,Vector3(-.18,.95,.80)],[1.0,Vector3.ZERO]],u)
			offset += Moves.track([[0.0,Vector3(.05,.10,.02)],[.30,Vector3(-.16,.02,-.16)],[.50,Vector3(-.20,-.02,-.10)],[1.0,Vector3.ZERO]],u)
		else:
			# Haul the gun back, then drive its butt through the middle of the view.
			twist += Moves.track([[0.0,Vector3.ZERO],[.13,Vector3(.10,-.42,-.38)],[.30,Vector3(.34,1.42,.62)],[.46,Vector3(.28,1.30,.56)],[.70,Vector3(-.10,.30,.10)],[1.0,Vector3.ZERO]],u)
			offset += Moves.track([[0.0,Vector3.ZERO],[.13,Vector3(.07,.015,.12)],[.30,Vector3(-.19,.075,-.30)],[.46,Vector3(-.20,.055,-.24)],[.70,Vector3(-.02,-.07,.03)],[1.0,Vector3.ZERO]],u)
	# Weight: the gun trails the view, leans with changes of direction and dips on landing.
	var loose := .22 if aiming else 1.0
	twist += Vector3(avatar.sway[0])*loose*.9
	twist.z -= avatar.lean[0].x*.05*loose
	offset += Vector3(-avatar.lean[0].x*.010,avatar.bounce[0]*.16,avatar.lean[0].z*.014)*loose
	offset.y += sin(avatar.breath)*.0014*loose
	if support_hand:
		support_hand.visible = weapon not in ["pistol","sword","flag"] or avatar.throw_weight > 0 or not handling.is_empty()
		support_hand.position = Vector3.ZERO
		support_hand.rotation = Vector3.ZERO
		if avatar.throw_weight > 0:
			# From beside the helmet, over the top, down across the view and back up to the gun.
			var u: float = 1.0-avatar.throw_weight
			support_hand.position = Moves.track([[0.0,Vector3(-.20,.20,.28)],[.07,Vector3(-.18,.27,.26)],[.26,Vector3(-.02,.12,-.06)],[.44,Vector3(.02,-.12,-.05)],[.62,Vector3(-.08,-.26,.02)],[1.0,Vector3.ZERO]],u)
			support_hand.rotation = Moves.track([[0.0,Vector3(.85,0,.1)],[.26,Vector3(.10,.10,0)],[.44,Vector3(-.12,.15,-.1)],[.62,Vector3(0,0,0)],[1.0,Vector3.ZERO]],u)
		if not handling.is_empty():
			var rest: Vector3 = Moves.SUPPORT.get(weapon,Moves.SUPPORT.br)
			var target: Vector3 = handling.hand
			# Drop the elbow as the hand reaches up or back. Keep the wrist
			# aligned to the magazine independently of this first-person tilt.
			var free := smoothstep(0.0,.10,target.distance_to(rest))
			if weapon == "rocket": target.z = minf(target.z,Moves.FEED.rocket.z+Moves.HOLD.z+.05)
			var hang := .95 if weapon == "rocket" else .35
			var lowered := Basis.from_euler(handling.turn).inverse()*Basis(Vector3.RIGHT,hang)
			support_hand.basis = Basis.IDENTITY.slerp(lowered,free)
			support_hand.position = target-support_hand.basis*rest
		if support_wrist:
			support_wrist.basis = Basis.IDENTITY if handling.is_empty() else support_hand.basis.inverse()*handling.wrist
		if avatar.draw > 0: support_hand.position += Vector3(-.08,-.10,.12)*avatar.draw*avatar.draw
		support_pose = support_hand.position
	if not aiming:
		offset.x += cos(avatar.phase)*.0013*moving
		offset.y += sin(avatar.phase*2)*.0010*moving
		twist.z += sin(avatar.phase)*.0022*moving
		# Keep the weapon framed near the lower corner across player FOVs.
		offset.x *= tan(deg_to_rad(base)*.5)
		offset.y *= tan(deg_to_rad(base)*.5)
	var quick := 1.0-exp(-delta*26.0)
	view_mount.position = view_mount.position.lerp(offset,quick) if view_mount.position != Vector3.ZERO else offset
	view_mount.rotation = view_mount.rotation.lerp(twist,quick)

func eye() -> Vector3:
	return camera.global_position

## Where the eye is drawn this frame. It glides between ticks, while the direction follows the mouse at once.
func sight() -> Transform3D:
	return Transform3D(camera.global_basis,camera.get_global_transform_interpolated().origin)

func ray(start: Vector3, end: Vector3, ignored: Array[RID]) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(start,end,11,ignored)
	return get_world_3d().direct_space_state.intersect_ray(query)

## The nearest enemy head on a shot's path, unless `impact` shows something else was in the way first.
## The body capsule alone is not enough: from below a shot enters it at the chest, and a leaning head pokes out of it.
func head_in_line(start: Vector3, end: Vector3, impact: Dictionary) -> Dictionary:
	var found := {}
	var best := INF
	for actor in get_tree().get_nodes_in_group("arena_players"):
		if not enemy(actor): continue
		var limit := INF
		if not impact.is_empty() and impact.collider != actor: limit = start.distance_to(impact.position)
		var center: Vector3 = actor.avatar.head.global_transform*HEAD_CENTER
		var touch := Geometry3D.segment_intersects_sphere(start,end,center,HEAD_RADIUS)
		if touch.is_empty(): continue
		var distance := start.distance_to(touch[0])
		if distance >= minf(best,limit): continue
		best = distance
		found = {"position": touch[0],"normal": touch[1],"collider": actor}
	return found

func enemy(actor) -> bool:
	return actor != null and actor != self and actor.is_in_group("arena_players") and actor.alive and (team<0 or team!=actor.team)

func aimed_enemy(distance: float, min_dot: float):
	var best
	var best_dot := min_dot
	for actor in get_tree().get_nodes_in_group("arena_players"):
		if not enemy(actor) or actor.cloak_left > 0: continue
		var center: Vector3 = actor.chest()
		var direction := center-eye()
		var length := direction.length()
		if length>distance or length<.01: continue
		var dot := (-camera.global_basis.z).dot(direction/length)
		if dot<=best_dot: continue
		var hit := ray(eye(),center,own_bodies())
		if hit.get("collider") == actor:
			best = actor
			best_dot = dot
	return best

func _reload_tick(delta: float) -> void:
	if weapon=="rocket":
		_rocket_reload_tick(delta)
		return
	reload_left -= delta
	# Carry any fractional tick into the next shell.
	while reload_left<=0.000001:
		_load_rounds(1 if weapon=="shotgun" else CAPACITY[weapon])
		if weapon=="shotgun": actor_event(reload_sound,["load_shell"])
		elif not Sound.TAKES.has("reload_"+weapon): actor_event(reload_sound,["reload_close"])
		if weapon!="shotgun" or not _wants_rounds():
			reload_left = 0
			return
		reload_left += Moves.SHELL_TIME

## A rocket counts once it is seated, a little before the hand comes away. Then the next goes in, or the launcher comes down.
func _rocket_reload_tick(delta: float) -> void:
	var before := reload_left
	reload_left -= delta
	while true:
		if before>Moves.ROCKET_SEATED and reload_left<=Moves.ROCKET_SEATED:
			_load_rounds(1)
		if before<=Moves.ROCKET_CLOSE or reload_left>Moves.ROCKET_CLOSE: break
		if not _wants_rounds():
			actor_event(reload_sound,["close_rocket"])
			break
		before = Moves.ROCKET_CLOSE+Moves.ROCKET_TIME
		reload_left += Moves.ROCKET_TIME
		actor_event(reload_sound,["load_rocket"])
	reload_left = maxf(0,reload_left)

func _wants_rounds() -> bool:
	return ammo[weapon]<CAPACITY[weapon] and reserve[weapon]>0

func _load_rounds(most: int) -> void:
	var count := mini(most,mini(CAPACITY[weapon]-ammo[weapon],reserve[weapon]))
	reserve[weapon] -= count
	ammo[weapon] += count

func weapons_tick(delta: float) -> void:
	recovery = maxf(0,recovery-delta)
	if recovery<=0:
		# Both take 4 s from empty, so they are full together.
		if shield<80: shield = minf(80,shield+delta*20)
		if health<40: health = minf(40,health+delta*10)
	cooldown = maxf(0,cooldown-delta)
	for id in gun_rest: gun_rest[id] = maxf(0,gun_rest[id]-delta)
	melee_rest = maxf(0,melee_rest-delta)
	melee_wanted = maxf(0,melee_wanted-delta)
	if melee_wanted>0 and melee_rest<=0 and dash_left<=0 and not (weapon=="sword" and cooldown>0): _melee()
	if reload_left>0:
		_reload_tick(delta)
	lower_left = maxf(0,lower_left-delta)
	# Waits for the gun to be down, since a remote player's button can be reported a moment after the press.
	if lower_left<=0 and (flags & S_SHOOT)==0: trigger_spent = false
	if burst_left>0:
		burst_clock -= delta
		if burst_clock<=0.000001:
			burst_left -= 1
			burst_clock += BR_SHOT_INTERVAL
			fire_round()
			if burst_left == 0: cooldown = BR_RECOVERY
	_try_swap()
	var firing := (flags & S_SHOOT)!=0 and hands_free()
	if weapon=="repeater":
		if firing and controls_enabled and reload_left<=0:
			trigger()
		else:
			tether.stop()
	elif ((firing and weapon not in SEMI_AUTO and not trigger_spent) or fire_queued) and cooldown<=0.000001 and reload_left<=0:
		trigger()
	# Checked every tick, not just on the shot, so an empty gun also reloads after a switch, a blow or an ammo pickup.
	if weapon in AUTO_RELOAD and ammo[weapon]<=0 and not _swinging(): start_reload()

func trigger() -> void:
	fire_queued = false
	if weapon=="flag": return
	if weapon=="repeater":
		_repeater_tick()
		return
	if weapon=="shotgun" and ammo.shotgun<=0:
		start_reload()
		return
	cooldown = INTERVAL[weapon]
	if weapon=="sword":
		set_cloak(0)
		var target = aimed_enemy(10,.94)
		actor_event(effect,["sword",eye(),eye()-camera.global_basis.z])
		if target!=null: actor_event(begin_lunge,[target.peer_id,"sword"])
		return
	if ammo[weapon]<=0:
		start_reload()
		return
	if weapon=="br":
		burst_left = mini(ammo[weapon],3)-1
		burst_clock = BR_SHOT_INTERVAL
		if burst_left == 0: cooldown = BR_RECOVERY
	fire_round()

func _repeater_tick() -> void:
	if ammo[weapon]<=0:
		tether.stop()
		start_reload()
		return
	if cooldown>0 and not tether.active: return
	var target = tether.aim(tether.contact())
	if cooldown>0: return
	set_cloak(0)
	ammo[weapon] -= 1
	cooldown = INTERVAL[weapon]
	var touched := tether.contact() if target == null else {}
	if touched.has("collider") and touched.collider.is_in_group("vehicles"):
		if touched.collider.hurt(touched.collider.fleet.DENT.repeater,peer_id,"repeater",eye()): feedback()
	if target:
		target.hurt(17 if target.shield>0 else 11,peer_id,"repeater",eye())
		feedback(not target.alive)
	if ammo[weapon]<=0: tether.stop()

func fire_round() -> void:
	set_cloak(0)
	ammo[weapon] -= 1
	var start := eye()
	var forward := -camera.global_basis.z
	if weapon == "crystal":
		var target = aimed_enemy(28,.94)
		actor_event(_crystal,[start,forward,target.peer_id if target else 0])
		return
	if weapon=="rocket":
		rocket_list.append({"p":start,"v":forward*26,"life":3.5})
		actor_event(effect,["rocket",start,forward])
		return
	var hit_any := false
	var killed := false
	# Every projectile's real end point is sent, so the spread players see is the spread that hit.
	var ends := PackedVector3Array()
	var normals := PackedVector3Array()
	var kinds := PackedByteArray()
	var pellets := 10 if weapon=="shotgun" else 1
	for i in pellets:
		var direction := forward
		if i>0:
			var angle := i*2.399963
			var radius := sqrt(float(i)/9.0)*.085
			direction = (forward+camera.global_basis.x*cos(angle)*radius+camera.global_basis.y*sin(angle)*radius).normalized()
		var reach: float = {"shotgun": 28.0,"sniper": 280.0}.get(weapon,128.0)
		var impact := ray(start,start+direction*reach,own_bodies())
		var skull := head_in_line(start,start+direction*reach,impact) if weapon=="sniper" else {}
		if not skull.is_empty(): impact = skull
		ends.append(impact.get("position",start+direction*reach))
		normals.append(impact.get("normal",Vector3.ZERO))
		kinds.append(surface_of(impact))
		if not impact.is_empty() and impact.collider.is_in_group("vehicles"):
			var dent: float = impact.collider.fleet.DENT.get(weapon,5.0)
			if impact.collider.hurt(dent,peer_id,weapon,start): hit_any = true
		if impact.is_empty() or not enemy(impact.collider):
			perfect_hits = 0
			continue
		var victim = impact.collider
		var head: bool = not skull.is_empty() or impact.position.y-victim.global_position.y>victim.capsule.height*.80
		var damage: float
		match weapon:
			"smg": damage = 10 if head else 7
			"br","pistol": damage = victim.health if head and victim.shield<=0 else PRECISION[weapon]
			"sniper": damage = maxf(125,victim.shield+victim.health) if head else SNIPER_BODY
			_: damage = 12.5*clampf(remap(start.distance_to(impact.position),SHOTGUN_CLOSE,SHOTGUN_FAR,1.0,SHOTGUN_FAINT),SHOTGUN_FAINT,1.0)
		_count_perfect(victim,head)
		victim.hurt(damage,peer_id,weapon,start)
		hit_any = true
		if not victim.alive: killed = true
	actor_event(shot,[weapon,start,ends,normals,kinds])
	if hit_any: feedback(killed)

## Call it before applying damage. A miss, a body shot, another target or another gun ends the run.
func _count_perfect(victim: Node, head: bool) -> void:
	if not head or not PRECISION.has(weapon):
		perfect_hits = 0
	elif victim.shield>=80 and victim.health>=40:
		perfect_victim = victim.peer_id
		perfect_gun = weapon
		perfect_hits = 1
	elif perfect_hits>0 and victim.peer_id==perfect_victim and weapon==perfect_gun:
		perfect_hits += 1
	else:
		perfect_hits = 0

## Whether the kill just made took the fewest shots it could: enough to drop a full shield, and one more. Help from anyone else leaves the count short.
func perfect_kill(victim_id: int, cause: String) -> bool:
	return perfect_hits>0 and victim_id==perfect_victim and cause==perfect_gun and perfect_hits==ceili(80.0/PRECISION[cause])+1

## What a ray struck, for choosing the impact effect. Call it before applying damage.
func surface_of(hit: Dictionary) -> int:
	if hit.is_empty(): return GunFx.MISS
	# Sparks, but no hole that would hang in the air once it drives on.
	if hit.collider.is_in_group("vehicles"): return GunFx.ARMOR
	if not hit.collider.is_in_group("arena_players"): return GunFx.WORLD
	return GunFx.SHIELD if hit.collider.shield > 0 else GunFx.ARMOR

## Whether the next throw is a sticky. When one type runs out the other takes over.
func sticky_next() -> bool:
	return stickies > 0 and (prefers_sticky or grenades <= 0)

func grenades_full(kind: String) -> bool:
	match kind:
		"frags": return grenades >= GRENADE_LIMIT
		"stickies": return stickies >= GRENADE_LIMIT
	return false

## Throws whichever grenade is up next.
func throw_frag() -> void:
	if not multiplayer.is_server() or not alive or not controls_enabled or grenades+stickies <= 0 or grenade_cooldown > 0:
		return
	set_cloak(0)
	var sticky := sticky_next()
	if sticky: stickies -= 1
	else: grenades -= 1
	grenade_cooldown = .65
	grenade_serial += 1
	var origin := global_position + Vector3.UP*(camera.position.y-.12)
	var direction := -(global_basis * Basis(Vector3.RIGHT,pitch)).z
	var speed := direction*THROW_SPEED + Vector3.UP*THROW_LIFT + velocity*.3
	actor_event(_launch_frag,[grenade_serial,origin,speed,sticky])

func get_or_create_frag(serial: int, sticky := false) -> Frag:
	if not active_grenades.has(serial):
		var frag := Frag.new(sticky)
		add_child(frag)
		active_grenades[serial] = frag
	return active_grenades[serial]

@rpc("authority","call_local","reliable")
func _launch_frag(serial: int, pos: Vector3, speed: Vector3, sticky := false) -> void:
	if detonated.has(serial):
		return
	avatar.play_action("frag")
	if not active_grenades.has(serial):
		var frag := get_or_create_frag(serial,sticky)
		frag.synchronize(pos,speed,Frag.FLIGHT if sticky else Frag.FUSE,false)
		frag.reset_physics_interpolation()
	Sound.play(get_parent(),pos,"frag_throw",local_player())

func frag_states() -> Dictionary:
	var states := {}
	for serial in active_grenades:
		states[serial] = active_grenades[serial].state()
	return states

@rpc("authority","call_local","reliable")
func _finish_frag(serial: int, point: Vector3, sticky := false, normal := Vector3.ZERO) -> void:
	detonated[serial] = true
	# Snapshots can only name a grenade that was in the air a moment ago.
	detonated.erase(serial-32)
	if active_grenades.has(serial):
		active_grenades[serial].queue_free()
		active_grenades.erase(serial)
	if sticky: effect("sticky_blast",point,normal)
	else: effect("blast",point,point)

## `wearer` is the player a sticky was on, if any. They never survive it.
func detonate_frag(point: Vector3, cause := "frag_grenade", wearer: Node3D = null) -> void:
	if not multiplayer.is_server():
		return
	var hit_any := _blast_vehicles(point,cause,wearer)
	var killed := false
	for actor in get_tree().get_nodes_in_group("arena_players"):
		if not actor.alive or (actor != self and not enemy(actor)):
			continue
		var center: Vector3 = actor.global_position + Vector3.UP*actor.body_shape.position.y
		var distance := point.distance_to(center)
		if distance >= FRAG_RADIUS:
			continue
		var cover := PhysicsRayQueryParameters3D.create(point,center,1)
		if actor != wearer and not get_world_3d().direct_space_state.intersect_ray(cover).is_empty():
			continue
		var damage: float = actor.shield
		if damage <= 0.0:
			damage = FRAG_DAMAGE*(1.0-distance/FRAG_RADIUS)
		if actor == self:
			damage = FRAG_DAMAGE*FRAG_SELF*(1.0-distance/FRAG_RADIUS)
			var lift := _blast_jump(point)
			if lift > 0 and not ride: apply_impulse(Vector3.UP*lift)
		if actor == wearer: damage = actor.shield+actor.health
		actor.hurt(damage,peer_id,cause,point)
		if actor != self:
			hit_any = true
			if not actor.alive: killed = true
	if hit_any:
		feedback(killed)

## The upward push from your own grenade going off at `point`. One that is beside you or overhead gives none.
func _blast_jump(point: Vector3) -> float:
	# Judged from the head, so that a frag still bouncing at your waist counts as beneath you.
	var away := global_position+Vector3.UP*capsule.height*.85-point
	var force := smoothstep(.35,.8,away.normalized().y)*maxf(0,1.0-away.length()/FRAG_RADIUS)
	if force <= 0: return 0.0
	# A fall is broken first, so a late blast still lifts. Someone already climbing faster keeps their speed.
	var rising := maxf(velocity.y,0)
	return maxf(rising,minf(rising+BLAST_LIFT*force,BLAST_CLIMB))-velocity.y

func rockets_tick(delta: float) -> void:
	for i in range(rocket_list.size()-1,-1,-1):
		var item := rocket_list[i]
		var p: Vector3 = item.p
		var next: Vector3 = p+item.v*delta
		var hit := ray(p,next,own_bodies())
		item.life -= delta
		if not hit.is_empty() or item.life<=0:
			var point: Vector3 = hit.get("position",next)
			var normal: Vector3 = hit.get("normal",Vector3.ZERO)
			point += normal*.08
			explode(point,Vector3.ZERO if hit.is_empty() or hit.collider.is_in_group("arena_players") or hit.collider.is_in_group("vehicles") else normal)
			rocket_list.remove_at(i)
		else:
			item.p = next

func explode(point: Vector3, normal := Vector3.ZERO) -> void:
	actor_event(effect,["rocket_blast",point,normal])
	var hit_any := _blast_vehicles(point,"rocket")
	var killed := false
	for actor in get_tree().get_nodes_in_group("arena_players"):
		if not actor.alive: continue
		var center: Vector3 = actor.global_position+Vector3.UP*actor.body_shape.position.y
		var delta_pos := center-point
		var dist := delta_pos.length()
		if dist>6.0: continue
		var check := ray(point,center,[])
		if not check.is_empty() and check.collider!=actor and check.collider!=actor.ride: continue
		var fraction := maxf(.12,1-dist/6)
		var push := (delta_pos.normalized()+Vector3.UP*.52).normalized()*(16*fraction+2)
		if not actor.ride: actor.apply_impulse(push)
		if actor!=self and not enemy(actor): continue
		var amount := 168*fraction
		if actor==self: amount *= .28
		# The hull takes the worst of it.
		if actor.ride: amount *= .5
		actor.hurt(amount,peer_id,"rocket",point)
		if actor!=self:
			hit_any = true
			if not actor.alive: killed = true
	if hit_any: feedback(killed)

func apply_impulse(push: Vector3) -> void:
	actor_event(replicate_impulse,[push])

@rpc("authority","call_local","reliable")
func replicate_impulse(push: Vector3) -> void:
	motion_push += Vector3(push.x,0,push.z)
	velocity += push

func hurt(amount: float, attacker: int, cause: String = "damage", source := Vector3.INF) -> void:
	if not multiplayer.is_server() or not alive: return
	recovery = 4.5
	var absorbed := minf(amount,shield)
	shield -= absorbed
	var before_health := health
	health = maxf(0,health-(amount-absorbed))
	hit_feedback.record(absorbed > 0, absorbed > 0 and shield <= 0, health < before_health, source)
	if health<=0:
		death_cause = cause
		travel_revision += 1
		var away := -global_basis.z
		if source.is_finite():
			var direction := global_position-source
			direction.y = 0
			if direction.length_squared() > .001: away = direction.normalized()
		var speed := velocity.limit_length(8.0) + away*.8
		if cause in ["frag_grenade","sticky_grenade"]:
			# Only the fallen body receives the blast lift. Shielded targets keep their footing.
			var force := 1.0-clampf(global_position.distance_to(source)/FRAG_RADIUS,0,1)
			speed = velocity.limit_length(6.0) + away*(2.3+force*2.1) + Vector3.UP*(1.8+force*1.4)
		elif cause == "melee":
			# A beatdown knocks the body off its feet.
			speed = velocity.limit_length(3.0) + away*5.0 + Vector3.UP*2.0
		_make_ragdoll(speed,away,[])
		if ride: ride.fleet.leave(self)
		var pose := ragdoll.pose()
		for id in snapshot_peers:
			_show_death.rpc_id(id,travel_revision,pose)
		dash_left = 0
		died.emit(peer_id,attacker)

func _make_ragdoll(speed: Vector3, away: Vector3, poses: Array) -> void:
	set_cloak(0)
	alive = false
	update_visibility()
	ragdoll = Ragdoll.new()
	add_child(ragdoll)
	ragdoll.build(avatar,speed,away,poses)
	ragdoll_clock = 0.0
	if local_player(): ragdoll.watch(global_basis)

@rpc("authority","call_remote","reliable")
func _show_death(revision: int, poses: Array) -> void:
	if revision < travel_revision or ragdoll: return
	travel_revision = revision
	_make_ragdoll(Vector3.ZERO,Vector3.ZERO,poses)

@rpc("authority","call_remote","unreliable_ordered",3)
func _ragdoll_pose(revision: int, poses: Array) -> void:
	if revision == travel_revision and ragdoll:
		ragdoll.targets = poses

func feedback(killed := false) -> void:
	if local_player(): hit_confirm(killed)
	elif peer_id > 0: hit_confirm.rpc_id(peer_id,killed)

@rpc("authority","call_remote","unreliable")
func hit_confirm(killed := false) -> void:
	if hud: hud.confirm_hit(killed)
	Sound.play(self,eye(),"kill" if killed else "hit",true)

## Presentation shared by everything that fires: sound, third-person pose, flash and first-person recoil.
## Returns where the projectile should appear to start.
func report(id: String, from: Vector3, forward: Vector3) -> Vector3:
	Sound.play(get_parent(),from,id,local_player())
	if local_player(): feel.kick(id)
	var fx := GunFx.of(get_parent())
	var gun: Node3D = view_mount if local_player() else world_mount
	var muzzle := gun.find_child("Muzzle",true,false) as Node3D
	if not muzzle or not gun.is_visible_in_tree():
		# Looking through a scope: the shot leaves from just under the view.
		var low := from+forward*.9-camera.global_basis.y*.17
		fx.light(low,MuzzleFlash.STYLE[id].tint,6.0,2.5,.07)
		return low
	var origin := feel.world_point(muzzle.global_position)
	MuzzleFlash.pop(muzzle,id,origin)
	fx.muzzle_smoke(id,origin,forward)
	if id == "rocket":
		var exhaust := gun.find_child("Exhaust",true,false) as Node3D
		if exhaust and not local_player(): fx.backblast(exhaust.global_position,forward)
	return origin

## A hitscan shot and where each of its projectiles ended up.
@rpc("authority","call_local","unreliable")
func shot(id: String, start: Vector3, ends: PackedVector3Array, normals: PackedVector3Array, kinds: PackedByteArray) -> void:
	avatar.play_action(id)
	if DisplayServer.get_name()=="headless" or ends.is_empty(): return
	# Projectile 0 always flies straight down the sights.
	var forward := start.direction_to(ends[0])
	var muzzle := report(id,start,forward)
	GunFx.of(get_parent()).shot(id,muzzle,forward,ends,normals,kinds)

@rpc("authority","call_local","unreliable")
func effect(id: String, a: Vector3, b: Vector3) -> void:
	avatar.play_action(id)
	if id == "smack": avatar.connect_blow()
	if DisplayServer.get_name()=="headless": return
	match id:
		"blast", "rocket_blast", "sticky_blast":
			_show_explosion(id,a,b)
		"rocket":
			var shell := RocketShell.new(a,report(id,a,b),b*26)
			add_child(shell)
			rocket_shells.append(shell)
		"crystal":
			report(id,a,(b-a).normalized())
		"smack":
			Sound.play(get_parent(),a,id,local_player())
			GunFx.of(get_parent()).smack(a,b)
			if local_player():
				feel.kick(id)
				feel.shake(.42)
			for actor in get_tree().get_nodes_in_group("arena_players"):
				if actor != self and actor.local_player() and actor.global_position.distance_to(a) < 2.2: actor.feel.shake(.85)
		_:
			Sound.play(get_parent(),a,id,local_player())
			if local_player(): feel.kick(id)

func _show_explosion(id: String, point: Vector3, normal: Vector3) -> void:
	var world := get_parent()
	var plasma := id == "sticky_blast"
	Sound.play(world,point,"blast" if plasma else id)
	var rocket := id == "rocket_blast"
	if rocket:
		# Rockets in flight from one launcher land in the order they were fired, near enough.
		var nearest: Node3D
		for shell in rocket_shells:
			if is_instance_valid(shell) and (not nearest or shell.global_position.distance_to(point) < nearest.global_position.distance_to(point)):
				nearest = shell
		if nearest: nearest.queue_free()
		rocket_shells = rocket_shells.filter(func(shell): return is_instance_valid(shell) and shell != nearest)
	elif not plasma or normal == Vector3.ZERO:
		var ground := PhysicsRayQueryParameters3D.create(point+Vector3.UP*.05,point+Vector3.DOWN*.6,1)
		var hit := get_world_3d().direct_space_state.intersect_ray(ground)
		normal = hit.get("normal",Vector3.ZERO)
		point = hit.get("position",point)
	if plasma: GunFx.of(world).plasma_burst(point,normal)
	else: GunFx.of(world).explosion(point-normal*(.08 if rocket else 0.0),normal,rocket)
	for actor in get_tree().get_nodes_in_group("arena_players"):
		if actor.local_player():
			actor.feel.shake(clampf(1.15-actor.eye().distance_to(point)/(22.0 if rocket else 15.0),0,1)*(.95 if rocket else .75))

func take_item(kind: String) -> bool:
	match kind:
		"frags":
			if grenades_full(kind): return false
			grenades = GRENADE_LIMIT
		"stickies":
			if grenades_full(kind): return false
			stickies = GRENADE_LIMIT
		"camo":
			set_cloak(20)
		_:
			if not CAPACITY.has(kind): return false
			if inventory.has(kind):
				if reserve[kind] >= CAPACITY[kind]*3: return false
				reserve[kind] = CAPACITY[kind]*3
				_tell_slots()
			else: give_weapon(kind)
	return true

func set_cloak(seconds: float) -> void:
	var changed := (cloak_left > 0) != (seconds > 0)
	cloak_left = seconds
	if changed: _cloak_meshes(seconds > 0)

func _cloak_meshes(active: bool) -> void:
	if DisplayServer.get_name() == "headless": return
	if not cloak_material:
		cloak_material = ShaderMaterial.new()
		cloak_material.shader = CloakShader
	var meshes := avatar.find_children("*","MeshInstance3D",true,false)
	meshes.append_array(view_mount.find_children("*","MeshInstance3D",true,false))
	if ammo_counter: ammo_counter.visible = not active
	for mesh: MeshInstance3D in meshes:
		if mesh.has_meta("flash"): continue
		if active and not mesh.has_meta("cloak_original"):
			mesh.set_meta("cloak_original",[mesh.material_override,mesh.cast_shadow,mesh.visible])
			mesh.material_override = cloak_material
			if mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
				mesh.visible = false
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif not active and mesh.has_meta("cloak_original"):
			var original: Array = mesh.get_meta("cloak_original")
			mesh.material_override = original[0]
			mesh.cast_shadow = original[1]
			mesh.visible = original[2]
			mesh.remove_meta("cloak_original")

## A crystal struck something. It stays there: in walls for a few seconds, in players until it bursts.
@rpc("authority","call_remote","unreliable")
func crystal_hit(point: Vector3, direction: Vector3, normal: Vector3, victim_id: int, shielded: bool) -> void:
	if DisplayServer.get_name()=="headless": return
	var victim := _body_named(victim_id)
	GunFx.of(get_parent()).stick_crystal(point,direction,normal,victim,shielded)

@rpc("authority","call_local","unreliable")
func _crystal(start: Vector3, direction: Vector3, target_id: int) -> void:
	var shard := Shard.new()
	shard.shooter = self
	shard.target = get_parent().get_node_or_null(str(target_id))
	shard.origin = start
	shard.direction = direction
	effect("crystal",start,start+direction)
	var gun: Node3D = view_mount if local_player() else world_mount
	var muzzle := gun.find_child("Muzzle",true,false) as Node3D
	if muzzle and gun.is_visible_in_tree(): shard.muzzle = feel.world_point(muzzle.global_position)
	add_child(shard)

@rpc("authority","call_local","reliable")
func gate_warp(pos: Vector3,yaw: float,revision: int) -> void:
	if revision < travel_revision: return
	if revision == travel_revision and has_snapshot: return
	travel_revision = revision
	tether.stop()
	global_position = pos
	rotation.y = yaw
	net_pos = pos
	net_yaw = yaw
	has_snapshot = false
	velocity = Vector3.ZERO
	motion_push = Vector3.ZERO
	dash_left = 0
	jet_time = 0
	cannon_flight = false
	reset_physics_interpolation()

@rpc("authority","call_local","reliable")
func launch_jet(pos: Vector3,heading: Vector3,revision: int,rise := LIFT_SPEED) -> void:
	if revision < travel_revision: return
	jet_heading = heading
	if revision == travel_revision and has_snapshot:
		jet_time = 0 if net_grounded else clampf(LIFT_DURATION-(rise-net_vel.y)/LIFT_GRAVITY,0,LIFT_DURATION)
		return
	gate_warp(pos,rotation.y,revision)
	velocity.y = rise
	jet_time = LIFT_DURATION

@rpc("authority","call_local","reliable")
func launch_cannon(pos: Vector3,launch: Vector3,revision: int) -> void:
	if revision < travel_revision: return
	cannon_heading = Vector2(launch.x,launch.z).normalized()
	cannon_drift = Vector2.ZERO
	if revision == travel_revision and has_snapshot:
		# A snapshot got here first and already has the pilot under way.
		cannon_flight = not net_grounded
		return
	gate_warp(pos,rotation.y,revision)
	velocity = launch
	cannon_flight = true

# ---- Vehicles --------------------------------------------------------------------------

## Whether the player can use their own weapons. A driver and a gunner have other things to hold.
func hands_free() -> bool:
	return ride == null or ride.seats[seat].free

## The middle of whatever part of the body can be seen. Someone sitting in a vehicle only shows from the chest up.
func chest() -> Vector3:
	return global_position+Vector3.UP*(.86 if ride and ride.seats[seat].low > .5 else body_shape.position.y)

## What this player's own shots pass through: themselves, and the vehicle they are in with everyone in it.
func own_bodies() -> Array[RID]:
	if ride: return ride.crew()
	return [get_rid()]

## A player or a vehicle, by the number it goes by over the network.
func _body_named(id: int) -> Node3D:
	if id == 0: return null
	for vehicle in get_tree().get_nodes_in_group("vehicles"):
		if vehicle.peer_id == id and vehicle.fleet.actors == get_parent(): return vehicle
	return get_parent().get_node_or_null(str(id)) as Node3D

func _blast_vehicles(point: Vector3, cause: String, host: Node3D = null) -> bool:
	for vehicle in get_tree().get_nodes_in_group("vehicles"):
		if vehicle.fleet.actors == get_parent(): return vehicle.fleet.blast(point,peer_id,cause,host)
	return false

## Every machine runs these two when the host says so. See vehicles/fleet.gd.
func get_in(vehicle: Node3D, number: int, revision: int) -> void:
	travel_revision = maxi(travel_revision,revision)
	var moved := ride == vehicle
	if ride: ride.remove_collision_exception_with(self)
	ride = vehicle
	# At speed the hull is swept ahead for anything in its way, and its own rider must not count.
	ride.add_collision_exception_with(self)
	seat = number
	tether.stop()
	dash_left = 0
	jet_time = 0
	cannon_flight = false
	motion_push = Vector3.ZERO
	jump_queued = false
	fire_queued = false
	burst_left = 0
	swap_wanted = false
	trigger_spent = true
	flags = 0
	wish = Vector2.ZERO
	var place: Dictionary = ride.seats[seat]
	if not place.free: reload_left = 0
	set_stance(place.low)
	net_stance = place.low
	world_mount.visible = place.free
	if local_player(): avatar.reveal(not place.free)
	# Settle in facing the way the seat does, unless it is only a change of seat.
	if not moved or not place.free: rotation.y = _heading(ride.seat_pose(seat).basis)
	pitch = place.get("pitch",0.0)
	net_yaw = rotation.y
	net_pitch = pitch
	hull_yaw = _heading(ride.global_basis)
	avatar.reset_pose()
	_ride_tick()
	reset_physics_interpolation()

func get_out(at: Vector3, yaw: float, speed: Vector3, revision: int) -> void:
	var fresh := revision > travel_revision
	travel_revision = maxi(travel_revision,revision)
	_leave_seat()
	if not alive: return
	# A snapshot may have got here first, and then it knows better.
	if fresh or not has_snapshot or multiplayer.is_server():
		global_position = at
		net_pos = at
		has_snapshot = false
	rotation.y = yaw
	velocity = speed.limit_length(12.0)
	motion_push = Vector3(velocity.x,0,velocity.z)
	cooldown = maxf(cooldown,DRAW_TIME)
	reset_physics_interpolation()

func _leave_seat() -> void:
	if not ride: return
	ride.remove_collision_exception_with(self)
	ride = null
	seat = -1
	jump_queued = false
	trigger_spent = true
	set_stance(0)
	net_stance = 0
	camera.position = Vector3(0,HEIGHT-.21,-.20)
	avatar.transform = Transform3D.IDENTITY
	world_mount.visible = true
	if local_player(): avatar.reveal(false)
	if alive: avatar.reset_pose()
	pitch = clampf(pitch,-1.2,1.2)

static func _heading(of: Basis) -> float:
	return atan2(of.z.x,of.z.z)

var hull_yaw := 0.0

## Sits still in the seat, wherever that goes.
func _ride_tick() -> void:
	var place: Transform3D = ride.seat_pose(seat)
	global_position = place.origin
	velocity = ride.speed_at(place.origin) if multiplayer.is_server() or not ride.freeze else ride.net_speed
	camera.global_position = place.origin+place.basis.y*(.95 if ride.seats[seat].low > .5 else 1.69)

## The view turns with the vehicle, except for a driver: there the vehicle turns with the view.
func _ride_view(delta: float) -> void:
	var yaw := _heading(ride.get_global_transform_interpolated().basis)
	if seat != 0: rotation.y += angle_difference(hull_yaw,yaw)
	elif accepting_controls(): rotation.y -= wish.x*delta*ride.VIEW_TURN
	hull_yaw = yaw

func _ride_pose(delta: float) -> void:
	var place: Transform3D = ride.seat_pose(seat)
	var style: String = ride.seats[seat].pose
	var seated_yaw := _heading(place.basis)
	var own_yaw := rotation.y if hands_free() else seated_yaw
	var lean := Basis(Quaternion(Vector3.UP,place.basis.y)) if place.basis.y.y > -.99 else Basis(Vector3.RIGHT,PI)
	avatar.global_transform = Transform3D(lean*Basis(Vector3.UP,own_yaw),place.origin)
	avatar.occupy(delta,style,angle_difference(own_yaw,seated_yaw),pitch if hands_free() else 0.0,weapon,reload_left,aiming or net_aiming,ride.grips(seat))
