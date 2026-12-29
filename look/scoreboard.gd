extends Control
## Match scoreboard: a spaced-caps header with the mode and map, team score cards on the left,
## and a roster table of team-tinted rows on the right.

const UI = preload("res://look/ui.gd")
const RED_ROW := Color("#9c3a24")
const BLUE_ROW := Color("#2f639c")
const FREE_ROW := Color("#25475a")
const COLUMNS := ["SCORE","KILLS","DEATHS","K/D"]
const COLUMN_WIDTH := 86.0

var game

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _process(_delta: float) -> void:
	if visible:
		queue_redraw()

## Draws text with extra space between letters and returns its width.
func spaced(at: Vector2, value: String, font_size: int, color: Color, spacing: float, bold := true) -> float:
	var x := at.x
	for letter in value:
		UI.text(self,Vector2(x,at.y),letter,font_size,color,HORIZONTAL_ALIGNMENT_LEFT,-1,bold)
		x += UI.text_width(letter,font_size,bold) + spacing
	return x - at.x - spacing

func spaced_width(value: String, font_size: int, spacing: float, bold := true) -> float:
	var width := 0.0
	for letter in value:
		width += UI.text_width(letter,font_size,bold) + spacing
	return width - spacing

func hexagon(center: Vector2, radius: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in 6:
		points.append(center + Vector2.from_angle(TAU*i/6.0 + PI/6.0)*radius)
	return points

func ring(center: Vector2, radius: float, width: float, color: Color) -> void:
	var points := hexagon(center,radius)
	points.append(points[0])
	draw_polyline(points,color,width,true)

func team_row(team: int) -> Color:
	return RED_ROW if team == 0 else (BLUE_ROW if team == 1 else FREE_ROW)

func team_name(team: int) -> String:
	return "RED" if team == 0 else "BLUE"

func goal_text(mode: String) -> String:
	match mode:
		"Team Death Match": return "50 KILLS TO WIN"
		"Capture the Flag": return "3 CAPTURES TO WIN"
		"Oddball": return "60 POINTS TO WIN"
	return "25 KILLS TO WIN"

static func ordinal(place: int) -> String:
	if place % 100 in [11,12,13]:
		return "%dTH" % place
	return "%d%s" % [place,["TH","ST","ND","RD","TH","TH","TH","TH","TH","TH"][place % 10]]

## A team emblem: a stacked chevron for red, a split diamond for blue.
func emblem(center: Vector2, team: int, size: float, color: Color) -> void:
	if team == 0:
		for step: float in [-.3,.25]:
			var y := center.y + step*size
			draw_colored_polygon(PackedVector2Array([
				Vector2(center.x-size*.5,y+size*.22),Vector2(center.x,y-size*.22),Vector2(center.x+size*.5,y+size*.22),
				Vector2(center.x+size*.5,y+size*.42),Vector2(center.x,y),Vector2(center.x-size*.5,y+size*.42)]),color)
	elif team == 1:
		for side in [-1,1]:
			draw_colored_polygon(PackedVector2Array([
				Vector2(center.x+side*size*.06,center.y-size*.5),Vector2(center.x+side*size*.46,center.y),
				Vector2(center.x+side*size*.06,center.y+size*.5)]),color)
	else:
		draw_colored_polygon(hexagon(center,size*.42),color)

func _draw() -> void:
	if game == null:
		return
	var scale_factor := clampf(minf(size.x/1100.0,size.y/650.0),.70,1.65)
	draw_set_transform(Vector2.ZERO,0,Vector2.ONE*scale_factor)
	var bounds := size/scale_factor
	draw_rect(Rect2(Vector2.ZERO,bounds),Color(.01,.03,.05,.72))
	var me: int = game.multiplayer.get_unique_id()
	var mode: String = game.mode
	var finished: bool = game.round_end > 0
	var teamed: bool = mode in ["Team Death Match","Capture the Flag"]

	# Header: hex emblem, MODE · MAP in spaced capitals, and the win condition beneath a long rule.
	var head := Vector2(46,40)
	ring(head+Vector2(30,34),29,4.5,UI.GLOW)
	ring(head+Vector2(30,34),17,4.0,UI.GLOW)
	draw_colored_polygon(hexagon(head+Vector2(30,34),6),UI.GLOW)
	var title_x := head.x + 80
	var x := title_x + spaced(Vector2(title_x,head.y+38),mode.to_upper(),30,UI.GLOW,6)
	draw_rect(Rect2(x+14,head.y+24,5,5),Color(UI.GLOW,.8))
	x += 32
	x += spaced(Vector2(x,head.y+38),String(game.map_name).to_upper(),30,UI.ICE,6,false)
	draw_line(Vector2(title_x,head.y+50),Vector2(bounds.x-46,head.y+50),Color(UI.GLOW,.45),1.2)
	var subtitle := "ROUND COMPLETE" if finished else goal_text(mode)
	x = title_x + spaced(Vector2(title_x,head.y+74),subtitle,15,Color(UI.GLOW,.85),4,false)
	draw_rect(Rect2(x+14,head.y+65,4,4),Color(UI.GLOW,.7))
	spaced(Vector2(x+32,head.y+74),"NO TIME LIMIT" if game.custom.is_empty() else "NO TIME LIMIT   /   CUSTOM WEAPONS",15,Color(UI.GLOW,.85),4,false)

	# Roster, grouped by team and ranked by score, then kills.
	var scores: Dictionary = game.scores
	var stats: Dictionary = game.stats
	var ranking := scores.keys()
	ranking.sort_custom(func(a, b):
		if scores[a] != scores[b]: return scores[a] > scores[b]
		return Vector2i(stats.get(a,Vector2i.ZERO)).x > Vector2i(stats.get(b,Vector2i.ZERO)).x)
	var groups: Array = []
	if teamed:
		var order := [0,1] if game.team_scores[0] >= game.team_scores[1] else [1,0]
		for team in order:
			groups.append({"team": team, "ids": ranking.filter(func(id): return game.teams.get(id,-1) == team)})
	else:
		groups.append({"team": -1, "ids": ranking})

	var table_right := bounds.x - 46
	var table_left := maxf(bounds.x*.37,380.0)
	var stats_left := table_right - COLUMNS.size()*COLUMN_WIDTH
	var rows := ranking.size()
	var row_h := clampf((bounds.y - 300.0) / maxf(rows,1), 22.0, 30.0)
	var block_gap := 16.0
	var table_h := rows*row_h + (groups.size()-1)*block_gap
	var top := maxf(205.0, (bounds.y - table_h)*.55)
	for i in COLUMNS.size():
		var column_x := stats_left + i*COLUMN_WIDTH
		var label: String = COLUMNS[i]
		if i == 0 and mode == "Capture the Flag": label = "CAPTURES"
		elif i == 0 and mode == "Oddball": label = "SKULL"
		spaced(Vector2(column_x + (COLUMN_WIDTH-spaced_width(label,13,1.5))*.5,top-14),label,13,UI.GLOW,1.5)

	var y := top
	var block_tops: Array[float] = []
	for group in groups:
		var team: int = group.team
		var base := team_row(team)
		draw_line(Vector2(table_left-6,y-4),Vector2(table_right,y-4),Color(UI.GLOW,.65),1.2)
		block_tops.append(y)
		var place := 1
		for id in group.ids:
			var mine: bool = id == me
			var row := Rect2(table_left,y,table_right-table_left,row_h-2)
			var fill := base.lerp(Color.WHITE,.08) if mine else base
			draw_rect(row,Color(fill,.82))
			# Alternate stat columns are lighter, like the cells of a ledger.
			for i in COLUMNS.size():
				if i % 2 == 0:
					draw_rect(Rect2(stats_left+i*COLUMN_WIDTH,y,COLUMN_WIDTH,row_h-2),Color(fill.lerp(Color.WHITE,.14),.82))
			if mine:
				draw_rect(Rect2(table_left-6,y,3,row_h-2),UI.GLOW)
				draw_colored_polygon(PackedVector2Array([
					Vector2(table_left-20,y+row_h*.5-6),Vector2(table_left-12,y+row_h*.5-1),Vector2(table_left-20,y+row_h*.5+4)]),UI.GLOW)
			var mid := y + row_h*.5 + 5
			if not teamed or place == 1:
				UI.text(self,Vector2(table_left+8,mid+1),str(place),17,UI.GLOW,HORIZONTAL_ALIGNMENT_CENTER,20,true)
			draw_colored_polygon(PackedVector2Array([
				Vector2(table_left+44,y+row_h*.5-7),Vector2(table_left+51,y+row_h*.5),
				Vector2(table_left+44,y+row_h*.5+7),Vector2(table_left+37,y+row_h*.5)]),Color(UI.GLOW,.55 if not mine else .95))
			UI.text(self,Vector2(table_left+62,mid),game._player_name(id),16,UI.GLOW if mine else Color("#e9f4f2"),HORIZONTAL_ALIGNMENT_LEFT,stats_left-table_left-70,true)
			var tally: Vector2i = stats.get(id,Vector2i.ZERO)
			var values := [str(scores[id]),str(tally.x),str(tally.y),"%.1f" % (float(tally.x)/maxf(tally.y,1))]
			for i in values.size():
				UI.text(self,Vector2(stats_left+i*COLUMN_WIDTH,mid+1),values[i],17,Color("#eef8f8"),HORIZONTAL_ALIGNMENT_CENTER,COLUMN_WIDTH,true)
			y += row_h
			place += 1
		draw_line(Vector2(table_left-6,y+2),Vector2(table_right,y+2),Color(UI.GLOW,.4),1.0)
		y += block_gap

	# Score cards on the left: one per team, or the local player's standing in free-for-all.
	var card_w := minf(table_left - 120, 300.0)
	var card_h := 54.0
	var cards: Array = []
	if teamed:
		for group in groups:
			cards.append({"team": group.team, "name": team_name(group.team), "score": game.team_scores[group.team],
				"mine": game.teams.get(me,-1) == group.team})
	else:
		var place := ranking.find(me) + 1
		cards.append({"team": -1, "name": "YOU", "score": scores.get(me,0), "mine": true, "badge": ordinal(maxi(place,1))})
		if place != 1 and not ranking.is_empty():
			cards.push_front({"team": -1, "name": String(game._player_name(ranking[0])).to_upper(), "score": scores[ranking[0]], "mine": false, "badge": "1ST"})
	var card_top := (block_tops[0] + y - block_gap)*.5 - (cards.size()*(card_h+18) - 18)*.5
	for i in cards.size():
		var card: Dictionary = cards[i]
		var at := Vector2(78,card_top + i*(card_h+18))
		var base := team_row(card.team)
		if card.mine:
			draw_colored_polygon(PackedVector2Array([Vector2(46,at.y+card_h*.5-6),Vector2(54,at.y+card_h*.5),Vector2(46,at.y+card_h*.5+6)]),UI.GLOW)
		if teamed:
			UI.text(self,Vector2(58,at.y+card_h*.5+6),str(i+1),16,Color(UI.GLOW,.8),HORIZONTAL_ALIGNMENT_CENTER,16,true)
		draw_rect(Rect2(at,Vector2(card_w,card_h)),Color(base,.88))
		draw_rect(Rect2(at,Vector2(4,card_h)),base.lerp(Color.WHITE,.45))
		draw_rect(Rect2(at+Vector2(4,0),Vector2(card_h,card_h)),Color(base.darkened(.35),.95))
		if card.has("badge"):
			UI.text(self,Vector2(at.x+4,at.y+card_h*.5+7),card.badge,18,UI.GLOW,HORIZONTAL_ALIGNMENT_CENTER,card_h,true)
		else:
			emblem(at+Vector2(4+card_h*.5,card_h*.5),card.team,card_h*.5,Color("#eef8f8"))
		var score_w := 82.0
		draw_rect(Rect2(at.x+card_w-score_w,at.y,score_w,card_h),Color(base.lerp(Color.WHITE,.16),.95))
		spaced(Vector2(at.x+card_h+18,at.y+card_h*.5+8),card.name,21,Color("#eef8f8"),3,true)
		UI.text(self,Vector2(at.x+card_w-score_w,at.y+card_h*.5+9),str(card.score),25,Color("#f4fbfb"),HORIZONTAL_ALIGNMENT_CENTER,score_w,true)
