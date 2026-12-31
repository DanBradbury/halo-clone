extends SceneTree
## Every weapon has a drawing on the HUD, and the score corner is right in every kind of match.

const Game = preload("res://main.gd")
const Pilot = preload("res://player.gd")
const Hud = preload("res://player/hud.gd")
var failures: Array[String] = []

func expect(condition: bool, message: String) -> void:
	if not condition: failures.append(message)

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	for id: String in Pilot.CAPACITY.keys()+["frag_grenade","sticky_grenade"]:
		expect(id in Hud.HUD_ICONS,"No drawing for "+id)
	expect(Vector2(Hud.HUD_ICON_ATLAS.get_size()) == Hud.HUD_ICON_CELL*Vector2(4,ceili(Hud.HUD_ICONS.size()/4.0)),"Drawings do not fit their cells")
	var game := Game.new()
	root.add_child(game)
	for setup: Array in [["The Arena","Death Match"],["The Arena","Team Death Match"],["The Arena","King of the Hill"],["Four Shrines","Oddball"],["Four Shrines","Capture the Flag"]]:
		var mode: String = setup[1]
		game._host("HUD test",4,setup[0],mode,3)
		await physics_frame
		var me = game.actors.get_node("1")
		var hud = me.hud
		if mode in ["Team Death Match","Capture the Flag","King of the Hill"]:
			game.team_scores = [2,1]
			var rows: Array = hud.standing()
			expect(rows.size() == 2 and rows[0].own and rows[0].team == me.team and not rows[1].own,mode+": own side is not first")
			expect(rows[0].score == game.team_scores[me.team] and rows[1].score == game.team_scores[1-me.team],mode+": wrong team scores")
			if mode == "Capture the Flag":
				expect(rows[0].note.is_empty(),"A flag at home is called out")
				game.objectives.holders[me.team] = -1
				expect(hud.standing()[0].note == "FLAG TAKEN","A taken flag is not called out")
				game.objectives.holders[me.team] = 0
			if mode == "King of the Hill":
				expect(rows[0].goal == 150.0 and rows[0].note.is_empty(),"The hill is not played to 150")
				game.objectives.owner_team = 1-me.team
				expect(hud.standing()[1].note == "SCORING" and hud.standing()[0].note.is_empty(),"Nobody can tell who is scoring")
				game.objectives.contested = true
				expect(hud.standing()[1].note == "CONTESTED","A contested hill is not called out")
		else:
			for id: int in game.scores: game.scores[id] = 5 if id == 1 else (9 if id == -2 else 1)
			var rows: Array = hud.standing()
			expect(rows.size() == 2 and rows[0].score == 9 and rows[1].own and rows[1].score == 5,mode+": leader and player are wrong")
			if mode == "Oddball":
				game.objectives.holders[0] = -1
				rows = hud.standing()
				expect(rows[0].own and rows[1].score == 1 and rows[1].skull,"The skull's carrier is not shown")
				game.objectives.holders[0] = 0
		game._leave()
		await process_frame
	game.queue_free()
	await process_frame
	for failure in failures: printerr(failure)
	print("HUD: ",failures.size()," failures")
	quit(int(not failures.is_empty()))
