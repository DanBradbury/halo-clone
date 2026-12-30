extends SceneTree
## godot --headless --fixed-fps 60 --path . --script res://tests/recharge.gd
## Shield and health come back together after a rest, and the player hears the shield break, warn and charge.

const Game = preload("res://main.gd")
const Pilot = preload("res://player.gd")
const Matches = preload("res://match_options.gd")
const STEP := 1.0/60.0
var failures: Array[String] = []
var me: Pilot
var heard: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func expect(ok: bool, message: String) -> void:
	if not ok: failures.append(message)

## Drives the player by hand, so that nothing else in the match can touch them.
func wait(seconds: float) -> void:
	for i in roundi(seconds/STEP):
		me.weapons_tick(STEP)
		me.get_node("ShieldVoice")._physics_process(STEP)

func respawn() -> void:
	if me.ragdoll:
		me.ragdoll.free()
		me.ragdoll = null
	me._spawn(Vector3(0,200,0),0)
	wait(.1)
	heard.clear()

func run() -> void:
	var game := Game.new()
	root.add_child(game)
	game._host("Recharge test",2,Matches.ORIGINAL,"Death Match")
	me = game.actors.get_node("1")
	me.set_physics_process(false)
	game.set_physics_process(false)
	game.set_process(false)
	var voice = me.get_node("ShieldVoice")
	voice.set_physics_process(false)
	voice.cued.connect(func(id: String): heard.append(id))

	respawn()
	me.hurt(30,-9)
	wait(.1)
	expect(heard.is_empty(),"A shield that held made a sound: %s" % [heard])
	me.hurt(80,-9)
	expect(me.shield == 0 and me.health == 10,"Wrong damage: %.1f/%.1f" % [me.shield,me.health])
	wait(4.4)
	expect(me.shield == 0 and me.health == 10,"Recharged too soon")
	expect(heard == ["shield_crack","shield_low"] and voice.state == "shield_low","A broken shield sounds like %s" % [heard])
	wait(2.1)
	expect(absf(me.shield-40) < 1 and absf(me.health-30) < 1,"Halfway at %.1f/%.1f" % [me.shield,me.health])
	expect(heard == ["shield_crack","shield_low","shield_charge"] and voice.state == "shield_charge","A charging shield sounds like %s" % [heard])
	# A hit cuts the charge off, for both.
	me.hurt(10,-9)
	wait(1)
	expect(absf(me.shield-30) < 1 and absf(me.health-30) < 1,"A hit did not stop the recharge")
	expect(voice.state == "","The charge is heard after a hit")
	wait(7.6)
	expect(me.shield == 80 and me.health == 40,"Ended at %.2f/%.2f" % [me.shield,me.health])
	expect(voice.state == "" and heard.count("shield_charge") == 2 and heard.count("shield_crack") == 1,"Full shield: %s" % [heard])

	# Death silences the alarm, and a new life starts quietly.
	me.hurt(100,-9)
	wait(.2)
	expect(voice.state == "shield_low","No alarm")
	me.hurt(100,-9)
	wait(.2)
	expect(not me.alive and voice.state == "","The alarm outlived the player")
	respawn()
	wait(1)
	expect(heard.is_empty(),"A new life made a sound: %s" % [heard])
	# A kill from full shield is only a death.
	me.hurt(500,-9)
	wait(.1)
	expect(heard.is_empty(),"A one-shot kill cracked the shield")

	# A player who joined sees the shield move in snapshots, 20 a second with some lost.
	respawn()
	voice.watch(0,true,STEP)
	for tick in 270:
		voice.watch(floorf(tick/9.0)*3.0,true,STEP)
	expect(heard == ["shield_crack","shield_low","shield_charge"],"Snapshots sound like %s" % [heard])

	game._leave()
	game.queue_free()
	await process_frame
	for failure in failures: printerr(failure)
	print("Recharge: ",failures.size()," failures")
	quit(int(not failures.is_empty()))
