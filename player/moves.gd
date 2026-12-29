extends RefCounted
## Hand-keyed weapon handling shared by the third-person soldier and the first-person view model.
## Everything is in gun space: metres and radians, -Z toward the muzzle. Presentation only; it follows
## the timers the server already runs and never changes them.

# Wrist positions in weapon space, shared by both views. The support palm
# extends about 5 cm forward from the wrist. The shotgun pose is pump-forward.
const SUPPORT := {
	"br": Vector3(-.045,-.089,-.270), "sniper": Vector3(-.045,-.116,-.235), "shotgun": Vector3(-.045,-.112,-.332),
	"smg": Vector3(-.045,-.114,-.136), "repeater": Vector3(-.040,-.126,-.185), "rocket": Vector3(-.040,-.136,-.185),
	"crystal": Vector3(-.046,-.098,-.158), "pistol": Vector3(-.052,-.139,.066), "sword": Vector3(-.26,.02,-.02)}
const GRIP := Vector3(.012,-.074,.070)
const TRIGGER := {
	"br": Vector3(.012,-.094,.069), "sniper": Vector3(.012,-.102,.136),
	"shotgun": Vector3(.010,-.094,.118), "pistol": Vector3(.010,-.088,.097),
	"rocket": Vector3(.010,-.094,.102), "smg": Vector3(.010,-.090,.102),
	"crystal": Vector3(.010,-.090,.102), "repeater": Vector3(.010,-.090,.102),
	"sword": Vector3(.075,-.007,.008)}

# The glove wraps a vertical grip. Open it around the thicker handles,
# or turn the knuckles under the sword with the index finger toward its guard.
static func grip_basis(id: String) -> Basis:
	match id:
		"sword": return Basis(Vector3.BACK,-1.15)*Basis(Vector3.RIGHT,-PI*.5)
		"smg","repeater","crystal","rocket": return Basis.from_scale(Vector3(1.34,1,1.23))
		"shotgun","pistol": return Basis.from_scale(Vector3(1.2,1,1.16))
	return Basis.IDENTITY

# Centre of the part each gun reloads through.
const FEED := {
	"br": Vector3(0,-.134,.128), "sniper": Vector3(0,-.110,-.060), "smg": Vector3(-.120,-.012,-.140), "pistol": Vector3(0,-.135,.020),
	"shotgun": Vector3(0,-.075,-.060), "rocket": Vector3(-.078,.020,.220), "crystal": Vector3(0,.075,-.170), "repeater": Vector3(0,0,.250)}
const BOLT := {"br": Vector3(.050,.030,-.100), "sniper": Vector3(.080,.030,.050), "smg": Vector3(.062,.035,-.060), "pistol": Vector3(0,.065,-.030)}
# Palm down across the top of a slide or crystal rack.
const OVERHAND := Basis(Vector3.FORWARD,Vector3.DOWN,Vector3.LEFT)
# From the feed to the wrist of a hand that is holding what goes in it.
const HOLD := Vector3(-.030,-.050,.055)
const POUCH := Vector3(-.170,-.400,.160)
const SHELL_TIME := .45
const SHOTGUN_LIFT := .20
const MAG_SWAP := .46
# A rocket reload lifts the launcher, loads one tube at a time, then lowers it again.
const ROCKET_LIFT := .16
const ROCKET_TIME := .89
const ROCKET_CLOSE := .16
# How long a gun takes to come back down when its reload is cut short.
const LOWER_TIME := .30
# What is left on the reload timer when a rocket reaches the bottom of its tube, 70% of the way through its turn.
const ROCKET_SEATED := ROCKET_CLOSE+ROCKET_TIME*.30
# The crystal seeker's rack is slapped home and its needles spring up. The repeater's cell locks with a twist.
const CRYSTAL_SLAP := 1.02
const CELL_TWIST := .75
const CELL_LOCK := .98

## How long a reload takes. For guns that load one round at a time, this is the time for a single round.
static func duration(id: String) -> float:
	if id == "shotgun": return SHOTGUN_LIFT+SHELL_TIME
	return ROCKET_LIFT+ROCKET_TIME+ROCKET_CLOSE if id == "rocket" else 1.45

## Eases between [time, value] keys, coming to rest at each one.
static func track(keys: Array, t: float) -> Vector3:
	if t <= keys[0][0]: return keys[0][1]
	for i in range(1,keys.size()):
		if t < keys[i][0]:
			return (keys[i-1][1] as Vector3).lerp(keys[i][1],smoothstep(0.0,1.0,(t-keys[i-1][0])/(keys[i][0]-keys[i-1][0])))
	return keys[-1][1]

static func bump(t: float, at: float, rise: float, fall: float) -> float:
	return smoothstep(at-rise,at,t)*(1.0-smoothstep(at,at+fall,t))

## `t` is seconds since the reload began, and `tube` is the rocket tube being filled, 0 or 1.
## `raised` falls from 1 to 0 as a gun that loads one round at a time is lowered again. Returns:
## move, turn: how the gun shifts. hand, wrist: support hand position and orientation.
## feed: how far the magazine is from its seat. spin: how far it is turned about the barrel.
## live: whether the gun has power.
## shown: whether the magazine (or the loose round) can be seen. bolt: 0 to 1.
static func handling(id: String, t: float, tube := 0, raised := 1.0) -> Dictionary:
	var rest: Vector3 = SUPPORT.get(id,SUPPORT.br)
	var seat: Vector3 = FEED.get(id,FEED.br)
	var hold := seat+HOLD
	var out := {"move": Vector3.ZERO, "turn": Vector3.ZERO, "hand": rest, "wrist": Basis.IDENTITY, "feed": Vector3.ZERO, "spin": 0.0, "live": true, "shown": true, "bolt": 0.0}
	if id in ["shotgun","rocket"]:
		# The clock loops back to the end of the lift for each additional round.
		var held := smoothstep(0.0,SHOTGUN_LIFT,t)
		var u := clampf((t-SHOTGUN_LIFT)/SHELL_TIME,0,1)
		var across := 0.0
		if id == "rocket":
			var loaded := ROCKET_LIFT+ROCKET_TIME
			u = clampf((t-ROCKET_LIFT)/ROCKET_TIME,0,1)
			held = smoothstep(0.0,ROCKET_LIFT,t)*(1.0-smoothstep(loaded,loaded+ROCKET_CLOSE,t))
			across = .156*tube
			hold.x += across
		held *= raised
		var reach := hold+(Vector3(-.10,-.24,.20) if id == "shotgun" else Vector3(-.16,-.20,.30))
		var cycle := track([[0.0,reach],[.18,reach],[.55,hold+Vector3(0,-.03,.05)],[.70,hold],[1.0,reach]],u)
		out.hand = rest.lerp(cycle,held)
		out.feed = out.hand-hold+Vector3(across,0,0)
		out.shown = held > .9 and u > .12 and u < .72
		var press := bump(u,.70,.10,.25)*held
		out.turn = Vector3(.34,.22,.42)*held+Vector3(.05,-.02,.03)*press if id == "shotgun" else Vector3(-.30,.20,-.10)*held+Vector3(-.05,0,0)*press
		out.move = Vector3(-.02,-.03,.02)*held+Vector3(0,.010,-.012)*press
		return out
	var seated := .66 if id == "pistol" else .70
	var rack := .98 if id == "pistol" else CRYSTAL_SLAP if id == "crystal" else CELL_LOCK if id == "repeater" else 1.10
	var bolt: Vector3 = BOLT.get(id,seat)+Vector3(-.064,.057,.052)
	# Roll the palm over before reaching across the action. The repeater
	# takes its cell from behind and needs an underhand push instead.
	if id == "repeater":
		bolt = hold
	else:
		var roll := smoothstep(seated+.07,rack-.05,t)
		if id == "crystal":
			hold = bolt
			roll = smoothstep(0.0,.16,t)
		out.wrist = Basis.IDENTITY.slerp(OVERHAND,roll*(1.0-smoothstep(rack+.13,1.42,t)))
	var pull := smoothstep(rack-.03,rack+.03,t)*(1.0-smoothstep(rack+.07,rack+.12,t))
	var yank := Vector3(0,-.05,.02)
	if id == "smg": yank = Vector3(-.07,0,0)
	if id == "crystal": yank = Vector3(0,.07,.02)
	if id == "repeater": yank = Vector3(0,0,.07)
	var clear := bolt+Vector3(-.115,.01,.015)
	if id == "crystal": clear = hold+Vector3(-.015,.105,.030)
	if id == "repeater": clear = hold
	out.hand = track([[0.0,rest],[.16,hold],[.21,hold],[.29,hold+yank*1.3],[.42,POUCH],[.48,POUCH],[seated-.09,hold+yank],
		[seated,hold],[seated+.08,hold+yank*.25],[rack-.13,clear],[rack-.05,bolt],[rack+.05,bolt+Vector3(0,0,.05)],[rack+.16,clear],[1.42,rest]],t)
	if id == "crystal":
		# Sweep around the side of the receiver when crossing between
		# the underside grip, the top rack and the ammo pouch.
		var around := bump(t,.08,.08,.08)+bump(t,.34,.05,.08)+bump(t,.56,.08,.05)+bump(t,1.34,.08,.08)
		out.hand.x -= .15*around
	if id == "repeater":
		# The hand stays on the cell through both turns: unlock, swap, lock.
		out.hand = track([[0.0,rest],[.13,hold],[.21,hold],[.30,hold+yank*1.3],[.42,POUCH],[.48,POUCH],[seated-.09,hold+yank],
			[seated,hold],[rack+.10,hold],[1.42,rest]],t)
		out.spin = CELL_TWIST*(smoothstep(.13,.21,t)-smoothstep(rack-.12,rack,t))
		out.live = t < .18 or t > rack
	if t > .21 and t < seated: out.feed = out.hand-hold
	out.shown = t < .36 or t > MAG_SWAP
	if id == "repeater":
		var holding := smoothstep(.10,.13,t)*(1.0-smoothstep(rack+.10,rack+.20,t))
		var turned := Basis(Vector3.BACK,out.spin*holding)
		var from_axis: Vector3 = out.hand-seat
		out.hand = seat+turned*from_axis
		out.wrist = turned
	out.bolt = pull
	# The gun rolls its feed toward the off hand, jolts as the magazine seats, then rolls back over to be charged.
	out.turn = track([[0.0,Vector3.ZERO],[.17,Vector3(.24,.12,-.42)],[.45,Vector3(.30,.16,-.50)],[seated,Vector3(.26,.12,-.44)],
		[rack-.04,Vector3(.08,.10,.38)],[rack+.10,Vector3(.10,.08,.34)],[1.43,Vector3.ZERO]],t)
	out.move = track([[0.0,Vector3.ZERO],[.18,Vector3(-.025,-.010,.035)],[seated,Vector3(-.025,-.012,.035)],[rack,Vector3(-.010,-.020,.030)],[1.43,Vector3.ZERO]],t)
	var jolt := bump(t,seated+.02,.03,.16)
	var tug := bump(t,.25,.04,.12)
	out.turn += Vector3(.09,0,.03)*jolt+Vector3(-.07,0,0)*tug+Vector3(.05,-.02,0)*pull
	if id == "crystal":
		# The slap knocks the whole gun down.
		var slap := bump(t,rack+.02,.03,.16)
		out.turn += Vector3(-.10,0,.05)*slap
		out.move += Vector3(0,-.022,0)*slap
	elif id == "repeater":
		# Turning the cell twists the gun against the other hand.
		out.turn += Vector3(0,0,.16)*(bump(t,.20,.06,.10)-bump(t,rack,.10,.14))
	out.move += Vector3(0,.022,0)*jolt+Vector3(0,-.012,0)*tug+Vector3(0,0,.014)*pull
	return out

## Moves a gun's magazine to match. `parts` maps marker names to {node, rest}.
static func feed(parts: Dictionary, state: Dictionary, active: bool) -> void:
	if not parts.has("Mag"): return
	var node: Node3D = parts.Mag.node
	if not is_instance_valid(node): return
	var loose: bool = node.has_meta("loose")
	node.visible = state.shown if active else not loose
	node.position = parts.Mag.rest+(state.feed if active else Vector3.ZERO)
	node.rotation.z = state.spin if active else 0.0
	var arc := node.get_parent().get_node_or_null("Arc") as Node3D
	if arc: arc.visible = not active or state.live

static func parts_of(model: Node3D, ids: Array) -> Dictionary:
	var found := {}
	for id: String in ids:
		var node := model.find_child(id,true,false) as Node3D
		if node: found[id] = {"node": node, "rest": node.position}
	return found
