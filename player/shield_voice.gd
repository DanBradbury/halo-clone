extends Node
## What the player hears from their own shield: it breaks, warns for as long as it is down, then charges back up.
## It only watches the shield's level, so it works the same for the host and for a player who joined.

const Sound = preload("res://player/sound.gd")
## The charge recording rises for this long, as an empty shield does, and then settles with a chime.
const CHARGE_TIME := 4.0
## Snapshots arrive less often than ticks, so a charge has only stopped once it has not risen for this long.
const STALL := .3

signal cued(id: String)

## What is sounding now: nothing, "shield_low" or "shield_charge".
var state := ""
var full := 80.0
var seen := 80.0
var still_for := 0.0
var voice: AudioStreamPlayer

func _physics_process(delta: float) -> void:
	var actor = get_parent()
	watch(actor.shield,actor.alive,delta)

func watch(level: float, alive: bool, delta: float) -> void:
	var before := seen
	seen = level
	still_for = 0.0 if level > before else still_for+delta
	if not alive:
		_enter("")
	elif level <= 0:
		if before > 0:
			cued.emit("shield_crack")
			Sound.play(self,Vector3.ZERO,"shield_crack",true)
		_enter("shield_low")
	elif level >= full:
		# A shield that charged all the way keeps its chime. One made whole by a new life does not.
		if state == "shield_charge" and full-before < full*.25: _finish()
		else: _enter("")
	elif level > before:
		_enter("shield_charge",level/full*CHARGE_TIME)
	elif level < before or still_for > STALL:
		_enter("")

func _enter(id: String, from := 0.0) -> void:
	if state == id: return
	state = id
	if voice:
		# A cut would click, so the old sound ducks out.
		var fade := voice.create_tween()
		fade.tween_property(voice,"volume_db",-60.0,.12)
		fade.tween_callback(voice.queue_free)
		voice = null
	if id.is_empty(): return
	cued.emit(id)
	voice = Sound.hold(self,id,id == "shield_low",from)

func _finish() -> void:
	state = ""
	if voice: voice.finished.connect(voice.queue_free)
	voice = null
