extends Node
## How firing feels in first person: recoil, camera punch, moving gun parts and ejected brass.
##
## The actor's `camera` stays the true line of fire. This node shakes a separate lens hanging from it,
## so recoil never moves a shot, and the HUD draws the reticle at the real aim point while the view kicks.

const GunFx = preload("res://player/gun_fx.gd")
const Moves = preload("res://player/moves.gd")

# back / lift: metres the gun jumps. pitch / roll / yaw: radians it twists. settle: seconds to come back down.
# view: camera pitch, tilt: camera roll, fov: degrees the view widens, bloom: reticle spread.
const PROFILE := {
	"br": {"back": .050, "lift": .004, "pitch": .045, "yaw": .014, "roll": .030, "settle": .070, "view": .0075, "tilt": .004, "fov": .8, "bloom": .05},
	"pistol": {"back": .085, "lift": .016, "pitch": .260, "yaw": .030, "roll": .050, "settle": .105, "view": .0170, "tilt": .008, "fov": 1.3, "bloom": .10},
	"smg": {"back": .030, "lift": .003, "pitch": .030, "yaw": .018, "roll": .035, "settle": .055, "view": .0045, "tilt": .005, "fov": .4, "bloom": .06},
	"shotgun": {"back": .170, "lift": .030, "pitch": .260, "yaw": .035, "roll": .080, "settle": .150, "view": .0500, "tilt": .020, "fov": 4.0, "bloom": .24},
	"sniper": {"back": .190, "lift": .024, "pitch": .170, "yaw": .020, "roll": .040, "settle": .190, "view": .0560, "tilt": .014, "fov": 4.5, "bloom": .26},
	"rocket": {"back": .190, "lift": .030, "pitch": .130, "yaw": .030, "roll": .060, "settle": .230, "view": .0400, "tilt": .022, "fov": 5.5, "bloom": .24},
	"crystal": {"back": .036, "lift": .006, "pitch": .050, "yaw": .022, "roll": .060, "settle": .075, "view": .0060, "tilt": .006, "fov": .6, "bloom": .06},
	"sword": {"back": -.050, "lift": 0.0, "pitch": -.04, "yaw": 0.0, "roll": 0.0, "settle": .120, "view": -.0100, "tilt": .022, "fov": 2.0, "bloom": .04},
	"melee": {"back": -.040, "lift": 0.0, "pitch": -.04, "yaw": 0.0, "roll": 0.0, "settle": .110, "view": -.0160, "tilt": .020, "fov": 3.5, "bloom": .04},
	"smack": {"back": .070, "lift": .012, "pitch": .10, "yaw": .03, "roll": .12, "settle": .120, "view": -.0420, "tilt": .040, "fov": -4.0, "bloom": .06},
}
const STIFFNESS := 58.0
const DAMPING := .58
# The pump and bolt strokes line up with the racking in shotgun_*.wav and sniper_*.wav.
const PUMP_BACK := Vector2(.335, .415)
const PUMP_HOME := Vector2(.505, .575)
const BOLT_BACK := Vector2(.46, .535)
const BOLT_HOME := Vector2(.615, .69)
const PUMP_TRAVEL := .105
# Roughly where the stock meets the shoulder: guns pivot here rather than around the eye.
const SHOULDER := Vector3(.16, -.20, -.16)
# Project the hands and weapon at their usual size, entirely inside the collision capsule.
# Even at the rounded top the eye has 10 cm of clearance. Two metres of gun occupy 8 cm.
const VIEW_SCALE := .04

var actor
# Built only for the local player; everyone else's gun hangs straight off the aim.
var lens: Camera3D
var mount: Node3D
## How far the lens is turned away from the line of fire.
var jerk := Basis.IDENTITY
# Each channel chases a decaying target through a slightly loose spring: [value, speed, target].
var gun_move := [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
var gun_turn := [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
var view_turn := [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
var widen := [0.0, 0.0, 0.0]
var settle := .08
var trauma := 0.0
var rumble := 0.0
var since := 10.0
var fired := ""
var ejected := true
var parts := {}
var clock := 0.0

func setup(owner_actor) -> void:
	actor = owner_actor
	var base: Camera3D = actor.camera
	lens = Camera3D.new()
	mount = Node3D.new()
	lens.keep_aspect = base.keep_aspect
	lens.near = base.near * VIEW_SCALE
	lens.far = base.far
	lens.fov = base.fov
	# Placed every drawn frame, so that neither the mouse nor recoil waits for a physics tick.
	lens.top_level = true
	lens.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	actor.view_mount.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
	base.add_child(lens)
	lens.global_transform = base.global_transform
	var foreground := Node3D.new()
	foreground.scale = Vector3.ONE * VIEW_SCALE
	lens.add_child(foreground)
	foreground.add_child(mount)

## Smoke, tracers, beams and casings leave the view model at full world scale.
func world_point(point: Vector3) -> Vector3:
	if not lens: return point
	return lens.global_position + (point - lens.global_position) / VIEW_SCALE

func reset() -> void:
	for channel: Array in [gun_move, gun_turn, view_turn]: channel.fill(Vector3.ZERO)
	widen.fill(0.0)
	trauma = 0.0
	rumble = 0.0
	since = 10.0
	ejected = true

## Remembers the moving parts of a freshly built view model.
func adopt(model: Node3D) -> void:
	parts = {}
	since = 10.0
	ejected = true
	for id: String in ["Slide", "Bolt", "Pump", "Eject", "Spikes", "Mag"]:
		var node := model.find_child(id, true, false) as Node3D
		if node: parts[id] = {"node": node, "rest": node.position}

func kick(id: String) -> void:
	var p: Dictionary = PROFILE.get(id, PROFILE.br)
	var side := -1.0 if randf() < .5 else 1.0
	# Aiming braces the gun. Magnified views shrink the camera punch so it never loses the target.
	var give := randf_range(.88, 1.12) * (.55 if actor.aiming else 1.0)
	var zoom: float = sqrt(tan(deg_to_rad(actor.camera.fov) * .5) / tan(deg_to_rad(100.0) * .5))
	var punch := clampf(zoom, .3, 1.15)
	settle = p.settle
	# Automatic fire stacks up to a limit, so held triggers climb and then hold.
	gun_move[2] = (gun_move[2] + Vector3(side * p.yaw * .12, p.lift, p.back) * give).limit_length(absf(p.back) * 1.8 + .02)
	gun_turn[2] += Vector3(p.pitch, side * p.yaw, -side * p.roll) * give
	gun_turn[2].x = minf(gun_turn[2].x, maxf(p.pitch * 1.6, 0.0))
	view_turn[2] += Vector3(p.view, side * p.view * .25, side * p.tilt) * punch
	view_turn[2].x = clampf(view_turn[2].x, -.03, .07)
	widen[2] = minf(widen[2] + p.fov, 7.0)
	actor.kick = minf(actor.kick * .5 + p.bloom, .45)
	if id in ["sword", "melee", "smack"]: return
	since = 0.0
	fired = id
	ejected = id not in ["br", "pistol", "smg", "shotgun", "sniper"]

## Nearby explosions shake the view; `amount` runs from 0 to 1.
func shake(amount: float) -> void:
	trauma = minf(1.0, trauma + amount)

func _spring(channel: Array, delta: float) -> void:
	channel[2] *= exp(-delta / settle)
	# Short fixed steps keep the stiff spring accurate at low frame rates.
	var left := minf(delta, .1)
	while left > 0.0:
		var step := minf(left, .005)
		left -= step
		channel[1] += ((channel[2] - channel[0]) * STIFFNESS * STIFFNESS - channel[1] * 2.0 * DAMPING * STIFFNESS) * step
		channel[0] += channel[1] * step

func _process(delta: float) -> void:
	if not actor or not actor.alive: return
	clock += delta
	since += delta
	for channel: Array in [gun_move, gun_turn, view_turn, widen]: _spring(channel, delta)
	trauma = maxf(0, trauma - delta * 1.7)
	rumble = move_toward(rumble, 0.0, delta * 9.0)
	var quake := trauma * trauma
	var jolt := Vector3(sin(clock * 61.0) + sin(clock * 97.0 + 1.0), sin(clock * 53.0 + 2.0) + sin(clock * 83.0), sin(clock * 71.0 + 4.0) + sin(clock * 47.0)) * .5
	jerk = Basis.from_euler(view_turn[0] + jolt * Vector3(.030, .026, .045) * quake + jolt * rumble * .0022)
	var view: Transform3D = actor.sight() if actor.hands_free() else actor.ride.chase(actor, actor.camera.global_basis)
	lens.global_transform = view * Transform3D(jerk, Vector3.ZERO)
	lens.fov = clampf(lerpf(actor.last_fov, actor.camera.fov, Engine.get_physics_interpolation_fraction()) * (1.0 + widen[0] / 100.0), 1.0, 170.0)
	var move: Vector3 = gun_move[0] + jolt * (rumble * .0035 + quake * .012)
	var turn: Vector3 = gun_turn[0] + jolt * rumble * .010
	var work := _work_parts()
	move += Vector3(0, -.016, .012) * work
	turn += Vector3(-.035, .03, .10) * work
	var pivot := Vector3(0, -.16, -.05) if actor.aiming else SHOULDER
	var twist := Basis.from_euler(turn)
	mount.transform = Transform3D(twist, pivot - twist * pivot + move)

## Animates slide, bolt and pump. Returns how hard the shooter is working the action, 0 to 1.
func _work_parts() -> float:
	var work := 0.0
	var weapon: String = actor.weapon
	if parts.has("Slide"):
		var back := smoothstep(0.0, .016, since) * (1.0 - smoothstep(.035, .10, since))
		# An empty pistol locks open until it is reloaded.
		if actor.ammo.get(weapon, 1) == 0 and since > .016: back = 1.0
		parts.Slide.node.position = parts.Slide.rest + Vector3(0, 0, .062 * back)
	if parts.has("Bolt"):
		if weapon == "sniper":
			var lift := smoothstep(.42, BOLT_BACK.x, since) * (1.0 - smoothstep(BOLT_HOME.y, .75, since))
			var pull := smoothstep(BOLT_BACK.x, BOLT_BACK.y, since) * (1.0 - smoothstep(BOLT_HOME.x, BOLT_HOME.y, since))
			parts.Bolt.node.rotation.z = lift
			parts.Bolt.node.position = parts.Bolt.rest + Vector3(0, 0, .085 * pull)
			work = lift * .8
		else:
			var back := smoothstep(0.0, .012, since) * (1.0 - smoothstep(.018, .052, since))
			parts.Bolt.node.position = parts.Bolt.rest + Vector3(0, 0, .055 * back)
	if parts.has("Pump"):
		work = smoothstep(PUMP_BACK.x, PUMP_BACK.y, since) * (1.0 - smoothstep(PUMP_HOME.x, PUMP_HOME.y, since))
		parts.Pump.node.position = parts.Pump.rest + Vector3(0, 0, PUMP_TRAVEL * work)
		# The off hand rides the pump. view_tick places the hand itself.
		if is_instance_valid(actor.support_hand) and actor.avatar.reload_clock <= 0 and actor.avatar.throw_weight <= 0:
			actor.support_hand.position = actor.support_pose + Vector3(0, 0, PUMP_TRAVEL * work)
	var clock_in: float = actor.avatar.reload_clock
	if clock_in > 0:
		var handling: Dictionary = actor.avatar.reload_handling(weapon)
		Moves.feed(parts, handling, true)
		if parts.has("Bolt"): parts.Bolt.node.position = parts.Bolt.rest + Vector3(0, 0, (.085 if weapon == "sniper" else .055) * handling.bolt)
		# A slide that locked open on the last round stays back until it is released.
		if parts.has("Slide"): parts.Slide.node.position = parts.Slide.rest + Vector3(0, 0, .062 * (handling.bolt if clock_in > .95 else 1.0))
	else: Moves.feed(parts, {}, false)
	if parts.has("Spikes"):
		# Crystals are spent from the rear of the rack as the magazine empties.
		var spikes: Array = parts.Spikes.node.get_children()
		var rounds: int = actor.ammo[weapon]
		# The replacement tray comes out of the pouch before the server
		# transfers ammo. A partial reserve only fills the available sockets.
		if clock_in >= Moves.MAG_SWAP:
			rounds = mini(actor.CAPACITY[weapon],rounds+actor.reserve[weapon])
		var left := ceili(float(rounds) / actor.CAPACITY[weapon] * spikes.size())
		for i in spikes.size():
			var size := Vector3.ONE * (1.0 if i < left else .01)
			# Fresh needles lie low in the tray until it is slapped home, then spring up from front to back.
			if clock_in >= Moves.MAG_SWAP:
				var wake := Moves.CRYSTAL_SLAP + floori(i * .5) * .025
				size.z *= lerpf(.35, 1.0, smoothstep(wake, wake + .06, clock_in))
			spikes[i].scale = spikes[i].scale.lerp(size, .35)
	if not ejected and since >= {"shotgun": PUMP_BACK.y, "sniper": BOLT_BACK.y}.get(fired, .012):
		ejected = true
		if parts.has("Eject") and actor.view_mount.is_visible_in_tree():
			var port: Transform3D = parts.Eject.node.global_transform
			port.origin = world_point(port.origin)
			GunFx.of(actor.get_parent()).casing(fired, port, actor.velocity)
	return work

## Where the reticle belongs while the view is kicked, as a fraction of half the screen width.
func aim_offset() -> Vector2:
	var aim: Vector3 = jerk.inverse() * Vector3.FORWARD
	if aim.z > -.1: return Vector2.ZERO
	return Vector2(aim.x, -aim.y) / -aim.z / tan(deg_to_rad(lens.fov) * .5)
