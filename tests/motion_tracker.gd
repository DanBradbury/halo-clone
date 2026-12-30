extends SceneTree
## Who the motion tracker shows, and which steps can be heard.
## godot --headless --fixed-fps 60 --path . --script res://tests/motion_tracker.gd

const Game = preload("res://main.gd")
const Pilot = preload("res://player.gd")
const Bots = preload("res://bots.gd")
const Tracker = preload("res://player/motion_tracker.gd")
var failures: Array[String] = []
var steps := 0
var landings := 0
var game: Game
var me: Pilot
var other: Pilot

func _initialize() -> void:
	run.call_deferred()

func expect(ok: bool, message: String) -> void:
	if not ok: failures.append(message)

func frames(count: int) -> void:
	for i in count: await physics_frame

## Moves the other player for just under two seconds, and says how it looked and sounded.
func move(wish: Vector2, flags: int, jump := false) -> Dictionary:
	other.wish = Vector2.ZERO
	other.flags = flags
	other.velocity = Vector3.ZERO
	other.global_position = me.global_position+Vector3(0,.02,-8)
	await frames(80)
	me.hud.tracker.blips.clear()
	steps = 0
	landings = 0
	var seen := 0
	other.wish = wish
	if jump: other.jump_queued = true
	for i in 110:
		var before := other.step_clock
		await physics_frame
		# The clock wraps round as each step sounds.
		if before > .8 and other.step_clock < .2: steps += 1
		me.hud.tracker.tick(1.0/60.0,me,[me,other])
		if me.hud.tracker.blips.has(other.peer_id): seen += 1
	return {"seen": seen, "steps": steps, "landings": landings, "trim": other.step_trim()}

func run() -> void:
	game = Game.new()
	root.add_child(game)
	game._host("Tracker test",4,game.Matches.ORIGINAL,"Death Match")
	game._add_peer(-7,"Mover")
	me = game.actors.get_node("1")
	other = game.actors.get_node("-7")
	other.get_children().filter(func(node): return node is Bots).map(func(node): node.free())
	for actor in [me,other]: actor.set_process_unhandled_input(false)
	# A flat stretch of its own, away from the map.
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(80,1,80)
	floor_body.add_child(shape)
	floor_body.position = Vector3(300,39.5,300)
	root.add_child(floor_body)
	me.global_position = Vector3(300,40.02,300)
	me.rotation.y = 0
	other.avatar.landed.connect(func(): landings += 1)
	await frames(5)

	var run_result := await move(Vector2(1,0),0)
	expect(run_result.seen > 75,"A runner was missing from the tracker: %s" % run_result)
	expect(run_result.steps >= 4 and run_result.steps <= 5 and run_result.trim == 0.0,"A run should have a loud step a little under three times a second: %s" % run_result)
	var walk := await move(Vector2(1,0),Pilot.S_WALK)
	expect(walk.seen == 0,"Walking showed on the tracker: %s" % walk)
	expect(walk.steps >= 2 and walk.steps < run_result.steps and walk.trim < -10.0 and is_finite(walk.trim),"Walking should be faint and slower than a run: %s" % walk)
	var nudge := await move(Vector2(.5,0),0)
	expect(nudge.seen == 0,"Half stick showed on the tracker: %s" % nudge)
	var crouch := await move(Vector2(1,0),Pilot.S_CROUCH)
	expect(crouch.seen == 0 and crouch.trim == -INF,"Crouching gave the player away: %s" % crouch)
	var still := await move(Vector2.ZERO,0)
	expect(still.seen == 0 and still.steps == 0 and still.landings == 0,"Standing still gave the player away: %s" % still)
	var hop := await move(Vector2.ZERO,0,true)
	expect(hop.seen > 0 and hop.landings == 1,"A jump should show and land audibly once: %s" % hop)
	print("run ",run_result," walk ",walk," half stick ",nudge," crouch ",crouch," still ",still," jump ",hop)

	check_dial()
	for message in failures: push_error(message)
	print("Motion tracker: %d failures" % failures.size())
	game._leave()
	game.queue_free()
	# Audio playback is released on the mix thread, including in fixed-FPS runs.
	var mix_until := Time.get_ticks_msec()+200
	while Time.get_ticks_msec() < mix_until: await process_frame
	quit(int(not failures.is_empty()))

func check_dial() -> void:
	var tracker := Tracker.new()
	var at := me.global_position
	for turn in 8:
		me.rotation.y = TAU*turn/8.0
		expect(Tracker.place(me,at-me.global_basis.z*10.0).is_equal_approx(Vector2(0,-10.0/Tracker.RANGE)),"Ahead is not up after turning")
		expect(Tracker.place(me,at+me.global_basis.x*10.0).is_equal_approx(Vector2(10.0/Tracker.RANGE,0)),"Right is not right after turning")
	me.rotation.y = 0
	other.velocity = Vector3(Pilot.RUN,0,0)
	other.global_position = at+Vector3(Tracker.RANGE+1,0,0)
	tracker.tick(.1,me,[me,other])
	expect(tracker.blips.is_empty(),"A runner out of range was shown")
	other.global_position = at+Vector3(9,0,0)
	tracker.tick(.1,me,[me,other])
	expect(tracker.blips.size() == 1 and not tracker.blips[-7].friend,"A runner in range was not shown as an enemy")
	# Slowing down leaves a fading dot behind, which must not follow them.
	other.velocity = Vector3(Pilot.WALK,0,0)
	other.global_position = at+Vector3(9,0,4)
	tracker.tick(.1,me,[me,other])
	expect(tracker.blips[-7].at.is_equal_approx(at+Vector3(9,0,0)),"The dot followed a player who had slowed down")
	for i in 10: tracker.tick(.1,me,[me,other])
	expect(tracker.blips.is_empty(),"The dot never faded")
	other.velocity = Vector3(Pilot.RUN,0,0)
	me.team = 0
	other.team = 0
	tracker.tick(.1,me,[me,other])
	expect(tracker.blips[-7].friend,"A teammate was shown as an enemy")
	other.alive = false
	tracker.tick(.1,me,[me,other])
	expect(tracker.blips.is_empty(),"A dead player stayed on the tracker")
	other.alive = true
	me.alive = false
	tracker.tick(.1,me,[me,other])
	expect(tracker.blips.is_empty(),"The tracker worked while dead")
	me.alive = true
