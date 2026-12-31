extends SceneTree
## godot --headless --fixed-fps 60 --path . --script res://tests/grenade_jump.gd
## Your own grenade going off beneath you lifts you higher than a jump, though not as high as a rocket.

const Game = preload("res://main.gd")
const Matches = preload("res://match_options.gd")
const Pilot = preload("res://player.gd")
const STEP := 1.0/60.0
# Open sky, away from the middle of The Arena.
const SPOT := Vector3(21.4,.1,4)
var failures: Array[String] = []
var game
var me
var foe

func _initialize() -> void:
	run.call_deferred()

func expect(ok: bool, message: String) -> void:
	if not ok: failures.append(message)

func fresh() -> void:
	game.respawns.clear()
	me.respawn_at(SPOT,0)
	foe.respawn_at(SPOT+Vector3(0,0,25),0)
	me.controls_enabled = true
	me.grenades = 2
	me.stickies = 2
	me.prefers_sticky = false
	me.grenade_cooldown = 0
	for i in 20: await tick()

func tick() -> void:
	await physics_frame
	me.controls_enabled = true
	me._physics_process(STEP)

## How high the feet get before landing, and what it cost.
func flight() -> Dictionary:
	var top := 0.0
	for i in 600:
		await tick()
		top = maxf(top,me.global_position.y)
		if i > 5 and me.is_on_floor() and me.active_grenades.is_empty(): break
	return {"top": top, "cost": 120.0-me.shield-me.health}

## Throws at your own feet and jumps `lead` seconds before it goes off. A negative lead never jumps.
func thrown(sticky: bool, lead: float) -> Dictionary:
	await fresh()
	me.prefers_sticky = sticky
	# As far down as anyone can look.
	me.pitch = -1.54
	me.throw_frag()
	var bomb = me.active_grenades.values().back()
	while not me.active_grenades.is_empty():
		if lead >= 0 and (bomb.armed or not sticky) and bomb.fuse <= lead+STEP*.5:
			me.jump_queued = true
			break
		await tick()
	return await flight()

## A blast at `offset` from the feet of someone standing still.
func blast(offset: Vector3) -> Dictionary:
	await fresh()
	me.detonate_frag(me.global_position+offset)
	return await flight()

func run() -> void:
	game = Game.new()
	root.add_child(game)
	game._host("Grenade jumps",4,Matches.ORIGINAL,"Death Match",1)
	game.set_physics_process(false)
	me = game.actors.get_node("1")
	foe = game.actors.get_node("-1")
	for p in [me,foe]:
		p.set_physics_process(false)
		for child in p.get_children():
			if child is Game.BotBrain: child.set_physics_process(false)
	for i in 3: await physics_frame

	await fresh()
	me.jump_queued = true
	var plain := await flight()
	await fresh()
	me.jump_queued = true
	await tick()
	me.explode(SPOT*Vector3(1,0,1)+Vector3.UP*.08,Vector3.UP)
	var rocket := await flight()
	print("Jump %.2f m, rocket jump %.2f m" % [plain.top,rocket.top])
	for sticky in [false,true]:
		var kind := "sticky" if sticky else "frag"
		for lead in [-1.0,0.0,STEP,.1,.2,.3,.4,.5,.75,1.0]:
			var r := await thrown(sticky,lead)
			print("%-6s %s: %.2f m for %.0f" % [kind,"standing" if lead < 0 else "jump %.2f s before" % lead,r.top,r.cost])
			expect(me.alive and r.cost > 5 and r.cost < 40,"%s %.2f: cost %.0f" % [kind,lead,r.cost])
			expect(r.top < plain.top*3 and r.top < rocket.top*.5,"%s %.2f: climbed %.2f m" % [kind,lead,r.top])
			if lead >= .1 and lead <= .5: expect(r.top > plain.top*1.7,"%s %.2f: only climbed %.2f m" % [kind,lead,r.top])

	# Only a grenade beneath you lifts.
	var under := await blast(Vector3(0,.12,0))
	expect(under.top > 2,"a blast underfoot lifted %.2f m" % under.top)
	var beside := await blast(Vector3(3,.95,0))
	expect(beside.top < .1 and beside.cost > 0,"a grenade beside you lifted %.2f m" % beside.top)
	var above := await blast(Vector3(0,2.5,0))
	expect(above.top < .1,"a grenade overhead lifted %.2f m" % above.top)

	# Without a shield a full bar of health survives one.
	await fresh()
	me.shield = 0
	me.detonate_frag(me.global_position+Vector3.UP*.12)
	expect(me.alive,"one grenade killed its unshielded owner")
	# A late blast breaks the fall and still lifts, and never slows a faster climb.
	await fresh()
	me.global_position.y = 1.5
	me.velocity.y = -6
	me.detonate_frag(SPOT*Vector3(1,0,1)+Vector3.UP*.12)
	expect(me.velocity.y > 3,"falling into a blast left %.1f m/s" % me.velocity.y)
	me.velocity.y = 15
	me.detonate_frag(me.global_position)
	expect(is_equal_approx(me.velocity.y,15),"a blast slowed a rocket jump")

	# Someone else's grenade is as deadly as ever, and lifts nobody.
	await fresh()
	foe.detonate_frag(me.global_position+Vector3.UP*.12)
	expect(me.shield == 0 and me.health == 40,"an enemy's grenade no longer strips the shield")
	expect((await flight()).top < .1,"an enemy's grenade lifted someone")

	game.queue_free()
	# Audio playback is released on the mix thread, which fixed-FPS runs would outpace.
	var mix_until := Time.get_ticks_msec()+200
	while Time.get_ticks_msec() < mix_until: await process_frame
	for failure in failures: printerr(failure)
	print("Grenade jumps: ",failures.size()," failures")
	quit(int(not failures.is_empty()))
