extends RefCounted
## What a bot does about vehicles: when to walk over to one and which seat to take, and then how to drive it, fly it,
## man the guns or just sit there. The bot's own brain in bots.gd still picks who to fight and where to go.

const Vehicle = preload("res://vehicles/vehicle.gd")
const Roads = preload("res://vehicles/roads.gd")
## How far a bot will walk for a seat, and how far it must have to go for that to be worth it.
const WALK := 34.0
const JOURNEY := 42.0
## From here it is on foot the rest of the way to a flag, a skull or a hill.
const ALIGHT := 15.0
const SIGHT := 95.0
## People first: bots leave the wheel of an empty vehicle to a teammate who is this close to it.
const MANNERS := 10.0

var brain
var actor
var fleet
var roads
## The seat it is walking to, and for how much longer it will try.
var wanted: Vehicle
var wanted_seat := -1
var patience := 0.0
var rest := 0.0
var route := PackedVector3Array()
var waypoint := 1
var goal := Vector3.INF
var objective_goal := Vector3.INF
var replan := 0.0
var stuck := 0.0
var backing := 0.0
var back_way := 1.0
var jams := 0
var settled := 0.0
var idle := 0.0
var side := 1.0

func _init(owner) -> void:
	brain = owner
	actor = owner.actor
	fleet = owner.arena.get_node_or_null("Vehicles")
	roads = owner.arena.get_node_or_null(Roads.NAME)

func usable() -> bool:
	return fleet != null and roads != null and roads.ready_to_use()

func forget() -> void:
	wanted = null
	wanted_seat = -1

# ---- On foot ------------------------------------------------------------------------------

## Where to walk to take a seat on the way to `destination`, or INF to go on foot.
func hail(destination: Vector3) -> Vector3:
	if not usable() or rest > 0 or fleet.burdened(actor): return Vector3.INF
	var here: Vector3 = actor.global_position
	var far := destination.is_finite() and here.distance_to(destination) > JOURNEY
	var before := wanted
	var best := WALK
	forget()
	for v: Vehicle in fleet.list:
		var away := v.global_position.distance_to(here)
		if away >= WALK or v.fate != 0 or v.overturned() or v.linear_velocity.length() > 4.0 or v.hostile(actor) or v.hp < v.full_hp*.35: continue
		var seat := _pick(v,far or v == before)
		if seat < 0: continue
		# It sticks to what it set out for, unless a person is waiting at a wheel.
		if v == before: away *= .6
		if v.riders[0] > 0: away *= .3
		if away >= best: continue
		best = away
		wanted = v
		wanted_seat = seat
	if wanted != before: patience = 14.0
	return beside(wanted,wanted_seat) if wanted else Vector3.INF

## The wheel if nobody has it, then the guns, then the seat beside the driver.
func _pick(v: Vehicle, far: bool) -> int:
	if v.riders[0] == 0 and far and _open(v,0): return 0
	# Nobody climbs on the back of something that is going nowhere.
	if v.riders[0] == 0 and not _claimed(v,0): return -1
	for seat in range(v.seats.size()-1,0,-1):
		if _open(v,seat): return seat
	return -1

func _open(v: Vehicle, seat: int) -> bool:
	if v.fate != 0 or v.riders[seat] != 0 or v.hostile(actor) or _claimed(v,seat): return false
	if seat != 0: return true
	for p in actor.get_tree().get_nodes_in_group("arena_players"):
		if p != actor and p.peer_id > 0 and p.alive and not p.ride and not actor.enemy(p) and p.global_position.distance_to(v.global_position) < MANNERS: return false
	return true

func _claimed(v: Vehicle, seat: int) -> bool:
	for other in actor.get_tree().get_nodes_in_group("bot_brains"):
		var them = other.rider
		if them and them != self and them.wanted == v and them.wanted_seat == seat and other.actor.alive and not actor.enemy(other.actor): return true
	return false

static func beside(v: Vehicle, seat: int) -> Vector3:
	var local: Vector3 = (v.seats[seat].at as Transform3D).origin
	if seat == 2: return v.global_transform*Vector3(0,local.y,v.hull.end.z+.6)
	return v.global_transform*Vector3((1.0 if local.x > .05 else -1.0)*(v.hull.end.x+.6),local.y,local.z)

## Climbs in once it is there.
func walk(delta: float) -> void:
	rest -= delta
	if not wanted: return
	patience -= delta
	if patience <= 0:
		rest = 8.0
		forget()
		return
	if wanted.distance_to(actor.global_position+Vector3.UP*.8) > 1.25 or not _open(wanted,wanted_seat): return
	var v := wanted
	var seat := wanted_seat
	forget()
	if fleet.sit(actor,v,seat):
		route.clear()
		replan = 0.0
		stuck = 0.0
		jams = 0
		idle = 0.0
		backing = 0.0
		# A driver gives the others a moment to climb in.
		settled = 3.5 if seat == 0 and v.seats.size() > 1 else 0.0

func get_out(pause := 10.0) -> void:
	fleet.leave(actor)
	forget()
	rest = pause
	brain.replan_in = 0.0
	brain.route.clear()

# ---- Aboard ---------------------------------------------------------------------------------

func ride(delta: float) -> void:
	var v: Vehicle = actor.ride
	replan -= delta
	if replan <= 0:
		replan = brain.rng.randf_range(.5,.9)
		_plan(v)
		if not actor.ride: return
	match int(actor.seat):
		0:
			if v.title == "WISP": _fly(v,delta)
			else: _drive(v,delta)
		_: _sit(v,delta)

func _plan(v: Vehicle) -> void:
	var here: Vector3 = actor.global_position
	var objective = brain.arena.get_node_or_null("Objectives")
	objective_goal = objective.bot_goal(actor) if objective else Vector3.INF
	var arrived := objective_goal.is_finite() and here.distance_to(objective_goal) < ALIGHT
	var slow := v.linear_velocity.length() < 7.0
	if actor.seat != 0:
		# Whoever sits behind a driver goes where the driver goes. A seat in something that stands still is no place to be.
		var held: bool = actor.seat == 2 and is_instance_valid(brain.target)
		idle = 0.0 if v.riders[0] != 0 or held else idle+.7
		if idle > 5.0 or (arrived and slow and actor.seat == 1 and v.riders[0] < 0): get_out()
		return
	if arrived and slow:
		get_out(16.0)
		return
	if v.hp < v.full_hp*.12 and slow:
		get_out()
		return
	var target = brain.target
	if objective_goal.is_finite() and not (is_instance_valid(target) and here.distance_to(target.global_position) < 22.0):
		goal = objective_goal
	elif is_instance_valid(target) or brain.memory > 0:
		var mark: Vector3 = brain.last_seen
		var away := here-mark
		away.y = 0
		var armed: bool = v.title == "WISP" or (v.riders[2] != 0 if v.riders.size() > 2 else false)
		if armed:
			# Round and round them at a distance that suits the guns.
			if brain.rng.randf() < .12: side = -side
			goal = mark+away.normalized().rotated(Vector3.UP,side*.9)*(17.0 if v.title == "WISP" else 20.0)
		else:
			# No guns but a good bumper.
			goal = mark-away.normalized()*3.0
	else:
		if brain.patrol_left <= 0 or Vector2(here.x-brain.patrol_goal.x,here.z-brain.patrol_goal.z).length() < 9.0:
			var patrol: Array = brain.arena.patrol_points
			# Somewhere that is worth the drive.
			for attempt in 6:
				brain.patrol_goal = roads.nearest(patrol[brain.rng.randi_range(0,patrol.size()-1)])
				if brain.patrol_goal.distance_to(here) > 40.0: break
			brain.patrol_left = 30.0
		goal = brain.patrol_goal
	route = roads.way(here,roads.nearest(goal))
	waypoint = 1

## The next point on the way, or INF when it is there.
func _ahead(v: Vehicle, near: float) -> Vector3:
	while waypoint < route.size():
		var to: Vector3 = route[waypoint]-v.global_position
		if Vector2(to.x,to.z).length() > (near if waypoint < route.size()-1 else near*.7): return route[waypoint]
		waypoint += 1
	return Vector3.INF

## Backs off whatever it has run into. After a few tries it gives up and walks.
func _unstick(v: Vehicle, trying: bool, delta: float) -> bool:
	if backing > 0:
		backing -= delta
		return true
	stuck = stuck+delta if trying and v.linear_velocity.length() < 1.3 else maxf(0.0,stuck-delta*2.0)
	if stuck > 1.1:
		stuck = 0.0
		jams += 1
		back_way = -back_way
		backing = 1.3
		replan = 0.0
		if jams > 4: get_out()
		return true
	if v.linear_velocity.length() > 8.0: jams = 0
	return false

func _drive(v: Vehicle, delta: float) -> void:
	settled -= delta
	if settled > 0 and v.riders[v.riders.size()-1] == 0:
		actor.rotation.y = v.global_rotation.y
		return
	var mark := _ahead(v,5.0)
	var facing := v.global_rotation.y
	if not mark.is_finite():
		actor.rotation.y = facing
		replan = minf(replan,.1)
		return
	var to := mark-v.global_position
	to.y = 0
	var yaw := atan2(-to.x,-to.z)
	var off := angle_difference(facing,yaw)
	var bend := absf(off)
	var speed := v.linear_velocity.dot(-v.global_basis.z)
	if _unstick(v,true,delta):
		if not actor.ride: return
		actor.rotation.y = facing+back_way*.5
		actor.wish = Vector2(0,1)
		return
	actor.rotation.y = yaw
	if bend > 1.9 and speed < 6.0 and to.length() < 16.0:
		# Too tight to go round, so it backs up until the nose comes about.
		actor.wish = Vector2(0,1)
		return
	# The bend after this one counts as well, more the nearer it is.
	if waypoint+1 < route.size():
		var next := route[waypoint+1]-route[waypoint]
		next.y = 0
		if next.length() > 1.0: bend = maxf(bend,to.angle_to(next)*clampf(1.0-(to.length()-5.0)/22.0,0,1))
	var pace := lerpf(18.0,5.5,smoothstep(.15,1.15,bend))
	if to.length() < 14.0 and absf(off) > .5: pace = minf(pace,5.0)
	if speed < pace: actor.wish = Vector2(0,-1)
	elif speed > pace+3.0: actor.flags |= Vehicle.BOOST

func _fly(v: Vehicle, delta: float) -> void:
	var target = brain.target
	var fighting := is_instance_valid(target)
	var mark := _ahead(v,4.0)
	var to := mark-v.global_position if mark.is_finite() else Vector3.ZERO
	to.y = 0
	if not mark.is_finite(): replan = minf(replan,.1)
	if fighting:
		# Aims ahead of them by as long as the bolts take.
		var from: Vector3 = v.pivot(0,v.global_transform)
		var lead: Vector3 = brain.aim_point+target.velocity*minf(.8,from.distance_to(brain.aim_point)/v.BOLT_SPEED)*.8
		_aim(from,lead,delta)
		if brain.reaction <= 0 and _on_target(from,lead,.990): _trigger()
	elif to.length() > .1:
		actor.rotation.y = rotate_toward(actor.rotation.y,atan2(-to.x,-to.z),delta*4.0)
		actor.pitch = move_toward(actor.pitch,0.0,delta)
	if _unstick(v,to.length() > 3.0,delta):
		if not actor.ride: return
		actor.wish = Vector2(back_way*.8,1)
		return
	if to.length() < .1: return
	var way := to.normalized()
	# It slides a long way, so it starts on the next leg early and eases off for a sharp one.
	var drift := v.linear_velocity-way*v.linear_velocity.dot(way)
	var push: Vector3 = way-Vector3(drift.x,0,drift.z)*.09
	if v.linear_velocity.length() > 10.0 and v.linear_velocity.normalized().dot(way) < .6: push = -v.linear_velocity.normalized()+way*.4
	push = push.limit_length(1.0)
	actor.wish = Vector2(push.dot(Basis(Vector3.UP,actor.rotation.y).x),push.dot(Basis(Vector3.UP,actor.rotation.y).z))
	if not fighting and to.length() > 24.0 and absf(angle_difference(v.global_rotation.y,atan2(-to.x,-to.z))) < .12: actor.flags |= Vehicle.BOOST

func _sit(v: Vehicle, delta: float) -> void:
	if is_instance_valid(brain.target):
		if v.seats[actor.seat].free:
			brain._look((brain.aim_point-actor.eye()).normalized(),delta)
			if brain.reaction <= 0: brain._attack()
			return
		var from: Vector3 = v.pivot(actor.seat,v.global_transform)
		_aim(from,brain.aim_point,delta)
		if brain.reaction <= 0 and _on_target(from,brain.aim_point,.992): _trigger()
		return
	# Eyes forward, and now and then over a shoulder.
	actor.rotation.y = rotate_toward(actor.rotation.y,v.global_rotation.y+sin(brain.sway*.55)*.9,delta*2.5)
	actor.pitch = move_toward(actor.pitch,-.05,delta)

func _aim(from: Vector3, at: Vector3, delta: float) -> void:
	brain._look((at-from).normalized(),delta)

func _on_target(from: Vector3, at: Vector3, close: float) -> bool:
	return (at-from).normalized().dot(-Basis.from_euler(Vector3(actor.pitch,actor.rotation.y,0)).z) > close

## Lower levels let go now and then, as they do with their own guns.
func _trigger() -> void:
	if brain.hold_fire > 0: return
	actor.flags |= actor.S_SHOOT
	var pause: Vector2 = brain.profile.pause
	if pause.y > 0 and brain.rng.randf() < .035: brain.hold_fire = .25+brain.rng.randf_range(pause.x,pause.y)*2.0
