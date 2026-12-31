extends Node3D
## King of the Hill: one hill at a time, worth a point a second to a team that holds it alone.
##
## A round opens with the first hill marked but not yet scoring. Each hill then lasts a minute. The next one is
## marked for its last seconds and starts scoring the moment the old one closes, so there is always somewhere to be.
## The server decides everything. The other machines are told about changes and run the clock themselves in between.
## It answers to the same calls as Objectives, so the match, the bots and the markers treat the two alike.

signal hill_scored(team: int, holders: Array)
signal objective_event(kind: String, actor_id: int, team: int)
const Ring = preload("res://hill/ring.gd")
const Style = preload("res://hill/hill_style.gd")
const Sound = preload("res://player/sound.gd")
## Seconds before the first hill opens, how long each one lasts, and how long before the end the next is marked.
const OPENING := 10.0
const LASTS := 60.0
const NOTICE := 10.0
## A player counts from just under the floor to this far above it, so a jump does not give the hill away.
const HEADROOM := 3.2
const NOBODY := -1
## The least time between two calls that say the same thing.
const CALL_REST := 6.0

## Where the hills are: [floor position, radius, name]. The first one opens every round.
var hills: Array = []
## The hill that scores and the one marked to follow it, or -1.
var current := -1
var next := -1
## Seconds until the marked hill opens, which is also when the current one closes.
var clock := OPENING
## The team that holds the hill. While both sides stand in it, this is still whoever had it first.
var owner_team := NOBODY
var contested := false
var inside := [0,0]
var held := 0.0
var players: Node3D
var waiting: Array = []
var opened := false
var said := {}
var rings := {}
var last_tick := 0

func configure(_mode: String, roster: Node3D) -> void:
	players = roster
	hills = get_parent().hills
	reset_state()

func reset_state() -> void:
	current = -1
	waiting = range(1,hills.size())
	waiting.shuffle()
	next = 0
	clock = OPENING
	owner_team = NOBODY
	contested = false
	inside = [0,0]
	held = 0.0
	opened = false
	said.clear()
	_clear_spawns()
	_dress()

## Every hill comes up once before any comes up again.
func _draw_next() -> int:
	if waiting.is_empty():
		waiting = range(hills.size()).filter(func(i): return i != current)
		waiting.shuffle()
	return waiting.pop_back()

func tick(delta: float) -> void:
	if not opened:
		opened = true
		_announce.rpc("hill_first",0,next)
	clock -= delta
	var before := [current,next,owner_team,contested,inside.duplicate()]
	if clock <= 0:
		current = next
		next = -1
		clock += LASTS
		owner_team = NOBODY
		held = 0.0
		said.clear()
		_announce.rpc("hill_live",0,current)
	elif current >= 0 and next < 0 and clock <= NOTICE:
		next = _draw_next()
		_announce.rpc("hill_next",0,next)
	if current != before[0] or next != before[1]: _clear_spawns()
	_hold(delta)
	for phrase in said: said[phrase] -= delta
	if [current,next,owner_team,contested,inside] != before: broadcast()

func _hold(delta: float) -> void:
	var standing := [[],[]]
	if current >= 0:
		for p in players.get_children():
			if p.is_in_group("arena_players") and p.alive and p.team >= 0 and within(p.position,current): standing[p.team].append(p.peer_id)
	inside = [standing[0].size(),standing[1].size()]
	var was := contested
	contested = inside[0] > 0 and inside[1] > 0
	if contested:
		if not was: _say("hill_contested",0)
		return
	var team := NOBODY if inside[0]+inside[1] == 0 else (0 if inside[0] > 0 else 1)
	if team != owner_team:
		owner_team = team
		if team != NOBODY:
			_say("hill_taken",team)
	if team == NOBODY: return
	held += delta
	if held >= 1.0:
		held -= 1.0
		hill_scored.emit(team,standing[team])

## Someone stepping in and out again is not news every time.
func _say(kind: String, team: int) -> void:
	var phrase := "%s%d" % [kind,team]
	if said.get(phrase,0.0) > 0: return
	said[phrase] = CALL_REST
	# Once the other side takes it, taking it back is news again.
	if kind == "hill_taken": said.erase("hill_taken%d" % (1-team))
	_announce.rpc(kind,0,team)

func within(at: Vector3, i: int) -> bool:
	var off: Vector3 = at-hills[i][0]
	return Vector2(off.x,off.z).length() <= hills[i][1] and off.y > -.6 and off.y < HEADROOM

func title(i: int) -> String:
	return hills[i][2]

## Nobody should appear on top of a hill that is open or about to be.
func _clear_spawns() -> void:
	var arena := get_parent()
	if "keep_clear" in arena: arena.keep_clear.assign([current,next].filter(func(i): return i >= 0).map(func(i): return hills[i][0]))

# ---- Keeping everyone up to date ---------------------------------------------

func sync_peer(id: int) -> void:
	_state.rpc_id(id,current,next,clock,owner_team,contested,inside)

func broadcast() -> void:
	_dress()
	_state.rpc(current,next,clock,owner_team,contested,inside)

@rpc("authority","call_remote","reliable")
func _state(now_open: int, to_follow: int, seconds: float, team: int, both: bool, counts: Array) -> void:
	current = now_open
	next = to_follow
	clock = seconds
	owner_team = team
	contested = both
	inside = counts.duplicate()
	_dress()

@rpc("authority","call_local","reliable")
func _announce(kind: String, actor_id: int, team: int) -> void:
	objective_event.emit(kind,actor_id,team)

func _process(delta: float) -> void:
	if not multiplayer.is_server(): clock = maxf(0.0,clock-delta)
	for i: int in rings: rings[i].share = share(i)
	_count_down()

## How far along a hill is, from 0 to 1: the countdown of one that is marked, or the time left of the open one.
func share(i: int) -> float:
	if i == current: return clampf(clock/LASTS,0,1)
	return clampf(1.0-clock/(OPENING if current < 0 else NOTICE),0,1)

## A soft tick for each of the last three seconds before a hill opens.
func _count_down() -> void:
	var second := ceili(clock) if next >= 0 and clock > 0 else 0
	if second != last_tick and second > 0 and second <= 3: Sound.play(self,Vector3.ZERO,"hill_tick",true)
	last_tick = second

# ---- What it looks like in the world -------------------------------------------

func _dress() -> void:
	if DisplayServer.get_name() == "headless": return
	for i: int in [current,next]:
		if i >= 0 and not rings.has(i):
			rings[i] = Ring.new(hills[i][0],hills[i][1])
			add_child(rings[i])
	for i: int in rings:
		if i == current: rings[i].open(owner_team,contested)
		elif i == next: rings[i].mark()
		else: rings[i].close()

## What the local player should see marked on screen: [position, label, colour, is a skull, more about a hill].
func waypoints(me) -> Array:
	var out := []
	if current >= 0 and not within(me.position,current):
		var word := "CONTESTED" if contested else ("DEFEND" if owner_team == me.team else "CAPTURE")
		out.append([_above(current),word,Style.side(owner_team),false,
			{"share": share(current),"seconds": 0,"contested": contested}])
	if next >= 0:
		out.append([_above(next),"NEXT HILL" if current >= 0 else "HILL",Style.COMING,false,
			{"share": share(next),"seconds": ceili(clock),"contested": false}])
	return out

func _above(i: int) -> Vector3:
	return hills[i][0]+Vector3.UP*3.3

# ---- Bots ----------------------------------------------------------------------

func bot_goal(p) -> Vector3:
	var goal := current
	if next >= 0:
		# Half of them leave early enough to be there when it opens, and the rest hold on to the end.
		var travel: float = p.position.distance_to(hills[next][0])/4.5+1.5
		if current < 0 or (absi(p.peer_id)%2 == 0 and clock < travel): goal = next
	if goal < 0: return Vector3.INF
	# Everyone takes a place of their own in the ring and changes it every few seconds.
	var turn: float = floorf(Time.get_ticks_msec()/3600.0)+p.peer_id*7
	var bearing: float = turn*2.4
	var reach: float = hills[goal][1]*(.30+.42*fposmod(turn*.618,1.0))
	return hills[goal][0]+Vector3(sin(bearing),0,cos(bearing))*reach

## Bots fight on their way, but once they are at the ring they go in and stay in.
func bot_hurries(p, goal: Vector3) -> bool:
	return p.position.distance_to(goal) < 11.0

# ---- What only the other objectives have -----------------------------------------

func release(_id: int, _by_choice := false) -> void:
	pass

func grab(_p) -> bool:
	return false

func carries_flag(_id: int) -> bool:
	return false

func flag_near(_p) -> int:
	return -1
