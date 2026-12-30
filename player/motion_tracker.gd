extends RefCounted
## The round tracker in the bottom left corner. Anyone moving at speed nearby shows as a dot, with the way you face at the top.
## Someone who slows down leaves a dot fading where they were last noticed, never where they creep off to.

const Style = preload("res://look/hud_style.gd")
const RANGE := 20.0
const LINGER := .9
## Further above or below than this is another floor, and the dot becomes an arrow.
const FLOOR_GAP := 3.0
const ENEMY := Color("#ff3326")
const FRIEND := Color("#ffd23f")
const SWEEP_SECONDS := 1.8

## Peer id to where and how long ago each player was last noticed.
var blips := {}
var sweep := 0.0

func tick(delta: float, actor, players: Array) -> void:
	sweep = fmod(sweep+delta/SWEEP_SECONDS,1.0)
	if not actor.alive:
		blips.clear()
		return
	for id in blips.keys():
		blips[id].age += delta
		if blips[id].age >= LINGER: blips.erase(id)
	for other in players:
		if other == actor: continue
		if not other.alive: blips.erase(other.peer_id)
		elif other.noticeable() and place(actor,other.global_position).length() <= 1.0:
			blips[other.peer_id] = {"at": other.global_position, "age": 0.0, "friend": actor.team >= 0 and actor.team == other.team}

## A point in the world on the unit disc: ahead is up, and 1 is the edge of the range.
static func place(actor, at: Vector3) -> Vector2:
	var offset: Vector3 = at-actor.global_position
	return Vector2(offset.x,offset.z).rotated(actor.global_rotation.y)/RANGE

func draw(canvas: CanvasItem, center: Vector2, radius: float, actor) -> void:
	Style.haze(canvas,Rect2(center-Vector2.ONE*radius*1.45,Vector2.ONE*radius*2.9),Color(Style.SHADE,.42))
	canvas.draw_circle(center,radius,Color(.03,.10,.12,.50),true,-1,true)
	# What lies ahead is lit, brightest near the rim.
	var fan := PackedVector2Array([center])
	var tints := PackedColorArray([Color(Style.LINE,.05)])
	for step in 17:
		fan.append(center+Vector2.from_angle(-PI*.5+deg_to_rad(-42.0+84.0*step/16.0))*radius)
		tints.append(Color(Style.LINE,.24))
	canvas.draw_polygon(fan,tints)
	for share: float in [.33,.66]:
		canvas.draw_arc(center,radius*share,0,TAU,64,Color(Style.LINE,.34 if share < .5 else .14),1.0,true)
	for way: Vector2 in [Vector2.UP,Vector2.DOWN,Vector2.LEFT,Vector2.RIGHT]:
		canvas.draw_line(center+way*radius*.33,center+way*radius,Color(Style.LINE,.24),1.0,true)
		canvas.draw_line(center+way*(radius-4),center+way*(radius+3),Color(Style.LINE,.9),1.4,true)
	canvas.draw_arc(center,maxf(1.0,radius*sweep),0,TAU,64,Color(Style.GLOW,.22*(1.0-sweep)),1.6,true)
	canvas.draw_arc(center,radius,0,TAU,96,Color(Style.LINE,.10),7.0,true)
	canvas.draw_arc(center,radius,0,TAU,96,Color(Style.LINE,.72),1.4,true)
	canvas.draw_colored_polygon(PackedVector2Array([center+Vector2(0,-6),center+Vector2(4.5,5),center+Vector2(0,2.4),center+Vector2(-4.5,5)]),Style.GLOW)
	for blip: Dictionary in blips.values():
		var at := center+place(actor,blip.at).limit_length(1.0)*(radius-6.0)
		var tint := Color(FRIEND if blip.friend else ENEMY,1.0-smoothstep(.15,1.0,blip.age/LINGER))
		Style.haze(canvas,Rect2(at-Vector2.ONE*13,Vector2.ONE*26),Color(tint,tint.a*.7))
		var climb: float = blip.at.y-actor.global_position.y
		if absf(climb) < FLOOR_GAP: canvas.draw_circle(at,4.0,tint,true,-1,true)
		else:
			var tip := Vector2(0,-5.5*signf(climb))
			canvas.draw_colored_polygon(PackedVector2Array([at+tip,at-tip*.7+Vector2(5,0),at-tip*.7-Vector2(5,0)]),tint)
	Style.text(canvas,center+Vector2(-radius,radius+12),"%d m" % RANGE,12,Color(Style.GLOW,.85))
