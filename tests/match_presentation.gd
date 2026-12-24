extends SceneTree
## godot --headless --path . --script res://tests/match_presentation.gd

const Game = preload("res://main.gd")
const Matches = preload("res://match_options.gd")
var failures: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func expect(ok: bool, message: String) -> void:
	if not ok: failures.append(message)

func run() -> void:
	var game := Game.new()
	root.add_child(game)
	for map_name in Matches.MAPS:
		for mode in Matches.modes(map_name):
			game._host("Presentation test",2,map_name,mode)
			expect(game.connected,"Host failed")
			if not game.connected: break
			var path := "res://player/audio/announcer/%s.wav" % str(mode).to_lower().replace(" ","_")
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
