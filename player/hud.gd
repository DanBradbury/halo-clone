extends Control
## The player's readouts, laid out like the inside of a visor: shield and health along the top, grenades and
## weapons in the upper corners, the motion tracker and the score in the lower ones.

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
# The weapon's name shows for a moment after it comes to hand.
var named := ""
var named_for := 0.0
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
const FEED_ICON_CAUSES := ["br","pistol","shotgun","sniper","rocket","sword","frag_grenade","melee","fall","damage","smg","repeater","crystal","turret","gate","sticky_grenade","splatter","wreck","plasma"]
## Line art of the real models, made by tools/hud_icons.py. Each entry is one cell, four to a row.
const HUD_ICON_ATLAS := preload("res://player/hud_icons.png")
const HUD_ICONS := ["br","pistol","shotgun","rocket","sniper","sword","smg","repeater","crystal","frag_grenade","sticky_grenade"]
const HUD_ICON_CELL := Vector2(512,256)
const UI = preload("res://look/ui.gd")
const Style = preload("res://look/hud_style.gd")
const Scoreboard = preload("res://look/scoreboard.gd")
const Matches = preload("res://match_options.gd")
const HillStyle = preload("res://hill/hill_style.gd")
const STICKY := Color("#8cc8ff")
const HEALTHY := Color("#3fd0b4")
const NAME_SECONDS := 2.2
const FEED_TOP := 92.0
const MINT := UI.ICE
const WHITE := Color("#effaff")
const DIM := Color("#a9c8d4")
const NAMES := {"br":"BATTLE RIFLE","pistol":"SIDEARM","shotgun":"SHOTGUN","sniper":"SNIPER RIFLE","rocket":"ROCKET LAUNCHER","sword":"SUPER SWORD","smg":"AUTO SIDEARM","repeater":"ENERGY REPEATER","crystal":"CRYSTAL SEEKER","gate":"PHASE GATE","camo":"CAMOUFLAGE","frags":"FRAG GRENADES","stickies":"STICKY GRENADES","flag":"ENEMY FLAG","turret":"MASTIFF GUNS","plasma":"WISP GUNS","splatter":"RUN OVER","wreck":"VEHICLE EXPLOSION"}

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
	named_for = 0.0 if named != actor.weapon or not actor.alive else named_for+delta
	named = actor.weapon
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
	Style.text(self,p,s,font_size,color,align,width,bold)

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

## A weapon or grenade as line art. Guns sit against the right side of the space given.
func drawing(kind: String, rect: Rect2, tint: Color) -> void:
	var index := HUD_ICONS.find(kind)
	if index < 0:
		icon(kind,rect.grow_individual(-rect.size.x*.2,-rect.size.y*.12,0,-rect.size.y*.12),tint)
		return
	var cell := Rect2(Vector2(index%4,floori(index/4.0))*HUD_ICON_CELL,HUD_ICON_CELL)
	# A dark copy underneath keeps the thin lines readable against the sky.
	for nudge: Vector2 in [Vector2(-.8,.8),Vector2(.8,1.2)]:
		draw_texture_rect_region(HUD_ICON_ATLAS,Rect2(rect.position+nudge,rect.size),cell,Color(Style.SHADE,.62*tint.a))
	draw_texture_rect_region(HUD_ICON_ATLAS,rect,cell,tint)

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

func draw_kill_feed() -> void:
	# Stacks downward from the top left, under the grenades; the newest kill is on top.
	var top := FEED_TOP
	var now := Time.get_ticks_msec()
	for entry in kill_feed:
		var fade := clampf(float(entry.expires - now) / FEED_FADE_MS, 0.0, 1.0)
		var killer: String = entry.killer
		var victim: String = entry.victim
		var cause: String = entry.cause
		var killer_width := Style.text_width(killer,15,true)
		var victim_width := Style.text_width(victim,15,true)
		var x := Style.MARGIN
		Style.strip(self,Rect2(x-10,top,killer_width+victim_width+FEED_ICON_SIZE.x+90,24),Color(Style.SHADE,.50*fade),8,60)
		words(Vector2(x,top+17),killer,15,Color(feed_name_color(entry.killer_team,killer),fade),HORIZONTAL_ALIGNMENT_LEFT,-1,true)
		x += killer_width + 9.0
		icon(cause if cause in FEED_ICON_CAUSES else "damage",Rect2(Vector2(x,top + (24 - FEED_ICON_SIZE.y) * .5),FEED_ICON_SIZE),Color(Style.GLOW,fade))
		x += FEED_ICON_SIZE.x + 9.0
		words(Vector2(x,top+17),victim,15,Color(feed_name_color(entry.victim_team,victim),fade),HORIZONTAL_ALIGNMENT_LEFT,-1,true)
		top += 27.0

## Weapon-specific reticles. The sniper's small ring stays open over the target.
func draw_reticle(center: Vector2, bounds: Vector2) -> void:
	var color := UI.ALERT if actor.targeted else UI.ICE
	var halo := Color(color,.22)
	var spread: float = actor.kick*42.0
	if not actor.hands_free():
		actor.ride.draw_reticle(self,actor.seat,center,color,halo)
		draw_hit(center)
		return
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
	draw_hit(center)

func draw_hit(center: Vector2) -> void:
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

## Faint lines along the top and bottom, like the rim of a visor. The top one bends around the shield bar.
func draw_visor(bounds: Vector2) -> void:
	var mid := bounds.x*.5
	var reach := minf(400.0,mid-190.0)
	Style.fading_line(self,PackedVector2Array([Vector2(mid-reach,50),Vector2(mid-218,50),Vector2(mid-196,27),
		Vector2(mid+196,27),Vector2(mid+218,50),Vector2(mid+reach,50)]),Color(Style.LINE,.62),.34)
	Style.sill(self,bounds)

## Shield over health at the top of the view. Both drain toward the middle.
func draw_vitals(center_x: float) -> void:
	var at := Vector2(center_x,42)
	var half := 186.0
	var down: bool = actor.shield <= 0.0
	var pulse := .5+.5*sin(Time.get_ticks_msec()*.012)
	Style.haze(self,Rect2(center_x-half*1.35,4,half*2.7,86),Color(Style.SHADE,.46))
	var frame := Style.spear(at,half+5,18)
	var rim := Style.LINE if not down else UI.ALERT.lerp(Color("#ffb09c"),pulse*.5)
	draw_colored_polygon(frame,Color(.02,.10,.12,.55) if not down else Color(.30,.03,.01,.35+.25*pulse))
	var share: float = clampf(actor.shield/80.0,0,1)
	var ghost: float = clampf(shield_ghost/80.0,0,1)
	if ghost > share+.004: draw_colored_polygon(Style.spear(at,half*ghost,12),Color(1,.60,.34,.85))
	if share > .004:
		var top := Color("#e2fffb").lerp(Color.WHITE,charging*.6)
		Style.haze(self,Rect2(center_x-half*share*1.1,at.y-20,half*share*2.2,40),Color(Style.LINE,.20+.16*charging))
		Style.lit(self,Style.spear(at,half*share,12),Color(top,.98),Color(Color("#5fc4bd").lerp(Color("#a8f4ff"),charging*.7),.95))
	Style.glow_line(self,Style.closed(frame),Color(rim,.95),1.2)
	# Health is always there, but only stands out once the shield is gone.
	var hp: float = clampf(actor.health/40.0,0,1)
	var under := at+Vector2(0,16.5)
	var tray := Style.keel(under,116,10)
	draw_colored_polygon(tray,Color(.02,.10,.12,.6))
	if hp > 0:
		var tone := HEALTHY if hp > .6 else (UI.HEALTH if hp > .35 else UI.ALERT)
		Style.lit(self,Style.keel(under,113*hp,7),Color(tone,.95 if down else .8),Color(tone.darkened(.35),.95 if down else .8))
	draw_polyline(Style.closed(tray),Color(rim,.95 if down else .55),1.0,true)

## The vehicle around you: what it is, which seat you are in, and how much it can still take.
func draw_ride(bounds: Vector2) -> void:
	if not actor.ride: return
	var v = actor.ride
	var mid := bounds.x*.5
	var y := bounds.y-46.0
	var share: float = clampf(v.hp/v.full_hp,0,1)
	var tint: Color = Style.LINE if share > .5 else (UI.HEALTH if share > .25 else UI.ALERT)
	Style.haze(self,Rect2(mid-210,y-44,420,84),Color(Style.SHADE,.52))
	words(Vector2(mid-150,y-9),"%s  |  %s" % [v.title,v.seats[actor.seat].name],13,Style.GLOW,HORIZONTAL_ALIGNMENT_CENTER,300,true)
	var at := Vector2(mid,y+5)
	draw_colored_polygon(Style.spear(at,124,10),Color(.02,.10,.12,.6))
	if share > .01: Style.lit(self,Style.spear(at,121*share,7),Color(tint,.95),Color(tint.darkened(.3),.95))
	draw_polyline(Style.closed(Style.spear(at,124,10)),Color(tint,.7),1.0,true)
	# One mark for each seat, filled where someone sits.
	var count: int = v.riders.size()
	if count < 2: return
	for i in count:
		var spot := Vector2(mid+(i-(count-1)*.5)*16,y+22)
		if v.riders[i] != 0: draw_circle(spot,4.0 if i == actor.seat else 3.2,Style.GLOW if i == actor.seat else Color(Style.LINE,.8),true,-1,true)
		else: draw_arc(spot,3.4,0,TAU,20,Color(Style.LINE,.6),1.2,true)

func draw_camo(bottom: float) -> void:
	if actor.cloak_left <= 0: return
	var y := bottom-184.0
	Style.strip(self,Rect2(Style.MARGIN-10,y-16,170,23),Color(Style.SHADE,.5),8,70)
	words(Vector2(Style.MARGIN,y),"CAMO",13,MINT,HORIZONTAL_ALIGNMENT_LEFT,-1,true)
	words(Vector2(Style.MARGIN+48,y),"%d s" % ceili(actor.cloak_left),13,WHITE,HORIZONTAL_ALIGNMENT_LEFT,-1,true)

func draw_grenades() -> void:
	# The type that will be thrown next is lit and sits in a tray.
	Style.haze(self,Rect2(-50,-30,300,150),Color(Style.SHADE,.40))
	var sticky: bool = actor.sticky_next()
	_grenade(Style.MARGIN,"frag_grenade",actor.grenades,not sticky,Style.GLOW)
	_grenade(Style.MARGIN+82,"sticky_grenade",actor.stickies,sticky,STICKY)

func _grenade(left: float, cause: String, count: int, next: bool, tint: Color) -> void:
	var fade := (1.0 if next else .68) if count > 0 else .36
	drawing(cause,Rect2(left-19,28,76,38),Color(tint,fade))
	words(Vector2(left+42,55),str(count),20,Color(tint,fade),HORIZONTAL_ALIGNMENT_LEFT,-1,true)
	if not next: return
	var tray := PackedVector2Array([Vector2(left-2,64),Vector2(left+3,72),Vector2(left+53,72),Vector2(left+58,64)])
	Style.glow_line(self,tray,Color(Style.LINE,.95 if count > 0 else .4),1.5)

## Whether someone's sticky is on this player.
func stuck() -> bool:
	for other in actor.get_tree().get_nodes_in_group("arena_players"):
		for grenade in other.active_grenades.values():
			if is_instance_valid(grenade.host) and (grenade.host == actor or grenade.host == actor.ride): return true
	return false

func draw_weapon(bounds: Vector2) -> void:
	if not actor.hands_free(): return
	var weapon: String = actor.weapon
	# Drawings end at one line and the rounds in reserve start right after it.
	var edge := bounds.x-Style.MARGIN-46
	Style.haze(self,Rect2(edge-190,-50,330,260),Color(Style.SHADE,.44))
	for other: String in ([actor.stowed] if weapon == "flag" else actor.inventory):
		if other == weapon or other.is_empty(): continue
		drawing(other,Rect2(edge-72,24,72,36),Color(Style.LINE,.62))
		if actor.CAPACITY.get(other,0) > 0:
			words(Vector2(edge+9,46),str(actor.ammo.get(other,0)+actor.reserve.get(other,0)),13,Color(Style.GLOW,.7))
	var held := Rect2(edge-120,62,120,60)
	var tint := Style.GLOW if weapon != "flag" else (UI.BLUE_TEAM if actor.team == 0 else UI.RED_TEAM)
	# A soft flare as the weapon comes to hand.
	Style.haze(self,held.grow(18),Color(Style.LINE,.10+.30*exp(-named_for*5.0)))
	drawing(weapon,held,tint)
	var capacity: int = actor.CAPACITY.get(weapon,0)
	var mag: int = actor.ammo.get(weapon,0)
	var y := held.end.y+6.0
	if capacity > 0:
		var spare: int = actor.reserve.get(weapon,0)
		words(Vector2(edge+9,100),str(spare),24,Style.GLOW if spare > 0 else UI.ALERT,HORIZONTAL_ALIGNMENT_LEFT,-1,true)
		y = _rounds(edge,y,capacity,mag)
	if not weapon_hint.is_empty(): Style.prompt(self,Vector2(edge-60,y+14),weapon_hint,MINT)
	elif capacity > 0 and mag == 0 and actor.reload_left <= 0:
		words(Vector2(edge-150,y+14),"RELOAD" if actor.reserve.get(weapon,0) > 0 else "NO AMMO",13,UI.ALERT,HORIZONTAL_ALIGNMENT_RIGHT,150,true)
	elif named_for < NAME_SECONDS:
		words(Vector2(edge-150,y+14),NAMES.get(weapon,""),13,Color(WHITE,minf(1.0,(NAME_SECONDS-named_for)*3.0)),HORIZONTAL_ALIGNMENT_RIGHT,150)

## One small cartridge per round in the magazine, in up to two rows. Returns where the last row ends.
func _rounds(edge: float, top: float, capacity: int, loaded: int) -> float:
	var per_row := capacity if capacity <= 8 else ceili(capacity/2.0)
	var pip := Vector2(7,13) if capacity <= 8 else (Vector2(6,11) if capacity <= 12 else Vector2(4.4,9))
	var gap := 2.2
	var low := loaded <= maxi(1,floori(capacity*.25))
	var full := UI.HEALTH if low else Style.LINE.lerp(Style.GLOW,.45)
	for i in capacity:
		var row := floori(float(i)/per_row)
		var p := Vector2(edge-per_row*(pip.x+gap)+gap+(i%per_row)*(pip.x+gap),top+row*(pip.y+3))
		var shell := PackedVector2Array([p+Vector2(0,pip.y),p+Vector2(0,pip.y*.34),p+Vector2(pip.x*.28,0),p+Vector2(pip.x*.72,0),p+Vector2(pip.x,pip.y*.34),p+pip])
		if i < loaded:
			draw_colored_polygon(shell,Color(full,.95))
			# The groove above the rim of each cartridge.
			draw_line(p+Vector2(0,pip.y*.76),p+Vector2(pip.x,pip.y*.76),Color(Style.SHADE,.75),1.0)
		else: draw_colored_polygon(shell,Color(Style.LINE,.30))
	return top+ceili(float(capacity)/per_row)*(pip.y+3)

func prompt(center: Vector2, offset_y: float, value: String, tint: Color) -> void:
	Style.prompt(self,center+Vector2(0,offset_y-5),value,tint)

## The score at a glance, for every mode: name, score, points needed, colour, whether it is the player's own side,
## and a note such as where that side's flag is.
func standing() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var me: int = actor.peer_id
	if game.mode in Matches.TEAMS:
		var mine: int = maxi(actor.team,0)
		for team: int in [mine,1-mine]:
			var note := ""
			if game.mode == "Capture the Flag" and game.objectives:
				note = game.objectives.flag_state(team)
				note = "" if note == "HOME" else "FLAG "+note
			elif game.mode == Matches.HILL and game.objectives and game.objectives.owner_team == team:
				note = "CONTESTED" if game.objectives.contested else "SCORING"
			rows.append({"name": ["RED","BLUE"][team], "score": int(game.team_scores[team]), "goal": float(Scoreboard.goal(game.mode)),
				"tint": [UI.RED_TEAM,UI.BLUE_TEAM][team], "own": team == mine, "team": team, "note": note, "skull": false})
		return rows
	var skull: bool = game.mode == "Oddball"
	var holder: int = game.objectives.holders[0] if skull and game.objectives else 0
	var rival := 0
	for id: int in game.scores:
		if id != me and (rival == 0 or game.scores[id] > game.scores[rival]): rival = id
	# Whoever is scoring right now matters more than whoever leads.
	if holder != 0 and holder != me: rival = holder
	for id: int in [me,rival]:
		if id == 0: continue
		rows.append({"name": "YOU" if id == me else String(game._player_name(id)).to_upper(), "score": int(game.scores.get(id,0)), "goal": 60.0 if skull else 25.0,
			"tint": Style.LINE if id == me else Color("#ffb48f"), "own": id == me, "team": -1, "note": "", "skull": holder == id})
	rows.sort_custom(func(a,b): return a.score > b.score)
	return rows

func draw_standing(bounds: Vector2) -> void:
	if game == null or game.mode.is_empty(): return
	var rows := standing()
	var width := 176.0
	var cell := 27.0
	var height := 24.0
	var right := bounds.x-Style.MARGIN
	var left := right-width
	var goal_y := bounds.y-32.0
	var top := goal_y-19.0-rows.size()*(height+2.0)
	Style.haze(self,Rect2(left-60,top-60,width+140,170),Color(Style.SHADE,.55))
	if game.mode == "Oddball":
		var status: String = game.oddball_hud.holder_text
		words(Vector2(left-120,top-8),status,13,MINT if game.oddball_hud.held_locally else (Color("#ffb48f") if game.oddball_hud.opponent_holds else Color("#f4d79a")),HORIZONTAL_ALIGNMENT_RIGHT,width+120,true)
	for row in rows:
		var tint: Color = row.tint
		var rect := Rect2(left,top,width-cell,height)
		# The row fills with the side's colour as it closes in on the win.
		draw_rect(rect,Color(.02,.06,.09,.55))
		var filled: float = clampf(row.score/row.goal,0,1)*rect.size.x
		if filled > 0:
			draw_polygon(PackedVector2Array([rect.position,rect.position+Vector2(filled,0),rect.position+Vector2(filled,height),rect.position+Vector2(0,height)]),
				PackedColorArray([Color(tint,.16),Color(tint,.50),Color(tint,.50),Color(tint,.16)]))
		draw_rect(Rect2(right-cell,top,cell,height),Color(tint.darkened(.35),.62 if row.own else .42))
		for x: float in [left,right-cell,right]: draw_line(Vector2(x,top),Vector2(x,top+height),Color(tint,.95),1.4)
		var score := str(row.score)
		var score_width := Style.text_width(score,18,true)
		words(Vector2(left,top+18),score,18,Style.GLOW,HORIZONTAL_ALIGNMENT_RIGHT,rect.size.x-8,true)
		var room := rect.size.x-score_width-26
		var label: String = row.name
		while label.length() > 1 and Style.text_width(label,13,true) > room: label = label.left(-1)
		words(Vector2(left+9,top+16.5),label,13,tint.lerp(Color.WHITE,.25),HORIZONTAL_ALIGNMENT_LEFT,-1,true)
		if not row.note.is_empty(): words(Vector2(left+16+Style.text_width(label,13,true),top+16),row.note,10,UI.HEALTH,HORIZONTAL_ALIGNMENT_LEFT,-1,true)
		var hub := Vector2(right-cell*.5,top+height*.5)
		if row.skull: draw_texture_rect(preload("res://shrines/skull_icon.svg"),Rect2(hub-Vector2(9,9),Vector2(18,18)),false,Style.GLOW)
		elif row.team >= 0: Style.emblem(self,hub,row.team,13,Style.GLOW)
		else: draw_colored_polygon(PackedVector2Array([hub+Vector2(0,-6),hub+Vector2(6,0),hub+Vector2(0,6),hub+Vector2(-6,0)]),Color(Style.GLOW,.95 if row.own else .6))
		if row.own: draw_colored_polygon(PackedVector2Array([Vector2(right+4,hub.y),Vector2(right+12,hub.y-5),Vector2(right+12,hub.y+5)]),Style.GLOW)
		top += height+2.0
	var goal: String = Scoreboard.goal_text(game.mode).capitalize().replace(" To "," to ")
	words(Vector2(right-420,goal_y),"%s  |  %s" % [goal,game.mode],12,Color(Style.GLOW,.82),HORIZONTAL_ALIGNMENT_RIGHT,420)

## Who holds the hill, beside a crown and a dial of the time it has left. Below the health bar in the middle.
func draw_hill(bounds: Vector2) -> void:
	if game == null or game.mode != Matches.HILL or not game.objectives or game.round_end: return
	var hill = game.objectives
	var hub := Vector2(bounds.x*.5,90.0)
	var moving: bool = hill.next >= 0
	var mine: bool = hill.owner_team == actor.team and hill.owner_team >= 0
	var here: bool = hill.current >= 0 and actor.alive and hill.within(actor.position,hill.current)
	var beat := .5+.5*sin(Time.get_ticks_msec()*.012)
	var tint: Color = HillStyle.side(hill.owner_team) if hill.current >= 0 else HillStyle.COMING
	var status := "OPENS IN"
	if hill.current >= 0:
		if hill.contested:
			status = "CONTESTED"
			tint = UI.RED_TEAM.lerp(UI.BLUE_TEAM,smoothstep(.3,.7,beat))
		elif hill.owner_team < 0: status = "HILL EMPTY"
		elif mine: status = "YOU HOLD THE HILL" if here else "YOUR TEAM HOLDS"
		else: status = "%s HOLDS" % ["RED","BLUE"][hill.owner_team]
	var seconds := ceili(hill.clock)
	var time := "%d:%02d" % [seconds/60,seconds%60]
	if moving and hill.current >= 0: time = "MOVES IN %d" % seconds
	Style.haze(self,Rect2(hub.x-170,hub.y-36,340,72),Color(Style.SHADE,.50))
	for s: int in [-1,1]: Style.fading_line(self,PackedVector2Array([hub+Vector2(s*20,12),hub+Vector2(s*150,12)]),Color(tint,.75),.45)
	draw_circle(hub,17,Color(.01,.05,.08,.72))
	if mine and not hill.contested: Style.haze(self,Rect2(hub-Vector2(34,34),Vector2(68,68)),Color(tint,.20+.14*beat))
	HillStyle.crown(self,hub+Vector2(0,1),8.4,Color(tint,.98))
	HillStyle.dial(self,hub,17,hill.share(hill.next if hill.current < 0 else hill.current),Color(HillStyle.COMING.lerp(Color.WHITE,beat*.6) if moving else tint,.95))
	words(hub+Vector2(-226,6),status,14,tint.lerp(Color.WHITE,.30),HORIZONTAL_ALIGNMENT_RIGHT,200,true)
	words(hub+Vector2(26,6),time,14,HillStyle.COMING if moving else Style.GLOW,HORIZONTAL_ALIGNMENT_LEFT,-1,true)

func draw_medals(center: Vector2) -> void:
	# Below the reticle and out of the fight: newest nearest the middle, each landing with a small punch.
	var y := center.y+148.0
	if victim_time > 0:
		var fade := minf(1.0,victim_time*3.0)
		var caption := "ELIMINATED  "
		var wide := Style.text_width(caption,14)+Style.text_width(victim_name,15,true)
		Style.strip(self,Rect2(center.x-wide*.5-50,center.y+97,wide+100,21),Color(Style.SHADE,.46*fade),60,60)
		words(Vector2(center.x-wide*.5,center.y+112),caption,14,Color(Style.GLOW,.9*fade))
		words(Vector2(center.x-wide*.5+Style.text_width(caption,14),center.y+112),victim_name,15,Color(UI.ALERT,fade),HORIZONTAL_ALIGNMENT_LEFT,-1,true)
	for i in range(medal_queue.size()-1,-1,-1):
		var medal := medal_queue[i]
		var fade: float = smoothstep(0.0,.08,medal.age)*(1.0-smoothstep(MEDAL_SECONDS-.5,MEDAL_SECONDS,medal.age))
		var primary := i == medal_queue.size()-1
		var diameter := 54.0 if primary else 36.0
		var font_size := 18 if primary else 15
		var title: String = medal.title
		var width := Style.text_width(title,font_size,true)+22
		var hub := Vector2(center.x-width*.5,y)
		var text_at := hub+Vector2(diameter*.5+6,font_size*.33)
		var plate := Rect2(hub-Vector2(0,font_size*.8),Vector2(width+diameter*.5,font_size*1.6))
		Style.strip(self,plate.grow_individual(0,0,34,0),Color(Style.SHADE,.62*fade),0,70)
		words(text_at,title,font_size,Color(WHITE,fade),HORIZONTAL_ALIGNMENT_LEFT,-1,true)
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
	var top := center.y+66.0
	Style.strip(self,Rect2(center.x-230,top,460,66),Color(Style.SHADE,.62),150,150)
	Style.fading_line(self,PackedVector2Array([Vector2(center.x-210,top),Vector2(center.x+210,top)]),Color(UI.ALERT,.9),.4)
	words(Vector2(center.x-200,top+20),"ELIMINATED BY" if not killer_name.is_empty() else "ELIMINATED",12,Color(Style.GLOW,.8),HORIZONTAL_ALIGNMENT_CENTER,400)
	if not killer_name.is_empty():
		var weapon: String = NAMES.get(killer_cause,killer_cause.replace("_"," ").to_upper())
		var name_width := Style.text_width(killer_name,18,true)
		var x := center.x-(name_width+14+Style.text_width(weapon,14))*.5
		words(Vector2(x,top+42),killer_name,18,UI.ALERT,HORIZONTAL_ALIGNMENT_LEFT,-1,true)
		words(Vector2(x+name_width+14,top+42),weapon,14,Color(Style.GLOW,.85))
	# Fills until the respawn.
	draw_colored_polygon(Style.spear(Vector2(center.x,top+56),120,5),Color(Style.LINE,.18))
	var share := clampf(dead_for/RESPAWN_SECONDS,0,1)
	if share > .02: draw_colored_polygon(Style.spear(Vector2(center.x,top+56),120*share,5),Style.GLOW)

func _draw() -> void:
	if actor == null:
		return
	var scale_factor := clampf(minf(size.x/1100.0,size.y/650.0),.70,1.65)
	draw_set_transform(Vector2.ZERO,0,Vector2.ONE*scale_factor)
	var bounds := size/scale_factor
	var center := bounds*.5
	draw_visor(bounds)
	draw_damage_bearings(bounds)
	draw_kill_feed()
	draw_standing(bounds)
	draw_hill(bounds)
	draw_medals(center)
	if not actor.alive:
		draw_death(center)
		return
	# While recoil throws the view, the reticle stays on the point a shot would actually hit.
	draw_reticle(center+actor.feel.aim_offset()*center.x,bounds)
	draw_vitals(center.x)
	var floor_line := bounds.y-32.0
	tracker.draw(self,Vector2(Style.MARGIN+72,floor_line-86),72,actor)
	draw_camo(floor_line)
	if actor.hands_free(): draw_grenades()
	draw_weapon(bounds)
	draw_ride(bounds)
	if stuck(): prompt(center,-70,"STUCK",Color(UI.ALERT,.6+.4*sin(Time.get_ticks_msec()*.03)))
	if not interaction.is_empty():
		prompt(center,78,interaction,MINT)
	if actor.reload_left>0:
		prompt(center,50,"RELOADING",MINT)
	elif toast_time>0:
		prompt(center,50,toast,MINT)
