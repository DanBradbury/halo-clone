extends Control

var actor
var hit_time := 0.0
var hit_kill := false
var damage_time := 0.0
var damage_bearings := {}
var interaction := ""
var toast := ""
var toast_time := 0.0
var kill_feed: Array[Dictionary] = []
## Top of the kill feed, below the grenade panel (and the Oddball card when shown).
var feed_top := 70.0
## The scoreboard takes over the screen while it is open.
var board_open := false
const HitFeedback = preload("res://player/hit_feedback.gd")
const DAMAGE_LIFETIME_MS := 850
const FEED_LIMIT := 5
const FEED_LIFETIME_MS := 6500
const FEED_FADE_MS := 800
const FEED_ICON_ATLAS := preload("res://player/kill_feed_icons.svg")
const FEED_ICON_SIZE := Vector2(48,21)
# Each cause indexes one cell of the horizontal silhouette strip.
const FEED_ICON_CAUSES := ["br","pistol","shotgun","sniper","rocket","sword","frag_grenade","melee","fall","damage","smg","repeater","crystal","turret","gate"]
const UI = preload("res://look/ui.gd")
const MINT := UI.ICE
const WHITE := Color("#effaff")
const DIM := Color("#7fa3b3")
const PANEL := UI.FILL_DARK
const NAMES := {"br":"BATTLE RIFLE","pistol":"SIDEARM","shotgun":"SHOTGUN","sniper":"SNIPER RIFLE","rocket":"ROCKET LAUNCHER","sword":"SUPER SWORD","smg":"AUTO SIDEARM","repeater":"ENERGY REPEATER","crystal":"CRYSTAL SEEKER","turret":"SHRINE TURRET","gate":"PHASE GATE","camo":"CAMOUFLAGE","frags":"FRAG GRENADES"}

func add_kill(killer: String, victim: String, cause: String, killer_team: int, victim_team: int) -> void:
	kill_feed.push_front({
		"killer": killer, "victim": victim, "cause": cause,
		"killer_team": killer_team, "victim_team": victim_team,
		"expires": Time.get_ticks_msec() + FEED_LIFETIME_MS
	})
	if kill_feed.size() > FEED_LIMIT:
		kill_feed.pop_back()
	queue_redraw()

func clear_kills() -> void:
	kill_feed.clear()
	queue_redraw()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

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
	visible = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not board_open
	queue_redraw()

func words(p: Vector2, s: String, font_size: int, color: Color, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0, bold := false) -> void:
	UI.text(self,p,s,font_size,color,align,width,bold)

func icon(cause: String, rect: Rect2, tint: Color) -> void:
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

## Weapon-specific reticles: a ring for rifles, a wide ring for spread weapons, a dot for the sniper.
func draw_reticle(center: Vector2, bounds: Vector2) -> void:
	var color := UI.ALERT if actor.targeted else UI.ICE
	var halo := Color(color,.22)
	var spread: float = actor.kick*42.0
	var weapon: String = "br" if actor.station >= 0 else actor.weapon
	if actor.aiming and weapon in ["br","sniper"]:
		draw_arc(bounds*.5,minf(bounds.x,bounds.y)*.35,0,TAU,128,Color(.03,.08,.1,.4),3,true)
	match weapon:
		"sniper":
			draw_circle(center,2.2,color)
			for dir in [Vector2.UP,Vector2.DOWN,Vector2.LEFT,Vector2.RIGHT]:
				draw_line(center+dir*(9+spread),center+dir*(17+spread),color,1.6,true)
		"shotgun","rocket","crystal":
			var r := 26.0 + spread
			draw_arc(center,r,0,TAU,48,halo,4,true)
			draw_arc(center,r,0,TAU,48,color,1.5,true)
			for dir in [Vector2.UP,Vector2.DOWN,Vector2.LEFT,Vector2.RIGHT]:
				draw_line(center+dir*(r-5),center+dir*(r+5),color,1.8,true)
			draw_circle(center,1.6,color)
		"sword":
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
		if filled > 0:
			UI.cell(self,Rect2(r.position,Vector2(r.size.x*filled,r.size.y)),4,Color(UI.GLOW,.92))
	# Health is a thin, warm underline that only matters once the shield is gone.
	var hp: float = clampf(actor.health/40.0,0,1)
	draw_rect(Rect2(x0,bottom-17,span-3,4),UI.EMPTY)
	draw_rect(Rect2(x0,bottom-17,(span-3)*hp,4),UI.HEALTH if hp > .35 else UI.ALERT)
	if actor.cloak_left > 0:
		UI.panel(self,Rect2(left,bottom-82,150,24),Vector4(8,0,8,0),1.0,UI.FILL_DARK,Color(UI.EDGE,.5))
		words(Vector2(left+10,bottom-64),"CAMO   %ds" % ceili(actor.cloak_left),14,MINT,HORIZONTAL_ALIGNMENT_LEFT,-1,true)

func draw_grenades() -> void:
	var rect := Rect2(27,24,112,34)
	UI.panel(self,rect,Vector4(0,10,0,10))
	words(Vector2(41,49),str(actor.grenades),24,UI.GLOW,HORIZONTAL_ALIGNMENT_LEFT,-1,true)
	words(Vector2(59,47),"×",15,MINT)
	icon("frag_grenade",Rect2(74,28,FEED_ICON_SIZE.x*.8,FEED_ICON_SIZE.y*1.2),Color(UI.GLOW,1.0 if actor.grenades > 0 else .35))

func draw_weapon(bounds: Vector2) -> void:
	var right := bounds.x-27
	var on_turret: bool = actor.station >= 0
	var weapon: String = "turret" if on_turret else actor.weapon
	var rect := Rect2(right-236,24,236,42)
	UI.panel(self,rect,Vector4(10,0,0,10))
	var energy: bool = on_turret or weapon == "sword"
	var mag: int = actor.ammo.get(weapon,0)
	if energy:
		words(Vector2(rect.position.x+14,rect.position.y+30),"∞" if on_turret else "—",24,UI.GLOW,HORIZONTAL_ALIGNMENT_LEFT,-1,true)
	else:
		words(Vector2(rect.position.x+14,rect.position.y+31),"%d" % actor.reserve.get(weapon,0),26,UI.GLOW,HORIZONTAL_ALIGNMENT_LEFT,-1,true)
	var split := rect.position.x+84
	draw_line(Vector2(split,rect.position.y+6),Vector2(split,rect.end.y-6),Color(UI.EDGE,.6),1.2)
	icon(weapon,Rect2(split+14,rect.position.y+5,128,33),UI.GLOW)
	# The holstered weapon sits as a faint silhouette beside the panel.
	for other: String in actor.inventory:
		if other != actor.weapon and not on_turret:
			icon(other,Rect2(rect.position.x-62,rect.position.y+12,52,21),Color(UI.ICE,.55))
	words(Vector2(rect.position.x,rect.end.y+44),NAMES.get(weapon,""),12,Color(DIM,.9),HORIZONTAL_ALIGNMENT_RIGHT,236)
	if energy:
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
		draw_rect(Rect2(p+Vector2(0,pip.x*.5),Vector2(pip.x,pip.y-pip.x*.5)),tint)
		draw_circle(p+Vector2(pip.x*.5,pip.x*.5),pip.x*.5,tint,true,-1,true)
	if mag == 0 and actor.reload_left <= 0:
		words(Vector2(right-236,rect.end.y+62),"RELOAD",13,UI.ALERT,HORIZONTAL_ALIGNMENT_RIGHT,236,true)

func prompt(center: Vector2, offset_y: float, value: String, tint: Color) -> void:
	var width := UI.text_width(value,14,true)+36
	UI.panel(self,Rect2(center.x-width*.5,center.y+offset_y-17,width,24),Vector4(6,6,6,6),1.0,UI.FILL_DARK,Color(UI.EDGE,.45))
	words(Vector2(center.x-width*.5,center.y+offset_y),value,14,tint,HORIZONTAL_ALIGNMENT_CENTER,width,true)

func _draw() -> void:
	if actor == null:
		return
	var scale_factor := clampf(minf(size.x/1100.0,size.y/650.0),.70,1.65)
	draw_set_transform(Vector2.ZERO,0,Vector2.ONE*scale_factor)
	var bounds := size/scale_factor
	var center := bounds*.5
	var bottom := bounds.y-30
	if damage_time > 0:
		draw_rect(Rect2(Vector2.ZERO,bounds),Color(1,.16,.12,damage_time*.24))
	draw_damage_bearings(bounds)
	draw_kill_feed(bounds)
	if not actor.alive:
		prompt(center,0,"RESPAWNING",UI.GLOW)
		return
	# While recoil throws the view, the reticle stays on the point a shot would actually hit.
	draw_reticle(center+actor.feel.aim_offset()*center.x,bounds)
	draw_vitals(bottom)
	draw_grenades()
	draw_weapon(bounds)
	if not interaction.is_empty():
		prompt(center,78,interaction,MINT)
	if actor.reload_left>0:
		prompt(center,50,"RELOADING",MINT)
	elif toast_time>0:
		prompt(center,50,toast,MINT)
