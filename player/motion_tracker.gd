extends RefCounted
## The round tracker above the shield bar. Anyone moving at speed nearby shows as a dot, with the way you face at the top.
## Someone who slows down leaves a dot fading where they were last noticed, never where they creep off to.

const UI = preload("res://look/ui.gd")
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
	canvas.draw_circle(center,radius,UI.FILL_DARK,true,-1,true)
	for share: float in [.5,1.0]:
		canvas.draw_arc(center,radius*share,0,TAU,64,Color(UI.EDGE,.18 if share < 1 else .22),1.2 if share < 1 else 5.0,true)
	canvas.draw_arc(center,radius,0,TAU,64,Color(UI.EDGE,.75),1.5,true)
	for way: Vector2 in [Vector2.UP,Vector2.DOWN,Vector2.LEFT,Vector2.RIGHT]:
		canvas.draw_line(center+way*radius*.14,center+way*radius*.98,Color(UI.EDGE,.13),1.0,true)
	canvas.draw_arc(center,maxf(1.0,radius*sweep),0,TAU,64,Color(UI.GLOW,.30*(1.0-sweep)),2.0,true)
	canvas.draw_colored_polygon(PackedVector2Array([center+Vector2(0,-5),center+Vector2(4,4),center+Vector2(0,2),center+Vector2(-4,4)]),UI.GLOW)
	for blip: Dictionary in blips.values():
		var at := center+place(actor,blip.at).limit_length(1.0)*(radius-6.0)
		var tint := Color(FRIEND if blip.friend else ENEMY,1.0-smoothstep(.15,1.0,blip.age/LINGER))
		canvas.draw_circle(at,8.0,Color(tint,tint.a*.28),true,-1,true)
		var climb: float = blip.at.y-actor.global_position.y
		if absf(climb) < FLOOR_GAP: canvas.draw_circle(at,4.2,tint,true,-1,true)
		else:
			var tip := Vector2(0,-5.5*signf(climb))
			canvas.draw_colored_polygon(PackedVector2Array([at+tip,at-tip*.7+Vector2(5,0),at-tip*.7-Vector2(5,0)]),tint)
	UI.text(canvas,center+Vector2(radius*.72,radius*.98),"%d m" % RANGE,11,Color(UI.ICE,.7))
