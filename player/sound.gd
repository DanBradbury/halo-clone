extends RefCounted

const BUS := &"Weapons"
const TAKES := {
	"turret": [preload("res://vehicles/audio/turret_1.wav"), preload("res://vehicles/audio/turret_2.wav"), preload("res://vehicles/audio/turret_3.wav"), preload("res://vehicles/audio/turret_4.wav")],
	"crash": [preload("res://vehicles/audio/crash_1.wav"), preload("res://vehicles/audio/crash_2.wav"), preload("res://vehicles/audio/crash_3.wav")],
	"mastiff": [preload("res://vehicles/audio/mastiff.wav")],
	"wisp": [preload("res://vehicles/audio/wisp.wav")],
	"plasma": [preload("res://vehicles/audio/plasma_1.wav"), preload("res://vehicles/audio/plasma_2.wav"), preload("res://vehicles/audio/plasma_3.wav")],
	"lift": [preload("res://player/audio/lift_1.wav"), preload("res://player/audio/lift_2.wav"), preload("res://player/audio/lift_3.wav")],
	"man_cannon": [preload("res://player/audio/man_cannon_1.wav"), preload("res://player/audio/man_cannon_2.wav")],
	"reload_open": [preload("res://player/audio/reload_open.wav")],
	"reload_close": [preload("res://player/audio/reload_close.wav")],
	"frag_throw": [preload("res://player/audio/frag_throw_1.wav"), preload("res://player/audio/frag_throw_2.wav")],
	"frag_bounce": [preload("res://player/audio/frag_bounce_1.wav"), preload("res://player/audio/frag_bounce_2.wav")],
	"br": [
		preload("res://player/audio/br_1.wav"),
		preload("res://player/audio/br_2.wav"),
		preload("res://player/audio/br_3.wav"),
		preload("res://player/audio/br_4.wav"),
	],
	"crystal": [preload("res://player/audio/crystal_launch_1.wav"), preload("res://player/audio/crystal_launch_2.wav"), preload("res://player/audio/crystal_launch_3.wav")],
	"crystal_break": [preload("res://player/audio/crystal_break_1.wav"), preload("res://player/audio/crystal_break_2.wav"), preload("res://player/audio/crystal_break_3.wav")],
	"repeater": [preload("res://player/audio/repeater_1.wav"), preload("res://player/audio/repeater_2.wav")],
	"repeater_off": [preload("res://player/audio/repeater_off_1.wav")],
	"smg": [
		preload("res://player/audio/smg_1.wav"), preload("res://player/audio/smg_2.wav"),
		preload("res://player/audio/smg_3.wav"), preload("res://player/audio/smg_4.wav"),
	],
	"crystal_stick": [
		preload("res://player/audio/crystal_stick_1.wav"), preload("res://player/audio/crystal_stick_2.wav"),
		preload("res://player/audio/crystal_stick_3.wav"),
	],
	"sticky_stick": [
		preload("res://player/audio/crystal_stick_1.wav"), preload("res://player/audio/crystal_stick_2.wav"),
		preload("res://player/audio/crystal_stick_3.wav"),
	],
	"rocket_fly": [preload("res://player/audio/rocket_fly.wav")],
	"rocket_blast": [preload("res://player/audio/rocket_blast_1.wav"), preload("res://player/audio/rocket_blast_2.wav")],
	"step": [
		preload("res://player/audio/step_1.wav"), preload("res://player/audio/step_2.wav"), preload("res://player/audio/step_3.wav"),
		preload("res://player/audio/step_4.wav"), preload("res://player/audio/step_5.wav"), preload("res://player/audio/step_6.wav"),
	],
	"land": [preload("res://player/audio/land_1.wav"), preload("res://player/audio/land_2.wav")],
	"casing": [preload("res://player/audio/casing_1.wav"), preload("res://player/audio/casing_2.wav")],
	"shell": [preload("res://player/audio/shell_1.wav"), preload("res://player/audio/shell_2.wav")],
	"hit": [preload("res://player/audio/hit_1.wav"), preload("res://player/audio/hit_2.wav")],
	"kill": [preload("res://player/audio/kill_1.wav")],
	"reload_br": [preload("res://player/audio/reload_br_1.wav"), preload("res://player/audio/reload_br_2.wav")],
	"reload_sniper": [preload("res://player/audio/reload_sniper_1.wav"), preload("res://player/audio/reload_sniper_2.wav")],
	"reload_pistol": [preload("res://player/audio/reload_pistol_1.wav"), preload("res://player/audio/reload_pistol_2.wav")],
	"reload_shotgun": [preload("res://player/audio/reload_shotgun_1.wav"), preload("res://player/audio/reload_shotgun_2.wav")],
	"load_shell": [preload("res://player/audio/load_shell_1.wav"), preload("res://player/audio/load_shell_2.wav"), preload("res://player/audio/load_shell_3.wav")],
	"reload_rocket": [preload("res://player/audio/reload_rocket_1.wav"), preload("res://player/audio/reload_rocket_2.wav")],
	"load_rocket": [preload("res://player/audio/load_rocket_1.wav"), preload("res://player/audio/load_rocket_2.wav")],
	"close_rocket": [preload("res://player/audio/close_rocket_1.wav"), preload("res://player/audio/close_rocket_2.wav")],
	"reload_crystal": [preload("res://player/audio/reload_crystal_1.wav"), preload("res://player/audio/reload_crystal_2.wav")],
	"reload_repeater": [preload("res://player/audio/reload_repeater_1.wav"), preload("res://player/audio/reload_repeater_2.wav")],
	"reload_smg": [preload("res://player/audio/reload_smg_1.wav"), preload("res://player/audio/reload_smg_2.wav")],
	"pistol": [preload("res://player/audio/pistol_1.wav"), preload("res://player/audio/pistol_2.wav"), preload("res://player/audio/pistol_3.wav")],
	"shotgun": [preload("res://player/audio/shotgun_1.wav"), preload("res://player/audio/shotgun_2.wav"), preload("res://player/audio/shotgun_3.wav")],
	"sniper": [preload("res://player/audio/sniper_1.wav"), preload("res://player/audio/sniper_2.wav")],
	"rocket": [preload("res://player/audio/rocket_1.wav"), preload("res://player/audio/rocket_2.wav")],
	"blast": [preload("res://player/audio/blast_1.wav"), preload("res://player/audio/blast_2.wav")],
	"sword": [preload("res://player/audio/sword_1.wav"), preload("res://player/audio/sword_2.wav")],
	"melee": [preload("res://player/audio/melee_1.wav"), preload("res://player/audio/melee_2.wav")],
	"shield_crack": [preload("res://player/audio/shield_crack_1.wav"), preload("res://player/audio/shield_crack_2.wav")],
	"shield_low": [preload("res://player/audio/shield_low.wav")],
	"shield_charge": [preload("res://player/audio/shield_charge.wav")],
	"hill_next": [preload("res://player/audio/hill_next.wav")],
	"hill_live": [preload("res://player/audio/hill_live.wav")],
	"hill_taken": [preload("res://player/audio/hill_taken.wav")],
	"hill_lost": [preload("res://player/audio/hill_lost.wav")],
	"hill_contested": [preload("res://player/audio/hill_contested.wav")],
	"hill_tick": [preload("res://player/audio/hill_tick.wav")],
	"smack": [preload("res://player/audio/smack_1.wav"), preload("res://player/audio/smack_2.wav"), preload("res://player/audio/smack_3.wav")],
}
const LEVEL_DB := {
	"turret": -5.0, "crash": -4.0, "mastiff": -12.0, "wisp": -14.0, "plasma": -8.0,
	"lift": -15.0, "man_cannon": -7.0,
	"reload_open": -8.0, "reload_close": -8.0,
	"reload_br": -6.0, "reload_sniper": -6.0, "reload_pistol": -6.0, "reload_smg": -6.0,
	"reload_shotgun": -10.0, "load_shell": -7.0, "reload_rocket": -6.0, "load_rocket": -6.0, "close_rocket": -12.5, "reload_crystal": -6.0, "reload_repeater": -6.0,
	"frag_throw": -7.5, "frag_bounce": -6.5, "sticky_stick": -4.0,
	"crystal": -8.0, "crystal_stick": -11.0, "crystal_break": -9.0,
	"br": -7.0, "smg": -8.5, "pistol": -5.0, "shotgun": -2.5, "sniper": -2.0,
	"repeater": -8.0, "repeater_off": -12.0,
	"rocket": -4.0, "rocket_fly": -6.0, "rocket_blast": -1.0, "blast": -2.5,
	"sword": -6.0, "melee": -9.0, "smack": -1.5,
	"step": -12.0, "land": -10.0,
	"casing": -20.0, "shell": -18.0, "hit": -9.0, "kill": -6.0,
	"hill_next": -10.0, "hill_live": -7.0, "hill_taken": -8.0, "hill_lost": -8.0, "hill_contested": -10.0, "hill_tick": -13.0,
	"shield_crack": -7.0, "shield_low": -16.0, "shield_charge": -11.0,
}
# How far a sound carries, as the distance in metres where it starts to fall off. Big guns are heard across the map.
const CARRY := {
	"turret": 20.0, "crash": 12.0, "plasma": 14.0,
	"lift": 4.5, "man_cannon": 9.0,
	"sniper": 24.0, "rocket_blast": 26.0, "blast": 18.0, "shotgun": 15.0, "rocket": 14.0,
	"br": 11.0, "pistol": 11.0, "crystal_stick": 5.0, "sticky_stick": 9.0, "crystal_break": 6.0, "rocket_fly": 7.0,
	"casing": 3.0, "shell": 3.0, "step": 7.0, "land": 7.0,
}
## Metres at which a sound has faded to nothing, for those that do not carry across the map.
const REACH := {"step": 30.0, "land": 30.0}
static var last_take := {}

static func setup_bus() -> void:
	if AudioServer.get_bus_index(BUS) >= 0:
		return
	AudioServer.add_bus()
	var index := AudioServer.bus_count - 1
	AudioServer.set_bus_name(index, BUS)
	# A touch of shared space sits every gun in the same arena and widens the mono recordings.
	var space := AudioEffectReverb.new()
	space.room_size = .62
	space.damping = .55
	space.spread = 1.0
	space.hipass = .18
	space.dry = 1.0
	space.wet = .10
	AudioServer.add_bus_effect(index, space)
	var limiter := AudioEffectHardLimiter.new()
	limiter.ceiling_db = -1.8
	AudioServer.add_bus_effect(index, limiter)

static func looped(id: String) -> AudioStreamWAV:
	var stream: AudioStreamWAV = TAKES[id][0]
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_end = int(stream.get_length() * stream.mix_rate)
	return stream

## Starts a looping sound that follows `parent` and ends with it.
static func loop(parent: Node3D, id: String) -> void:
	if DisplayServer.get_name() == "headless": return
	setup_bus()
	var stream: AudioStreamWAV = TAKES[id][0]
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_end = int(stream.get_length() * stream.mix_rate)
	var voice := AudioStreamPlayer3D.new()
	voice.stream = stream
	voice.bus = BUS
	voice.unit_size = CARRY.get(id, 8.0)
	voice.max_distance = 80.0
	voice.volume_db = LEVEL_DB[id]
	voice.max_db = LEVEL_DB[id]
	voice.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_IDLE_STEP
	parent.add_child(voice)
	voice.play()

## Starts a sound in the player's own ears, `from` seconds in, that the caller stops.
static func hold(parent: Node, id: String, looping: bool, from := 0.0) -> AudioStreamPlayer:
	if DisplayServer.get_name() == "headless": return null
	setup_bus()
	var stream: AudioStreamWAV = TAKES[id][0]
	if looping:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_end = int(stream.get_length() * stream.mix_rate)
	var voice := AudioStreamPlayer.new()
	voice.stream = stream
	voice.bus = BUS
	voice.volume_db = LEVEL_DB[id]
	parent.add_child(voice)
	voice.play(from)
	return voice

static func play(parent: Node, where: Vector3, id: String, first_person := false, trim := 0.0) -> Node:
	if DisplayServer.get_name() == "headless" or not TAKES.has(id):
		return null
	if not first_person and REACH.has(id):
		var listener := parent.get_viewport().get_camera_3d()
		if listener and listener.global_position.distance_to(where) > REACH[id]: return null
	setup_bus()
	var variants: Array = TAKES[id]
	var index := 0 if variants.size() == 1 else (int(last_take.get(id, -1)) + randi_range(1, variants.size()-1)) % variants.size()
	last_take[id] = index
	var pitch := randf_range(.968, 1.033)
	var level := float(LEVEL_DB[id]) + randf_range(-.65, .25) + trim
	if first_person:
		var close := AudioStreamPlayer.new()
		close.stream = variants[index]
		close.volume_db = level
		close.pitch_scale = pitch
		close.bus = BUS
		parent.add_child(close)
		close.finished.connect(close.queue_free)
		close.play()
		return close
	else:
		var spatial := AudioStreamPlayer3D.new()
		spatial.stream = variants[index]
		spatial.bus = BUS
		spatial.unit_size = CARRY.get(id, 8.0)
		spatial.max_distance = REACH.get(id, 100.0)
		spatial.max_db = level
		spatial.volume_db = level
		spatial.attenuation_filter_cutoff_hz = 4200
		spatial.attenuation_filter_db = -15
		spatial.pitch_scale = pitch
		parent.add_child(spatial)
		spatial.global_position = where
		spatial.finished.connect(spatial.queue_free)
		spatial.play()
		return spatial
