extends SceneTree
## godot --headless --path . --script res://tests/match_presentation.gd

const Game = preload("res://main.gd")
const Matches = preload("res://match_options.gd")
const Medals = preload("res://player/medals.gd")
var failures: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func expect(ok: bool, message: String) -> void:
	if not ok: failures.append(message)

func check_medals() -> void:
	var medals := Medals.new()
	var clips := {}
	for tier in range(1,12):
		var won := medals.record(1,1,tier+1,"sniper",tier*Medals.MULTI_WINDOW_MS)
		var best: Dictionary = won.back()
		if tier == 1:
			expect(best.title == "FIRST STRIKE" and not best.has("voice"),"Single kill triggered a call")
		elif tier <= 10:
			expect(best.cell == tier-2,"Wrong star count at %d" % tier)
			var voice: AudioStream = best.voice
			expect(voice != null and voice.get_length() > 1 and not clips.has(voice),"Missing or duplicate voice at %d" % tier)
			clips[voice] = true
		else:
			expect(best.cell == 8 and best.voice == null and best.title.ends_with("×11"),"Overflow repeated the final call")
	medals.record(1,1,2,"br",12*Medals.MULTI_WINDOW_MS+1)
	expect(medals.chain == 1,"Expired multikill continued")
	medals.record(1,2,1,"br",12*Medals.MULTI_WINDOW_MS+2)
	expect(medals.chain == 0 and medals.spree == 0,"Death preserved a chain")

func check_announcer(game: Game) -> void:
	game._host("Callout test",2,Matches.ORIGINAL,"Death Match")
	var hud = game.actors.get_node("1").hud
	game.announcer.stop()
	game._show_kill(2,3,"br")
	game._show_kill(2,4,"br")
	game._show_kill(1,2,"br")
	expect(not game.announcer.playing,"Called another player's chain or a single kill")
	game._show_kill(1,3,"sniper")
	var double := load("res://player/audio/announcer/double_kill.wav")
	expect(game.announcer.playing and game.announcer.stream == double,"Missing Double Kill")
	expect(hud.medal_queue.back().title == "DOUBLE KILL","Weapon award obscured multikill")
	game._show_kill(1,4,"br")
	expect(game.pending_call == load("res://player/audio/announcer/triple_kill.wav"),"Missing Triple Kill")
	game._show_kill(1,5,"br")
	expect(game.announcer.stream == double,"Rapid kill interrupted the playing call")
	game.announcer.stop()
	game.announcer.finished.emit()
	expect(game.announcer.playing and game.announcer.stream == load("res://player/audio/announcer/quad_kill.wav"),"Queued calls piled up")
	game._show_kill(1,6,"br")
	game._leave()
	expect(not game.announcer.playing and not game.pending_call,"Call survived exit")

func run() -> void:
	var game := Game.new()
	root.add_child(game)
	check_medals()
	check_announcer(game)
	await process_frame
	for map_name in Matches.MAPS:
		for mode in Matches.modes(map_name):
			game._host("Presentation test",2,map_name,mode)
			expect(game.connected,"Host failed")
			if not game.connected: break
			var path := Matches.announcement(mode)
			expect(game.announcer.playing and game.announcer.stream == load(path),"Missing start call for "+mode)
			game.announcer.stop()
			game._score_update(game.scores,game.team_scores,false)
			expect(not game.announcer.playing,"Roster or score replayed announcement")
			if mode == "Oddball":
				var objective = game.objectives
				var hud = game.oddball_hud
				var pilot = game.actors.get_node("1")
				pilot.position = objective.homes[0]
				objective.tick(.01)
				hud.update_status(game)
				expect(hud.headline == "SKULL TAKEN" and hud.held_locally,"Local pickup feedback")
				objective.release(1)
				expect(hud.headline == "SKULL DROPPED" and "SKULL TAKEN" in hud.previous,"Drop feedback and recent pickup")
				pilot.position = game.arena.spawns[0].origin
				var drop: Transform3D = objective.loose_skull.transform
				var rolled := false
				for frame in 80:
					await physics_frame
					var current := Transform3D(objective.skull_basis,objective.spots[0])
					if current.origin.distance_to(drop.origin) > .65 and current.basis.get_rotation_quaternion().angle_to(drop.basis.get_rotation_quaternion()) > .4:
						rolled = true
				expect(rolled,"Dropped skull failed to travel and rotate")
				objective.tick(19.0)
				expect(hud.headline == "SKULL RETURNED","Timed return feedback")
				for second in 50: game._objective_point(1)
				expect(hud.headline == "10 SECONDS TO WIN","Missing scoring milestone")
				for second in 10: game._objective_point(1)
				expect(game.summary.begins_with("YOU WON ODDBALL"),"Missing winner")
			else:
				game._score_update(game.scores,game.team_scores,true)
			game._score_update(game.scores,game.team_scores,false)
			expect(game.announcer.playing,"Missing next-round call for "+mode)
			expect(game.oddball_hud.headline.is_empty(),"Event survived round restart")
			game._leave()
			expect(not game.announcer.playing,"Call continued in menu")
			await process_frame
	game.queue_free()
	# Audio playback is released on the mix thread, including in fixed-FPS runs.
	var mix_until := Time.get_ticks_msec()+200
	while Time.get_ticks_msec() < mix_until: await process_frame
	for failure in failures: printerr(failure)
	print("Match presentation: ",failures.size()," failures")
	quit(int(not failures.is_empty()))
