extends Control
## Match scoreboard, in the lines and light of the HUD: the mode and map along the top, a large version of the HUD's
## score corner on the left, and the roster on the right.

const UI = preload("res://look/ui.gd")
const Style = preload("res://look/hud_style.gd")
const Widgets = preload("res://menu/widgets.gd")
const Matches = preload("res://match_options.gd")
const COLUMNS := ["SCORE","KILLS","DEATHS","K/D"]
const COLUMN_WIDTH := 78.0
const WHITE := Color("#effaff")
const RIVAL := Color("#ffb48f")

var game

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _process(_delta: float) -> void:
	if visible:
		queue_redraw()

func words(at: Vector2, value: String, font_size: int, color: Color, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0, bold := false) -> void:
	Style.text(self,at,value,font_size,color,align,width,bold)

## Text in one of the menu's own cuts of the typeface. Returns its width.
func lettering(cut: Font, at: Vector2, value: String, font_size: int, color: Color) -> float:
	draw_string_outline(cut,at+Vector2(0,.8),value,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,5,Color(Style.SHADE,.62*color.a))
	draw_string(cut,at,value,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,color)
	return cut.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x

static func side_tint(team: int) -> Color:
	return UI.RED_TEAM if team == 0 else (UI.BLUE_TEAM if team == 1 else Style.LINE)

func team_name(team: int) -> String:
	return "RED" if team == 0 else "BLUE"

static func goal(mode: String) -> int:
	return {"Team Death Match": 50,"Capture the Flag": 3,"Oddball": 60,Matches.HILL: 150}.get(mode,25)

static func goal_text(mode: String) -> String:
	return "%d %s TO WIN" % [goal(mode),{"Capture the Flag": "CAPTURES","Oddball": "POINTS",Matches.HILL: "POINTS"}.get(mode,"KILLS")]

static func ordinal(place: int) -> String:
	if place % 100 in [11,12,13]:
		return "%dTH" % place
	return "%d%s" % [place,["TH","ST","ND","RD","TH","TH","TH","TH","TH","TH"][place % 10]]

## A band with one colour at its left end and another at its right.
func band(rect: Rect2, left: Color, right: Color) -> void:
	draw_polygon(PackedVector2Array([rect.position,Vector2(rect.end.x,rect.position.y),rect.end,Vector2(rect.position.x,rect.end.y)]),PackedColorArray([left,right,right,left]))

## Shortens a name that does not fit.
func fitted(value: String, font_size: int, room: float) -> String:
	while value.length() > 1 and Style.text_width(value,font_size,true) > room: value = value.left(-1)
	return value

func _draw() -> void:
	if game == null:
		return
	var scale_factor := clampf(minf(size.x/1100.0,size.y/650.0),.70,1.65)
	draw_set_transform(Vector2.ZERO,0,Vector2.ONE*scale_factor)
	var bounds := size/scale_factor
	draw_rect(Rect2(Vector2.ZERO,bounds),Color(Style.SHADE,.70))
	Style.sill(self,bounds)
	var me: int = game.multiplayer.get_unique_id()
	var mode: String = game.mode
	var finished: bool = game.round_end > 0
	var teamed: bool = mode in Matches.TEAMS
	var margin := Style.MARGIN
	var right := bounds.x-margin

	# Header: the mode and map over a line of light that steps up behind them, and what it takes to win.
	Widgets.Mark.emblem(self,Vector2(margin+25,66),25)
	var x := margin+68
	x += lettering(Style.title_font(),Vector2(x,72),mode.to_upper(),29,WHITE)
	Style.glow_line(self,PackedVector2Array([Vector2(x+15,73),Vector2(x+23,50)]),Color(Style.LINE,.8),1.3)
	x += 38
	x += lettering(Style.title_font(),Vector2(x,72),String(game.map_name).to_upper(),29,Style.LINE)
	Style.fading_line(self,PackedVector2Array([Vector2(margin+40,84),Vector2(x+14,84),Vector2(x+34,62),Vector2(right+40,62)]),Color(Style.LINE,.75),.10)
	var subtitle := "ROUND COMPLETE" if finished else goal_text(mode)
	x = margin+68
	x += lettering(Style.caption_font(),Vector2(x,104),subtitle,14,UI.HEALTH if finished else Style.GLOW)
	lettering(Style.caption_font(),Vector2(x+14,104),"|   NO TIME LIMIT" if game.custom.is_empty() else "|   NO TIME LIMIT   |   CUSTOM WEAPONS",14,Color(Style.GLOW,.75))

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

	var table_left := maxf(bounds.x*.37,370.0)
	var stats_left := right-COLUMNS.size()*COLUMN_WIDTH
	var rows := ranking.size()
	var block_gap := 16.0
	var row_h := clampf((bounds.y-250.0)/maxf(rows,1),20.0,31.0)
	var table_h := rows*row_h+(groups.size()-1)*block_gap
	var top := maxf(168.0,(bounds.y-table_h)*.42)
	for i in COLUMNS.size():
		var heading: String = COLUMNS[i]
		if i == 0 and mode == "Capture the Flag": heading = "CAPTURES"
		elif i == 0 and mode == "Oddball": heading = "SKULL"
		elif i == 0 and mode == Matches.HILL: heading = "HILL TIME"
		words(Vector2(stats_left+i*COLUMN_WIDTH-10,top-12),heading,12,Style.LINE,HORIZONTAL_ALIGNMENT_CENTER,COLUMN_WIDTH+20,true)
	var y := top
	for group in groups:
		var tint := side_tint(group.team)
		var height: float = group.ids.size()*row_h
		Style.haze(self,Rect2(table_left-90,y-50,right-table_left+180,height+100),Color(Style.SHADE,.50))
		var place := 1
		for id in group.ids:
			_player(Rect2(table_left,y,right-table_left,row_h-2),stats_left,id,place if not teamed or place == 1 else 0,tint,id == me)
			y += row_h
			place += 1
		# One line of the side's colour ties its players together.
		if height > 0: Style.glow_line(self,PackedVector2Array([Vector2(table_left,y-height),Vector2(table_left,y-2)]),tint,1.6)
		y += block_gap

	# Where the match stands, as in the corner of the HUD.
	var cards: Array = []
	if teamed:
		for group in groups:
			cards.append({"team": group.team, "name": team_name(group.team), "score": game.team_scores[group.team], "mine": game.teams.get(me,-1) == group.team, "badge": ""})
	else:
		var place := ranking.find(me) + 1
		cards.append({"team": -1, "name": "YOU", "score": scores.get(me,0), "mine": true, "badge": ordinal(maxi(place,1))})
		if place != 1 and not ranking.is_empty():
			cards.push_front({"team": -1, "name": String(game._player_name(ranking[0])).to_upper(), "score": scores[ranking[0]], "mine": false, "badge": "1ST"})
	for i in cards.size(): _card(Rect2(margin,top+i*58,minf(table_left-margin-58,300.0),50),cards[i],goal(mode))

func _player(row: Rect2, stats_left: float, id: int, place: int, tint: Color, mine: bool) -> void:
	var middle := row.position.y+row.size.y*.5
	var deep := tint.darkened(.35)
	draw_rect(row,Color(.01,.045,.065,.66))
	band(row,Color(deep,.62 if mine else .34),Color(deep,.34 if mine else .12))
	if mine:
		for edge: float in [row.position.y,row.end.y]: draw_line(Vector2(row.position.x,edge),Vector2(row.end.x,edge),Color(tint.lerp(Color.WHITE,.5),.85),1.1,true)
		draw_colored_polygon(PackedVector2Array([Vector2(row.position.x-7,middle),Vector2(row.position.x-15,middle-5),Vector2(row.position.x-15,middle+5)]),Style.GLOW)
	var small := row.size.y < 24
	var font_size := 14 if small else 16
	var base := middle+font_size*.36
	if place > 0: words(Vector2(row.position.x+8,base),str(place),font_size,Style.GLOW if place == 1 else Color(Style.GLOW,.75),HORIZONTAL_ALIGNMENT_CENTER,24,true)
	words(Vector2(row.position.x+42,base),fitted(game._player_name(id),font_size,stats_left-row.position.x-50),font_size,Color.WHITE if mine else tint.lerp(WHITE,.72),HORIZONTAL_ALIGNMENT_LEFT,-1,true)
	var tally: Vector2i = game.stats.get(id,Vector2i.ZERO)
	var values := [str(game.scores[id]),str(tally.x),str(tally.y),"%.1f" % (float(tally.x)/maxf(tally.y,1))]
	for i in values.size():
		words(Vector2(stats_left+i*COLUMN_WIDTH,base),values[i],font_size+(1 if i == 0 else 0),Color.WHITE if i == 0 or mine else Color(Style.GLOW,.82),HORIZONTAL_ALIGNMENT_CENTER,COLUMN_WIDTH,i == 0 or mine)

func _card(rect: Rect2, card: Dictionary, needed: int) -> void:
	var tint := side_tint(card.team) if card.team >= 0 or card.mine else RIVAL
	var cell := rect.size.y+4
	var open := Rect2(rect.position,rect.size-Vector2(cell,0))
	Style.haze(self,rect.grow_individual(50,30,50,30),Color(Style.SHADE,.45))
	# It fills with the side's colour as that side closes in on the win.
	draw_rect(open,Color(.02,.06,.09,.62))
	var filled := clampf(float(card.score)/needed,0,1)*open.size.x
	if filled > 0: band(Rect2(open.position,Vector2(filled,open.size.y)),Color(tint,.16),Color(tint,.50))
	draw_rect(Rect2(open.end.x,rect.position.y,cell,rect.size.y),Color(tint.darkened(.35),.62 if card.mine else .42))
	for x: float in [rect.position.x,open.end.x,rect.end.x]: Style.glow_line(self,PackedVector2Array([Vector2(x,rect.position.y),Vector2(x,rect.end.y)]),Color(tint,.95),1.5)
	var middle := rect.position.y+rect.size.y*.5
	var score := str(card.score)
	words(Vector2(open.position.x,middle+11),score,31,Style.GLOW,HORIZONTAL_ALIGNMENT_RIGHT,open.size.x-14,true)
	words(Vector2(open.position.x+16,middle+7),fitted(card.name,20,open.size.x-Style.text_width(score,31,true)-42),20,tint.lerp(Color.WHITE,.25),HORIZONTAL_ALIGNMENT_LEFT,-1,true)
	var hub := Vector2(open.end.x+cell*.5,middle)
	if card.team >= 0: Style.emblem(self,hub,card.team,25,Style.GLOW)
	else: words(hub+Vector2(-cell*.5,6),card.badge,17,Style.GLOW,HORIZONTAL_ALIGNMENT_CENTER,cell,true)
	if card.mine: draw_colored_polygon(PackedVector2Array([Vector2(rect.end.x+7,middle),Vector2(rect.end.x+16,middle-6),Vector2(rect.end.x+16,middle+6)]),Style.GLOW)
