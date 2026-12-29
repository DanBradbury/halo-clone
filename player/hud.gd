extends Control

var actor
var hit_time := 0.0
var hit_kill := false
var damage_time := 0.0
var damage_bearings := {}
var interaction := ""
## Shown under the name of the thing in hand.
var weapon_hint := ""
var toast := ""
var toast_time := 0.0
var kill_feed: Array[Dictionary] = []
## Top of the kill feed, below the grenade panel (and the Oddball card when shown).
var feed_top := 70.0
## The scoreboard takes over the screen while it is open.
var board_open := false
var game
var medals := Medals.new()
var medal_queue: Array[Dictionary] = []
var victim_name := ""
var victim_time := 0.0
var killer_name := ""
var killer_cause := ""
var dead_for := 0.0
# The part of the shield bar that was just lost lingers for a moment before it drains.
var shield_ghost := 80.0
var shield_seen := 80.0
var charging := 0.0
var vignette: ColorRect
var tracker := MotionTracker.new()
const Medals = preload("res://player/medals.gd")
const MotionTracker = preload("res://player/motion_tracker.gd")
const MEDAL_ATLAS := preload("res://player/medals.svg")
const MEDAL_SECONDS := 2.6
const RESPAWN_SECONDS := 2.5
const HitFeedback = preload("res://player/hit_feedback.gd")
const DAMAGE_LIFETIME_MS := 850
const FEED_LIMIT := 5
const FEED_LIFETIME_MS := 6500
const FEED_FADE_MS := 800
const FEED_ICON_ATLAS := preload("res://player/kill_feed_icons.svg")
const FEED_ICON_SIZE := Vector2(48,21)
# Each cause indexes one cell of the horizontal silhouette strip.
const FEED_ICON_CAUSES := ["br","pistol","shotgun","sniper","rocket","sword","frag_grenade","melee","fall","damage","smg","repeater","crystal","turret","gate","sticky_grenade"]
const UI = preload("res://look/ui.gd")
const MINT := UI.ICE
const WHITE := Color("#effaff")
const DIM := Color("#a9c8d4")
const PANEL := UI.FILL_DARK
const NAMES := {"br":"BATTLE RIFLE","pistol":"SIDEARM","shotgun":"SHOTGUN","sniper":"SNIPER RIFLE","rocket":"ROCKET LAUNCHER","sword":"SUPER SWORD","smg":"AUTO SIDEARM","repeater":"ENERGY REPEATER","crystal":"CRYSTAL SEEKER","gate":"PHASE GATE","camo":"CAMOUFLAGE","frags":"FRAG GRENADES","stickies":"STICKY GRENADES","flag":"ENEMY FLAG"}

func add_kill(killer: String, victim: String, cause: String, killer_team: int, victim_team: int) -> void:
	kill_feed.push_front({
		"killer": killer, "victim": victim, "cause": cause,
		"killer_team": killer_team, "victim_team": victim_team,
		"expires": Time.get_ticks_msec() + FEED_LIFETIME_MS
	})
	if kill_feed.size() > FEED_LIMIT:
		kill_feed.pop_back()
	queue_redraw()

## Every kill the server announces passes through here once.
func note_kill(me: int, killer: int, victim: int, killer_label: String, victim_label: String, cause: String, perfect := false) -> AudioStream:
	var voice: AudioStream
	for medal in medals.record(me,killer,victim,cause,Time.get_ticks_msec(),perfect):
		medal.age = 0.0
		medal_queue.append(medal)
		if medal.has("voice"): voice = medal.voice
	while medal_queue.size() > 5: medal_queue.pop_front()
	if victim == me:
		killer_name = "" if killer == me else killer_label
		killer_cause = cause
	elif killer == me:
		victim_name = victim_label
		victim_time = 1.8
	return voice

func clear_kills() -> void:
	kill_feed.clear()
	medal_queue.clear()
	medals.reset_round()
	victim_time = 0.0
	queue_redraw()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vignette = ColorRect.new()
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vignette.show_behind_parent = true
	var edges := ShaderMaterial.new()
	edges.shader = preload("res://look/vignette.gdshader")
	vignette.material = edges
	add_child(vignette)
	vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _tick_state(delta: float) -> void:
	tracker.tick(delta,actor,actor.get_tree().get_nodes_in_group("arena_players"))
	for medal in medal_queue: medal.age += delta
	medal_queue = medal_queue.filter(func(medal): return medal.age < MEDAL_SECONDS)
	victim_time = maxf(victim_time-delta,0)
	dead_for = 0.0 if actor.alive else dead_for+delta
	var rising: bool = actor.shield > shield_seen+.01 and actor.alive
	charging = 1.0 if rising else move_toward(charging,0.0,delta*3.0)
	shield_seen = actor.shield
	shield_ghost = maxf(actor.shield,move_toward(shield_ghost,actor.shield,delta*70.0))
	# Shield state is felt at the edges of the screen; the centre stays clear.
	var level := 0.0
	var tint := Color(1,.13,.07)
	if actor.alive:
		if actor.shield <= 0.0: level = .30+.10*sin(Time.get_ticks_msec()*.009)+(1.0-clampf(actor.health/40.0,0,1))*.22
		elif charging > 0.0:
			tint = Color(.30,.80,1.0)
			level = .24*charging
		if damage_time > 0:
			var hurt := damage_time/.45*(.42 if actor.shield > 0 else .75)
			if hurt > level:
				level = hurt
				tint = Color(1,.13,.07) if actor.shield <= 0 else Color(1,.50,.20)
	var edges: ShaderMaterial = vignette.material
	edges.set_shader_parameter("tint",tint)
	edges.set_shader_parameter("level",level)

func _process(delta: float) -> void:
	var now := Time.get_ticks_msec()
	for sector in damage_bearings.keys():
		if damage_bearings[sector] <= now:
			damage_bearings.erase(sector)
	while not kill_feed.is_empty() and kill_feed.back().expires <= now:
		kill_feed.pop_back()
	hit_time = maxf(hit_time-delta,0)
	damage_time = maxf(damage_time-delta,0)
	toast_time = maxf(toast_time-delta,0)
	if actor: _tick_state(delta)
	visible = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not board_open
	queue_redraw()

func words(p: Vector2, s: String, font_size: int, color: Color, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0, bold := false) -> void:
	UI.text(self,p,s,font_size,color,align,width,bold)

func icon(cause: String, rect: Rect2, tint: Color) -> void:
	if cause == "flag":
		var foot := rect.position+Vector2(rect.size.x*.34,rect.size.y)
		draw_line(foot,foot-Vector2(0,rect.size.y),tint,2.4,true)
		var top := foot-Vector2(-2,rect.size.y)
		var wide := rect.size.y*1.25
		var deep := rect.size.y*.62
		draw_colored_polygon(PackedVector2Array([top,top+Vector2(wide,0),top+Vector2(wide*.74,deep*.5),top+Vector2(wide,deep),top+Vector2(0,deep)]),tint)
		return
	var index := FEED_ICON_CAUSES.find(cause)
	if index < 0:
		return
	var cell_size := FEED_ICON_ATLAS.get_size() / Vector2(FEED_ICON_CAUSES.size(),1)
	draw_texture_rect_region(FEED_ICON_ATLAS,rect,Rect2(Vector2(index*cell_size.x,0),cell_size),tint)

func confirm_hit(killed: bool) -> void:
	# A kill marker is never cut short by the next ordinary hit.
	if hit_kill and hit_time > .12 and not killed: return
	hit_kill = killed
	hit_time = .42 if killed else .2

func show_damage(bearings: int) -> void:
	damage_time = .45
	var expires := Time.get_ticks_msec() + DAMAGE_LIFETIME_MS
	for sector in HitFeedback.BEARING_COUNT:
		if bearings & (1 << sector):
			damage_bearings[sector] = expires

func clear_damage() -> void:
	damage_time = 0.0
	damage_bearings.clear()

func draw_damage_bearings(bounds: Vector2) -> void:
	var center := bounds * .5
	var now := Time.get_ticks_msec()
	for sector: int in damage_bearings:
		# World X/Z maps to screen right/down once the player's yaw is applied.
		var angle: float = sector * TAU / HitFeedback.BEARING_COUNT + actor.global_rotation.y
		var direction := Vector2.from_angle(angle)
		var edge := direction / maxf(absf(direction.x), absf(direction.y))
		var tip := center + edge * (center - Vector2.ONE * 12)
		var base := tip - direction * 17
		var wing := direction.orthogonal() * 25
		var fade := clampf(float(damage_bearings[sector] - now) / 520.0, 0.0, 1.0)
		draw_colored_polygon(PackedVector2Array([tip, base + wing, tip - direction * 8, base - wing]), Color(1,.18,.12,.88 * fade))
		draw_polyline(PackedVector2Array([base + wing, tip, base - wing]), Color(1,.64,.48,fade), 2.0, true)

func feed_name_color(team: int, callsign: String) -> Color:
	if team == 0:
		return UI.RED_TEAM
	if team == 1:
		return UI.BLUE_TEAM
	return MINT if callsign == "YOU" else WHITE

func draw_kill_feed(_bounds: Vector2) -> void:
	# Stacks downward from the top left, under the grenade panel; the newest kill is on top.
	var left := 27.0
	var top := feed_top
	var now := Time.get_ticks_msec()
	for entry in kill_feed:
		var fade := clampf(float(entry.expires - now) / FEED_FADE_MS, 0.0, 1.0)
		var killer: String = entry.killer
		var victim: String = entry.victim
		var cause: String = entry.cause
		var weapon: String = NAMES.get(cause,cause.replace("_"," ").to_upper())
		var killer_width := UI.text_width(killer,16,true)
		var victim_width := UI.text_width(victim,16,true)
		var weapon_width := UI.text_width(weapon,12)
		var row_width := 49.0 + FEED_ICON_SIZE.x + killer_width + victim_width + weapon_width
		var x := left
		UI.panel(self,Rect2(x,top,row_width,28),Vector4(0,6,0,6),fade,UI.FILL_DARK,Color(UI.EDGE,.35))
		x += 10.0
		words(Vector2(x,top+20),killer,16,Color(feed_name_color(entry.killer_team,killer),fade),HORIZONTAL_ALIGNMENT_LEFT,-1,true)
		x += killer_width + 7.0
		var icon_index := FEED_ICON_CAUSES.find(cause)
		icon(cause if icon_index >= 0 else "damage",Rect2(Vector2(x,top + (28 - FEED_ICON_SIZE.y) * .5),FEED_ICON_SIZE),Color(UI.GLOW,fade))
		x += FEED_ICON_SIZE.x + 7.0
		words(Vector2(x,top+20),victim,16,Color(feed_name_color(entry.victim_team,victim),fade),HORIZONTAL_ALIGNMENT_LEFT,-1,true)
		x += victim_width + 9.0
		draw_line(Vector2(x,top+8),Vector2(x,top+20),Color(DIM,fade*.45),1)
		words(Vector2(x+8,top+19),weapon,12,Color(MINT,fade*.85))
		top += 32.0

## Weapon-specific reticles. The sniper's small ring stays open over the target.
func draw_reticle(center: Vector2, bounds: Vector2) -> void:
	var color := UI.ALERT if actor.targeted else UI.ICE
	var halo := Color(color,.22)
	var spread: float = actor.kick*42.0
	var weapon: String = actor.weapon
	if actor.aiming and weapon in ["br","sniper"]:
		draw_arc(bounds*.5,minf(bounds.x,bounds.y)*.35,0,TAU,128,Color(.03,.08,.1,.4),3,true)
	match weapon:
		"sniper":
			draw_arc(center,5.5,0,TAU,32,Color(.03,.08,.1,.45),2.5,true)
			draw_arc(center,5.5,0,TAU,32,color,1.2,true)
		"shotgun","rocket","crystal":
			var r := 26.0 + spread
			draw_arc(center,r,0,TAU,48,halo,4,true)
			draw_arc(center,r,0,TAU,48,color,1.5,true)
			for dir in [Vector2.UP,Vector2.DOWN,Vector2.LEFT,Vector2.RIGHT]:
				draw_line(center+dir*(r-5),center+dir*(r+5),color,1.8,true)
			draw_circle(center,1.6,color)
		"sword","flag":
			for i in 4:
				var a := PI*.25 + i*PI*.5
				draw_arc(center,20,a-.42,a+.42,10,color,2,true)
		"smg","repeater","pistol":
			var r := (10.0 if weapon == "pistol" else 15.0) + spread
			draw_arc(center,r,0,TAU,40,halo,4,true)
			draw_arc(center,r,0,TAU,40,color,1.4,true)
			draw_circle(center,1.5,color)
		_:
			var r := 13.0 + spread*.6
			draw_arc(center,r,0,TAU,40,halo,4,true)
			draw_arc(center,r,0,TAU,40,color,1.5,true)
			for dir in [Vector2.UP,Vector2.DOWN,Vector2.LEFT,Vector2.RIGHT]:
				draw_line(center+dir*(r-4),center+dir*(r+6),color,1.7,true)
	if hit_time > 0:
		# The marker snaps outward as it lands. Kills are larger, red and linger.
		var left := hit_time/(.42 if hit_kill else .2)
		var near := (11.0 if hit_kill else 8.0)+(1.0-left)*3.0+left*left*5.0
		var reach := 13.0 if hit_kill else 8.0
		var tint := Color(UI.ALERT if hit_kill else Color("#ffe6c4"),minf(1.0,left*2.5))
		for dir in [Vector2(1,1),Vector2(-1,1),Vector2(1,-1),Vector2(-1,-1)]:
			var ray: Vector2 = dir.normalized()
			draw_line(center+ray*near,center+ray*(near+reach),Color(0,0,0,tint.a*.5),5.0 if hit_kill else 4.0,true)
			draw_line(center+ray*near,center+ray*(near+reach),tint,3.0 if hit_kill else 2.2,true)

func draw_vitals(bottom: float) -> void:
	var left := 27.0
	var rect := Rect2(left,bottom-50,236,50)
	var low: bool = actor.shield <= 0.0
	var pulse := .55 + .45*sin(Time.get_ticks_msec()*.012) if low else 1.0
	UI.panel(self,rect,Vector4(14,0,8,0),1.0,UI.FILL,Color(UI.EDGE if not low else UI.ALERT,.8*pulse))
	# A small crest stands in for the shield readout label.
	var crest := Vector2(left+20,bottom-30)
	var crest_color := UI.ALERT if low else UI.GLOW
	draw_colored_polygon(PackedVector2Array([crest+Vector2(-9,-9),crest+Vector2(9,-9),crest+Vector2(9,1),crest+Vector2(0,10),crest+Vector2(-9,1)]),Color(crest_color,.85*pulse))
	draw_colored_polygon(PackedVector2Array([crest+Vector2(-4,-5),crest+Vector2(4,-5),crest+Vector2(4,0),crest+Vector2(0,5),crest+Vector2(-4,0)]),Color(UI.FILL_DARK,.9))
	var cells := 12
	var span := 182.0
	var x0 := left+40
	for i in cells:
		var filled: float = clampf(actor.shield/80.0*cells - i,0.0,1.0)
		var r := Rect2(x0+i*span/cells,bottom-38,span/cells-3,15)
		UI.cell(self,r,4,UI.EMPTY)
		var lost: float = clampf(shield_ghost/80.0*cells - i,0.0,1.0)
		if lost > filled: UI.cell(self,Rect2(r.position,Vector2(r.size.x*lost,r.size.y)),4,Color(1,.62,.36,.85))
		if filled > 0:
			UI.cell(self,Rect2(r.position,Vector2(r.size.x*filled,r.size.y)),4,Color(UI.GLOW.lerp(UI.ICE,charging*.8),.95))
	# Health is a thin, warm underline that only matters once the shield is gone.
	var hp: float = clampf(actor.health/40.0,0,1)
	draw_rect(Rect2(x0,bottom-17,span-3,4),UI.EMPTY)
	draw_rect(Rect2(x0,bottom-17,(span-3)*hp,4),UI.HEALTH if hp > .35 else UI.ALERT)
	if actor.cloak_left > 0:
		UI.panel(self,Rect2(rect.end.x+10,bottom-37,110,24),Vector4(8,0,8,0),1.0,UI.FILL_DARK,Color(UI.EDGE,.5))
		words(Vector2(rect.end.x+20,bottom-19),"CAMO   %ds" % ceili(actor.cloak_left),14,MINT,HORIZONTAL_ALIGNMENT_LEFT,-1,true)

func draw_grenades() -> void:
	# The type that will be thrown next is lit.
	var sticky: bool = actor.sticky_next()
	_grenade_panel(27,"frag_grenade",actor.grenades,not sticky,UI.GLOW)
	_grenade_panel(147,"sticky_grenade",actor.stickies,sticky,Color("#7cc4ff"))

func _grenade_panel(left: float, cause: String, count: int, next: bool, tint: Color) -> void:
	var fade := 1.0 if next else .55
	UI.panel(self,Rect2(left,24,112,34),Vector4(0,10,0,10),1.0,UI.FILL if next else UI.FILL_DARK,Color(UI.EDGE,.8 if next else .25))
	words(Vector2(left+14,49),str(count),24,Color(tint,fade),HORIZONTAL_ALIGNMENT_LEFT,-1,true)
	words(Vector2(left+32,47),"×",15,Color(MINT,fade))
	icon(cause,Rect2(left+47,28,FEED_ICON_SIZE.x*.8,FEED_ICON_SIZE.y*1.2),Color(tint,fade if count > 0 else .30))

## Whether someone's sticky is on this player.
func stuck() -> bool:
	for other in actor.get_tree().get_nodes_in_group("arena_players"):
		for grenade in other.active_grenades.values():
			if is_instance_valid(grenade.host) and grenade.host == actor: return true
	return false

func draw_weapon(bounds: Vector2) -> void:
	var right := bounds.x-27
	var weapon: String = actor.weapon
	var rect := Rect2(right-236,24,236,42)
	UI.panel(self,rect,Vector4(10,0,0,10))
	var energy: bool = weapon in ["sword","flag"]
	var mag: int = actor.ammo.get(weapon,0)
	if energy:
		words(Vector2(rect.position.x+14,rect.position.y+30),"—",24,UI.GLOW,HORIZONTAL_ALIGNMENT_LEFT,-1,true)
	else:
		words(Vector2(rect.position.x+14,rect.position.y+31),"%d" % actor.reserve.get(weapon,0),26,UI.GLOW,HORIZONTAL_ALIGNMENT_LEFT,-1,true)
	var split := rect.position.x+84
	draw_line(Vector2(split,rect.position.y+6),Vector2(split,rect.end.y-6),Color(UI.EDGE,.6),1.2)
	icon(weapon,Rect2(split+14,rect.position.y+5,128,33),UI.GLOW if weapon != "flag" else (UI.BLUE_TEAM if actor.team == 0 else UI.RED_TEAM))
	# The holstered weapon sits as a faint silhouette beside the panel.
	for other: String in ([actor.stowed] if weapon == "flag" else actor.inventory):
		if other != weapon:
			icon(other,Rect2(rect.position.x-62,rect.position.y+12,52,21),Color(UI.ICE,.55))
	words(Vector2(rect.position.x,rect.end.y+44),NAMES.get(weapon,""),13,Color(WHITE,.95),HORIZONTAL_ALIGNMENT_RIGHT,236)
	if energy:
		if not weapon_hint.is_empty(): words(Vector2(rect.position.x,rect.end.y+62),weapon_hint,13,MINT,HORIZONTAL_ALIGNMENT_RIGHT,236,true)
		return
	# Magazine pips: one per round, wrapping onto a second row for large magazines.
	var capacity: int = actor.CAPACITY.get(weapon,0)
	if capacity <= 0:
		return
	var per_row := mini(capacity,18)
	var pip := Vector2(9,13) if capacity <= 12 else Vector2(5,10)
	var gap := 3.0 if capacity <= 12 else 2.0
	var row_width := per_row*(pip.x+gap)
	for i in capacity:
		var row := i / per_row
		var col := i % per_row
		var p := Vector2(right - row_width + col*(pip.x+gap), rect.end.y+6+row*(pip.y+3))
		var lit := i < mag
		var tint := Color(UI.GLOW,.9) if lit else UI.EMPTY
		draw_rect(Rect2(p-Vector2.ONE,pip+Vector2(2,2)),Color(0,.03,.05,.45))
		draw_rect(Rect2(p+Vector2(0,pip.x*.5),Vector2(pip.x,pip.y-pip.x*.5)),tint)
		draw_circle(p+Vector2(pip.x*.5,pip.x*.5),pip.x*.5,tint,true,-1,true)
	if mag == 0 and actor.reload_left <= 0:
		words(Vector2(right-236,rect.end.y+62),"RELOAD",13,UI.ALERT,HORIZONTAL_ALIGNMENT_RIGHT,236,true)

func prompt(center: Vector2, offset_y: float, value: String, tint: Color) -> void:
	var width := UI.text_width(value,14,true)+36
	UI.panel(self,Rect2(center.x-width*.5,center.y+offset_y-17,width,24),Vector4(6,6,6,6),1.0,UI.FILL_DARK,Color(UI.EDGE,.45))
	words(Vector2(center.x-width*.5,center.y+offset_y),value,14,tint,HORIZONTAL_ALIGNMENT_CENTER,width,true)

## Score at a glance, bottom right. Oddball and Capture the Flag carry their own readouts.
func draw_standing(bounds: Vector2, bottom: float) -> void:
	if game == null or (game.mode != "Team Death Match" and game.mode not in game.Matches.FREE_FOR_ALL): return
	var rows: Array = []
	var goal := 50.0 if game.mode == "Team Death Match" else 25.0
	var me: int = actor.peer_id
	if game.mode == "Team Death Match":
		var mine: int = maxi(actor.team,0)
		for team: int in [mine,1-mine]:
			rows.append([["RED","BLUE"][team],int(game.team_scores[team]),[UI.RED_TEAM,UI.BLUE_TEAM][team],team == mine])
	else:
		var rival := 0
		var best := -1000
		for id: int in game.scores:
			if id != me and game.scores[id] > best:
				best = game.scores[id]
				rival = id
		rows.append(["YOU",int(game.scores.get(me,0)),UI.GLOW,true])
		if rival != 0: rows.append([String(game._player_name(rival)).to_upper(),best,Color("#ffc9a8"),false])
		rows.sort_custom(func(a,b): return a[1] > b[1])
	var width := 190.0
	var left := bounds.x-27-width
	var top := bottom-rows.size()*25.0
	for row: Array in rows:
		var rect := Rect2(left,top,width,22)
		UI.panel(self,rect,Vector4(6,0,6,0),1.0,UI.FILL_DARK if not row[3] else UI.FILL,Color(row[2],.75 if row[3] else .28))
		var fill: float = clampf(row[1]/goal,0,1)*(width-12)
		if fill > 0: draw_rect(Rect2(left+6,top+17,fill,2.5),Color(row[2],.95))
		words(Vector2(left+11,top+15),row[0],13,row[2],HORIZONTAL_ALIGNMENT_LEFT,width-60,true)
		words(Vector2(left,top+16),str(row[1]),17,UI.GLOW,HORIZONTAL_ALIGNMENT_RIGHT,width-10,true)
		top += 25.0

func draw_medals(center: Vector2) -> void:
	# Below the reticle and out of the fight: newest nearest the middle, each landing with a small punch.
	var y := center.y+148.0
	if victim_time > 0:
		var fade := minf(1.0,victim_time*3.0)
		var caption := "ELIMINATED  "
		var wide := UI.text_width(caption,14)+UI.text_width(victim_name,15,true)
		words(Vector2(center.x-wide*.5,center.y+112),caption,14,Color(UI.GLOW,.8*fade))
		words(Vector2(center.x-wide*.5+UI.text_width(caption,14),center.y+112),victim_name,15,Color(UI.ALERT,fade),HORIZONTAL_ALIGNMENT_LEFT,-1,true)
	for i in range(medal_queue.size()-1,-1,-1):
		var medal := medal_queue[i]
		var fade: float = smoothstep(0.0,.08,medal.age)*(1.0-smoothstep(MEDAL_SECONDS-.5,MEDAL_SECONDS,medal.age))
		var primary := i == medal_queue.size()-1
		var diameter := 54.0 if primary else 36.0
		var font_size := 18 if primary else 15
		var title: String = medal.title
		var width := UI.text_width(title,font_size,true)+title.length()+22
		var hub := Vector2(center.x-width*.5,y)
		var text_at := hub+Vector2(diameter*.5+6,font_size*.33)
		var plate := Rect2(hub-Vector2(0,font_size*.8),Vector2(width+diameter*.5,font_size*1.6))
		UI.panel(self,plate,Vector4(0,10,0,0),fade,Color(.015,.035,.065,.8),Color(.7,.86,1,.28))
		UI.spaced(self,text_at,title,font_size,Color(WHITE,fade),1.0)
		var punch := 1.0+.32*exp(-medal.age*16.0)
		var side := diameter*punch
		var cell: int = medal.cell
		var source := Rect2((cell%9)*128,floori(cell/9.0)*128,128,128)
		var dest := Rect2(hub-Vector2.ONE*side*.5,Vector2.ONE*side)
		draw_texture_rect_region(MEDAL_ATLAS,dest,source,Color(1,1,1,fade))
		if medal.has("count"):
			words(hub+Vector2(-side*.5,side*.06),str(medal.count),roundi(side*.35),Color(WHITE,fade),HORIZONTAL_ALIGNMENT_CENTER,side,true)
		y += 46.0 if primary else 37.0

func draw_death(center: Vector2) -> void:
	var width := 300.0
	var top := center.y+70.0
	UI.panel(self,Rect2(center.x-width*.5,top,width,64),Vector4(12,12,12,12),1.0,UI.FILL_DARK,Color(UI.ALERT,.55))
	UI.spaced(self,Vector2(center.x,top+22),"ELIMINATED BY" if not killer_name.is_empty() else "ELIMINATED",12,Color(UI.GLOW,.75),3,true)
	if not killer_name.is_empty():
		var label := "%s   %s" % [killer_name,NAMES.get(killer_cause,killer_cause.replace("_"," ").to_upper())]
		words(Vector2(center.x-width*.5,top+43),label,17,UI.ALERT,HORIZONTAL_ALIGNMENT_CENTER,width,true)
	draw_rect(Rect2(center.x-width*.5+16,top+52,width-32,3),UI.EMPTY)
	draw_rect(Rect2(center.x-width*.5+16,top+52,(width-32)*clampf(dead_for/RESPAWN_SECONDS,0,1),3),UI.GLOW)

func _draw() -> void:
	if actor == null:
		return
	var scale_factor := clampf(minf(size.x/1100.0,size.y/650.0),.70,1.65)
	draw_set_transform(Vector2.ZERO,0,Vector2.ONE*scale_factor)
	var bounds := size/scale_factor
	var center := bounds*.5
	var bottom := bounds.y-30
	draw_damage_bearings(bounds)
	draw_kill_feed(bounds)
	draw_standing(bounds,bottom)
	draw_medals(center)
	if not actor.alive:
		draw_death(center)
		return
	# While recoil throws the view, the reticle stays on the point a shot would actually hit.
	draw_reticle(center+actor.feel.aim_offset()*center.x,bounds)
	draw_vitals(bottom)
	tracker.draw(self,Vector2(93,bottom-130),66,actor)
	draw_grenades()
	draw_weapon(bounds)
	if stuck(): prompt(center,-70,"STUCK",Color(UI.ALERT,.6+.4*sin(Time.get_ticks_msec()*.03)))
	if not interaction.is_empty():
		prompt(center,78,interaction,MINT)
	if actor.reload_left>0:
		prompt(center,50,"RELOADING",MINT)
	elif toast_time>0:
		prompt(center,50,toast,MINT)
