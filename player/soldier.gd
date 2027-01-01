extends Node3D
## The third-person body. Every pose is computed from the actor's motion each tick, in layers:
## a gait whose boots travel with the ground, planted feet that step to follow a turn, springs that give
## the torso, gun and head weight, and hand-keyed weapon handling on top.
## The body uses a capsule. Headshots follow the helmet joint.

## Came down from a jump or a drop.
signal landed

const Armor = preload("res://player/soldier_mesh.gd")
const Moves = preload("res://player/moves.gd")
const THIGH := .445
const SHIN := .405
# Hip to ankle with the knee still slightly bent.
const REACH := .8415
const TOE_PIVOT := Vector3(0,-.070,-.112)
const SOLE := .092
const BICEP := .295
const FOREARM := .253
const WAIST := .165
enum {STAND, MOVE, AIR}
# Relaxed rifle stance: left boot leads, right boot trails and turns out. x, z, yaw.
const STANCE := [Vector3(-.185,-.205,.10), Vector3(.200,.175,-.46)]
# Down on the right knee, left shin upright.
const KNEEL := [Vector3(-.165,-.330,.08), Vector3(.170,.150,-.22)]

var hips := Node3D.new()
var impact_pivot := Node3D.new()
var waist := Node3D.new()
var spine := Node3D.new()
var head := Node3D.new()
var weapon_mount := Node3D.new()
var legs: Array[Array] = []
var arms: Array[Array] = []
var toes: Array[Node3D] = []
var kneecaps: Array[Node3D] = []
var pauldrons: Array[Node3D] = []
var phase := 0.0
var pelvis_yaw := 0.0
var breath := 0.0
var stride := 0.0
var run := 0.0
var kick := 0.0
## How far the gun is lowered across the chest.
var stow := 0.0
var travel := Vector3.FORWARD
var crouch := 0.0
var airborne := 0.0
var action := ""
var action_time := 0.0
# A blow that lands holds the pose for a moment, which is what gives it weight.
var freeze := 0.0
var aim_weight := 0.0
var reload_weight := 0.0
var strike_weight := 0.0
var throw_weight := 0.0
var was_grounded := true
var local_body := false
## Menu pose, from shouldered to low ready.
var low_ready := 0.0
## Lets the gun sink to low ready by itself after a quiet spell. Off for posed figures.
var relaxes := false
var quiet := 0.0
var calm := 0.0
## Set by an owner standing in a physics world: boots then follow ramps and steps.
var probe := false

var mode := STAND
var spin := 0.0
var last_yaw := 0.0
var last_origin := Vector3.ZERO
var last_drift := Vector3.ZERO
var last_look := 0.0
var fall_speed := 0.0
var alert := 0.0
var draw := 0.0
var since_shot := 9.0
var shot := ""
var reload_clock := 0.0
## Which rocket tube is being loaded: see Moves.handling().
var reload_tube := 0
## Falls from 1 to 0 while the gun is lowered after a reload. The clock stands still until it is down.
var reload_raised := 1.0
var lowering := 0.0
var held := ""
var parts := {}
var still := 0.0
# Springs hold [value, speed].
var lean := [Vector3.ZERO, Vector3.ZERO]
var shove := [Vector3.ZERO, Vector3.ZERO]
var sway := [Vector3.ZERO, Vector3.ZERO]
var recoil := [0.0, 0.0]
var bounce := [0.0, 0.0]
# Per boot, in world space: where it stands, and the step that is moving it.
var plant := [Vector3.ZERO, Vector3.ZERO]
var plant_yaw := [0.0, 0.0]
var step := [1.0, 1.0]
var step_time := [.25, .25]
var step_from := [Vector3.ZERO, Vector3.ZERO]
var step_yaw := [0.0, 0.0]
# Per boot, relative to the actor: the pose shown last, and what is left of a change of mode.
var shown := [Vector4.ZERO, Vector4.ZERO]
var shown_pitch := [0.0, 0.0]
var carry := [Vector4.ZERO, Vector4.ZERO]
var carry_pitch := [0.0, 0.0]
var ground := [0.0, 0.0]
var slope := [Vector3.UP, Vector3.UP]

func build(tint: Color, first_person: bool) -> void:
	local_body = first_person
	var paint := Armor.paint_for(tint)
	var marking := Armor.TRIM
	add_child(hips)
	hips.add_child(impact_pivot)
	impact_pivot.name = "UpperArmor"
	impact_pivot.position.y = .104
	impact_pivot.add_child(waist)
	impact_pivot.add_child(spine)
	spine.add_child(head)
	spine.add_child(weapon_mount)
	for side: int in [-1,1]:
		var leg_nodes := _joints(hips)
		var arm_nodes := _joints(spine)
		var knee := Node3D.new()
		hips.add_child(knee)
		kneecaps.append(knee)
		leg_nodes[1].set_meta("with",[knee])
		var toe := Node3D.new()
		toe.position = TOE_PIVOT
		var cap := Node3D.new()
		leg_nodes[2].add_child(toe)
		spine.add_child(cap)
		legs.append(leg_nodes)
		arms.append(arm_nodes)
		toes.append(toe)
		pauldrons.append(cap)
		# Plates on a joint of their own fall with the limb they belong to.
		leg_nodes[2].set_meta("with",[toe])
		arm_nodes[0].set_meta("with",[cap])
	spine.set_meta("with",[waist])
	_dress(paint,marking,first_person)
	reset_pose()

# Sculpting is slow enough to drop frames when someone joins, so each colour is only done once.
static var wardrobe := {}

func _dress(paint: Color, marking: Color, first_person: bool) -> void:
	var joints: Array = [hips,waist,spine,head]
	for side in 2: joints.append_array(legs[side]+arms[side]+[toes[side],kneecaps[side],pauldrons[side]])
	var key := [paint,first_person]
	if wardrobe.has(key):
		for piece: Array in wardrobe[key]:
			var mesh := MeshInstance3D.new()
			mesh.mesh = piece[1]
			mesh.material_override = piece[2]
			mesh.cast_shadow = piece[3]
			var parent: Node3D = joints[piece[0]]
			if piece[4]:
				parent = Node3D.new()
				joints[piece[0]].add_child(parent)
			parent.add_child(mesh)
		return
	Armor.pelvis(hips,paint)
	Armor.abdomen(waist,paint,first_person)
	Armor.torso(spine,paint,marking,first_person)
	Armor.helmet(head,paint,first_person)
	for side in 2:
		Armor.leg(legs[side],toes[side],kneecaps[side],side*2-1,paint)
		Armor.arm(arms[side],pauldrons[side],side*2-1,paint,marking,first_person)
	var pieces := []
	for i in joints.size():
		for child in joints[i].get_children():
			# The waist lining sits on a node of its own, which keeps it out of the ragdoll.
			var apart: bool = child not in joints and not child is MeshInstance3D and child.get_child_count() == 1 and child.get_child(0) is MeshInstance3D
			var mesh: Node = child.get_child(0) if apart else child
			if mesh is MeshInstance3D: pieces.append([i,mesh.mesh,mesh.material_override,mesh.cast_shadow,apart])
	wardrobe[key] = pieces

func _joints(parent: Node3D) -> Array[Node3D]:
	var joints: Array[Node3D] = []
	for i in 3:
		var joint := Node3D.new()
		parent.add_child(joint)
		joints.append(joint)
	return joints

func reset_pose() -> void:
	for id: String in ["phase","breath","stride","run","kick","stow","quiet","calm","crouch","airborne","aim_weight","action_time",
			"spin","last_look","fall_speed","alert","draw","reload_clock","still"]: set(id,0.0)
	pelvis_yaw = STANCE_YAW
	since_shot = 9.0
	was_grounded = true
	mode = STAND
	travel = Vector3.FORWARD
	last_drift = Vector3.ZERO
	for spring: Array in [lean,shove,sway]: spring.fill(Vector3.ZERO)
	recoil.fill(0.0)
	bounce.fill(0.0)
	ground.fill(0.0)
	slope.fill(Vector3.UP)
	carry.fill(Vector4.ZERO)
	carry_pitch.fill(0.0)
	_replant()
	pose(0, Vector3.ZERO, true, false, false, 0, "br", 0)

## Hands over a newly built world model, whose moving parts the body works from now on.
func arm(model: Node3D, id: String) -> void:
	parts = Moves.parts_of(model,["Mag","Pump","Bolt","Slide"])
	Moves.feed(parts,{},false)
	if held != id: draw = 1.0
	held = id
	since_shot = 9.0
	reload_clock = 0.0
	_raise_again()

func play_action(id: String) -> void:
	match id:
		"frag", "sword", "melee":
			action = id
			action_time = LENGTH[id]
			freeze = 0.0
			alert = 1.2
		"br", "shotgun", "sniper", "rocket", "pistol", "smg", "repeater", "crystal":
			var power := 1.0 if id in ["rocket","shotgun","sniper"] else (.62 if id == "pistol" else .30)
			recoil[1] += power*26.0
			alert = 1.4
			since_shot = 0.0
			shot = id
			draw = 0.0

const LENGTH := {"frag": .54, "sword": .42, "melee": .58}
## How far through the current strike the body is, 0 to 1.
func swing() -> float:
	return 1.0-action_time/LENGTH.get(action,.42)

## Lines the strike up with the moment it actually connects.
func connect_blow() -> void:
	action = "melee"
	action_time = LENGTH.melee*.70
	freeze = .075

## A hit from `direction` (pointing the way the blow travels, relative to the actor) rocks the body.
func flinch(direction: Vector3, strength: float) -> void:
	# Capped, so a burst cannot rock the head out of the capsule that shots are tested against.
	alert = maxf(alert,1.2)
	shove[1] = ((shove[1] as Vector3)+direction.limit_length(1.0)*strength*19.0).limit_length(21.0)

func _spring(channel: Array, target: Variant, stiffness: float, damping: float, delta: float) -> void:
	var left := minf(delta,.1)
	while left > 0.0:
		var slice := minf(left,.008)
		left -= slice
		channel[1] += ((target-channel[0])*stiffness*stiffness-channel[1]*2.0*damping*stiffness)*slice
		channel[0] += channel[1]*slice

func _here() -> Transform3D:
	return Transform3D(Basis(Vector3.UP,global_rotation.y),global_position) if is_inside_tree() else Transform3D.IDENTITY

const STANCE_YAW := -.30
## Metres per second downward. Ramps and low kerbs stay under it.
const HARD_LANDING := 2.5

## `low` runs from 0 standing to 1 crouched.
func pose(delta: float, motion: Vector3, grounded: bool, low: float, aim: bool, look: float, weapon: String, reload_left: float) -> void:
	var impact := fall_speed if grounded and not was_grounded else 0.0
	var here := _here()
	var yaw := here.basis.get_euler().y
	if here.origin.distance_to(last_origin) > 2.0:
		# Spawned or teleported: nothing carries over.
		last_yaw = yaw
		last_drift = here.basis*Vector3(motion.x,0,motion.z)
		ground.fill(0.0)
		carry.fill(Vector4.ZERO)
		_replant()
	last_origin = here.origin
	var planar := Vector3(motion.x,0,motion.z)
	var speed := planar.length()
	_sense(delta,here,yaw,motion,look,grounded)
	stride = move_toward(stride,clampf(speed/5.6,0,1) if grounded else 0.0,delta*6)
	breath = fmod(breath+delta*1.55,TAU*8.0)
	crouch = low
	aim_weight = move_toward(aim_weight,float(aim),delta*7)
	airborne = move_toward(airborne,float(not grounded),delta*(9.0 if grounded else 7.0))
	alert = maxf(0,alert-delta)
	draw = move_toward(draw,0,delta/.34)
	since_shot += delta
	if freeze > 0: freeze -= delta
	else: action_time = maxf(0,action_time-delta)
	still = still+delta if speed < .2 and grounded else 0.0
	_track_reload(delta,weapon,reload_left)
	strike_weight = sin(PI*pow(swing(),.65)) if action_time > 0 and action != "frag" else 0.0
	throw_weight = action_time/.54 if action == "frag" else 0.0

	var reversed := false
	if speed > .12:
		var heading := planar/speed
		if mode == STAND or travel.dot(heading) < -.2:
			# Reversing: lead off again with whichever boot now trails, and ease out of the old stride.
			travel = heading
			reversed = mode == MOVE
		else:
			travel = travel.lerp(heading,1.0-exp(-delta*14)).normalized()
	var next := AIR if not grounded else (MOVE if speed > (.2 if mode == MOVE else .45) else STAND)
	var transition := next != mode or reversed
	if transition: _begin(next)

	var backpedal := maxf(0.0,travel.z)
	# 0 while walking, 1 at a full run: blends a grounded walk into a run with a flight phase.
	run = smoothstep(.62,.97,stride)*(1.0-crouch)
	kick = run*(1.0-backpedal)
	# Cadence climbs to a brisk walk, then a runner mostly lengthens the stride.
	var cadence := lerpf(1.12,1.86,smoothstep(0,.55,stride))+stride*(.62*backpedal+.12*absf(travel.x))
	# Short quick steps while crouched, or the trailing knee would scrape the floor.
	cadence *= 1.0+.40*crouch
	var walk_contact := lerpf(.62,.53,smoothstep(.2,.55,stride))
	var distance := minf(speed,5.6)/cadence
	# Never plant a boot further apart than the leg can cover, or it would skate.
	var span := lerpf(.79,.865-.11*absf(travel.x),kick)
	var longest := lerpf(span,.70,sqrt(backpedal))/maxf(distance,.01)
	var contact := minf(minf(lerpf(walk_contact,.30,kick)+.04*run*backpedal+crouch*.12,.8),longest)
	if mode == MOVE: phase = fposmod(phase+delta*cadence*TAU,TAU)
	var weight := stride*(1.0-airborne)
	_carry_gun(delta,weapon)

	# Boots first, relative to the actor: x, y, z and yaw, with pitch kept apart.
	if mode == STAND: _shuffle(delta,here,yaw)
	var goals := [Vector4.ZERO,Vector4.ZERO]
	# How much of the body each boot holds up: 1 on the floor, 0 in mid-swing.
	var loaded := [0.0,0.0]
	var ease := exp(-delta*13.0)
	for i in 2:
		var foot: Array
		match mode:
			STAND: foot = _stand(i,here,yaw)
			MOVE: foot = _gait(i,contact,distance)
			_: foot = _hang(i,motion.y)
		if transition:
			carry[i] = shown[i]-foot[0]
			carry_pitch[i] = shown_pitch[i]-foot[1]
		carry[i] *= ease
		carry_pitch[i] *= ease
		goals[i] = foot[0]+carry[i]
		var pitch: float = foot[1]+carry_pitch[i]
		loaded[i] = foot[2]
		_feel_ground(i,here,goals[i],delta)
		shown_pitch[i] = pitch

	var loading := sin(phase-contact*PI-.24*run)
	# How far through its stance the supporting boot is: 0 at touchdown, toe-off and in flight.
	var support := 0.0
	for index in 2:
		var t := fposmod(phase/TAU+index*.5,1.0)
		if t < contact: support = maxf(support,sin(PI*t/contact))
	_place_hips(delta,here,yaw,weight,loading,support,contact,backpedal,goals,loaded)
	for i in 2:
		if loaded[i] < 1.0: goals[i] = _within_reach(i,goals[i])
		shown[i] = goals[i]
		_pose_leg(i,goals[i],shown_pitch[i],loaded[i] >= 1.0)
	_place_torso(look,weight,loading,backpedal)
	_pose_arms(look,weapon,weight)
	if impact > HARD_LANDING: landed.emit()
	was_grounded = grounded

## Running ahead with nothing to shoot at, the gun rides lower and across the chest. Sidesteps keep it level.
## It drops at leisure but comes up at once, and a jump leaves it where it was.
func _carry_gun(delta: float, weapon: String) -> void:
	var goal := kick*smoothstep(.35,.85,-travel.z)*stride if mode == MOVE else (stow if mode == AIR else 0.0)
	var busy := alert > 0 or aim_weight > 0 or reload_clock > 0 or draw > 0
	# Standing or walking about, the arms tire of aiming at nothing.
	quiet = 0.0 if not relaxes or busy or absf(last_look) > .35 or crouch > .1 or mode == AIR else quiet+delta
	var rested := .85*(1.0-run) if quiet > 1.6 and weapon not in ["rocket","sword","flag"] else 0.0
	calm = move_toward(calm,rested,delta*(1.7 if rested > calm else (10.0 if busy else 4.0)))
	if busy: goal = 0.0
	stow = move_toward(stow,goal,delta*(2.4 if goal > stow else (14.0 if busy else 5.0)))

## Someone in a vehicle. `style` is how they sit, `turn` how far the seat faces from where they look, and `grips` what
## their hands are on, relative to the seat. With no grips they hold their own gun.
func occupy(delta: float, style: String, turn: float, look: float, weapon: String, reload_left: float, aim: bool, grips: Array) -> void:
	var here := _here()
	last_origin = here.origin
	_sense(delta,here,here.basis.get_euler().y,Vector3.ZERO,look,true)
	breath = fmod(breath+delta*1.55,TAU*8.0)
	stride = 0.0
	run = 0.0
	kick = 0.0
	crouch = 0.0
	airborne = 0.0
	mode = STAND
	was_grounded = true
	aim_weight = move_toward(aim_weight,float(aim),delta*7)
	alert = maxf(0,alert-delta)
	draw = move_toward(draw,0,delta/.34)
	since_shot += delta
	action_time = maxf(0,action_time-delta)
	_track_reload(delta,weapon,reload_left)
	strike_weight = 0.0
	throw_weight = action_time/.54 if action == "frag" else 0.0
	_carry_gun(delta,weapon)
	var standing := style == "gun"
	var astride := style == "astride"
	# Looking behind them, they swing their knees round as well.
	var swivel := turn if standing else signf(turn)*maxf(0.0,absf(turn)-1.25)
	var facing := Basis(Vector3.UP,turn-swivel if not standing else turn)
	pelvis_yaw = facing.get_euler().y
	hips.transform = Transform3D(facing*Basis(Vector3.RIGHT,-.06 if standing else (-.42 if astride else .20)),facing*(Vector3(0,.885,.04) if standing else (Vector3(0,.50,.10) if astride else Vector3(0,.34,.16))))
	var inverse := hips.transform.affine_inverse()
	for i in 2:
		var side := i*2-1
		var at := Vector3(side*.20,SOLE,.10-side*.09) if standing else Vector3(side*.15,SOLE+.03,-.50+(side*.05 if style == "drive" else 0.0))
		if astride: at = Vector3(side*.30,SOLE+.05,.14)
		var boot := facing*Basis(Vector3.UP,-side*(.22 if standing else .08))*Basis(Vector3.RIGHT,0.0 if standing else .22)
		_place_limb(legs[i],Vector3(side*.122,0,0),inverse*(facing*at),inverse.basis*(facing*Vector3(side*(.5 if astride else .16),.6 if not standing else .05,-1)),THIGH,SHIN,-1.0)
		legs[i][2].basis = inverse.basis*boot
		kneecaps[i].transform = Transform3D((legs[i][0] as Node3D).basis.slerp((legs[i][1] as Node3D).basis,.55),(legs[i][1] as Node3D).position)
		toes[i].rotation.x = 0.0
	_place_torso(look,0.0,0.0,0.0)
	if grips.is_empty():
		_pose_arms(look,weapon,0.0)
		return
	var chest := hips.transform*spine.transform
	var back := chest.affine_inverse()
	for i in 2:
		var side := i*2-1
		var hand: Vector3 = back*(grips[i] as Vector3)
		var start := Vector3(side*.236,.404,.018)
		start += (hand-start).normalized()*clampf(start.distance_to(hand)-(BICEP+FOREARM-.01),0.0,.10)
		_place_limb(arms[i],start,hand,Vector3(side*.55,-1,.25),BICEP,FOREARM,1.0)
		# Palms forward, closed round the grip.
		arms[i][2].basis = back.basis*Basis(Vector3.RIGHT,-1.35)
		pauldrons[i].transform = Transform3D(Basis((arms[i][0] as Node3D).basis.get_rotation_quaternion().slerp(Quaternion.IDENTITY,.58)),start)

## Your own body is mostly hidden, since you look out of it. From outside a vehicle all of it shows.
func reveal(whole: bool) -> void:
	local_body = not whole
	for mesh: MeshInstance3D in find_children("*","MeshInstance3D",true,false):
		if weapon_mount.is_ancestor_of(mesh): continue
		if whole and mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			mesh.set_meta("unseen",true)
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		elif not whole and mesh.has_meta("unseen"):
			mesh.remove_meta("unseen")
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY

## Turns raw motion into the forces the springs react to.
func _sense(delta: float, here: Transform3D, yaw: float, motion: Vector3, look: float, grounded: bool) -> void:
	var drift := here.basis*Vector3(motion.x,0,motion.z)
	if delta > 0:
		var push := here.basis.inverse()*(drift-last_drift)/delta/30.0
		_spring(lean,push.limit_length(1.0)*float(grounded),11.0,.72,delta)
		var turning := clampf(angle_difference(last_yaw,yaw)/delta,-14,14)
		spin = lerpf(spin,turning,1.0-exp(-delta*16))
		var nod := clampf((look-last_look)/delta,-10,10)
		_spring(sway,Vector3(-nod*.012,-spin*.016,spin*.010),20.0,.55,delta)
		_spring(shove,Vector3.ZERO,15.0,.50,delta)
		_spring(recoil,0.0,24.0,.62,delta)
		_spring(bounce,0.0,14.0,.62,delta)
	last_drift = drift
	last_yaw = yaw
	last_look = look
	if not grounded:
		if was_grounded and motion.y > 2.0: bounce[1] = 1.1
		fall_speed = maxf(0,-motion.y)
	elif not was_grounded:
		# Knees and spine soak up the landing.
		bounce[1] = -clampf(fall_speed*.50,.5,3.2)
		fall_speed = 0.0

func reload_handling(weapon: String) -> Dictionary:
	return Moves.handling(weapon,reload_clock,reload_tube,reload_raised)

func _raise_again() -> void:
	lowering = 0.0
	reload_raised = 1.0

func _track_reload(delta: float, weapon: String, reload_left: float) -> void:
	if reload_left <= 0:
		# Guns that load one round at a time can stop anywhere, so they are lowered from wherever they were.
		if reload_clock > 0 and weapon in ["shotgun","rocket"]:
			lowering += delta/Moves.LOWER_TIME
			reload_raised = 1.0-smoothstep(0.0,1.0,lowering)
			reload_weight = minf(reload_weight,reload_raised)
			if lowering < 1.0: return
		if reload_clock > 0: Moves.feed(parts,{},false)
		reload_clock = 0.0
		reload_weight = 0.0
		_raise_again()
		return
	_raise_again()
	# Remote players' timers arrive in steps; run a smooth clock and only correct real drift.
	var truth := Moves.duration(weapon)-reload_left
	reload_clock += delta
	if absf(reload_clock-truth) > .12: reload_clock = truth
	reload_clock = maxf(reload_clock,.001)
	reload_weight = sin(PI*clampf(reload_clock/Moves.duration(weapon),0,1))

func _begin(next: int) -> void:
	var here := _here()
	if next == STAND:
		# Stand where the boots already are, and let small steps gather the stance.
		for i in 2:
			var at: Vector4 = shown[i]
			plant[i] = here*Vector3(at.x,0,at.z)
			plant_yaw[i] = here.basis.get_euler().y+at.w
			step[i] = 1.0
	elif next == MOVE:
		# The trailing boot swings first.
		var behind := 0 if travel.dot(Vector3(shown[0].x,0,shown[0].z)) < travel.dot(Vector3(shown[1].x,0,shown[1].z)) else 1
		if mode != AIR: phase = (1-behind)*PI
	mode = next

func _ideal(i: int) -> Vector3:
	return (STANCE[i] as Vector3).lerp(KNEEL[i],crouch)

func _replant() -> void:
	var here := _here()
	for i in 2:
		var home := _ideal(i)
		plant[i] = here*Vector3(home.x,0,home.y)
		plant_yaw[i] = here.basis.get_euler().y+home.z
		step[i] = 1.0
		shown[i] = Vector4(home.x,SOLE,home.y,home.z)

## Feet stay where they are planted until the body has turned or drifted too far over them, then step one at a time.
func _shuffle(delta: float, here: Transform3D, yaw: float) -> void:
	var hurry := clampf(absf(spin)/7.0,0,1)
	var worst := -1
	var worst_error := lerpf(.085,.13,hurry)
	for i in 2:
		if step[i] < 1.0:
			step[i] = minf(1.0,step[i]+delta/step_time[i])
		var home := _ideal(i)
		var local := here.affine_inverse()*(plant[i] as Vector3)
		var error := Vector2(local.x-home.x,local.z-home.y).length()+absf(angle_difference(yaw+home.z,plant_yaw[i]))*.16
		if step[i] >= 1.0 and error > worst_error:
			worst = i
			worst_error = error
	if worst < 0: return
	var other: float = step[1-worst]
	# One boot stays down unless the turn is so quick that they have to overlap.
	if other < lerpf(1.0,.55,hurry): return
	var ahead := yaw+spin*lerpf(.12,.17,hurry)
	var home := _ideal(worst)
	step_from[worst] = plant[worst]
	step_yaw[worst] = plant_yaw[worst]
	plant[worst] = here.origin+Vector3(home.x,0,home.y).rotated(Vector3.UP,ahead)
	plant_yaw[worst] = ahead+home.z
	step[worst] = 0.0
	step_time[worst] = lerpf(.27,.16,hurry)

func _stand(i: int, here: Transform3D, yaw: float) -> Array:
	var u: float = step[i]
	var glide := smoothstep(0.0,1.0,u)
	var at: Vector3 = (step_from[i] as Vector3).lerp(plant[i],glide) if u < 1.0 else plant[i]
	var facing: float = lerp_angle(step_yaw[i],plant_yaw[i],glide) if u < 1.0 else plant_yaw[i]
	var local := here.affine_inverse()*Vector3(at.x,here.origin.y,at.z)
	var lift := sin(PI*u)*(.05+.10*minf(1.0,(step_from[i] as Vector3).distance_to(plant[i]))) if u < 1.0 else 0.0
	# Kneeling rests the trailing leg on the ball of the foot.
	var pitch := -.85*crouch*float(i) + (sin(TAU*u)*-.22 if u < 1.0 else 0.0)
	return [Vector4(local.x,_sole(pitch)+lift,local.z,angle_difference(yaw,facing)),pitch,1.0 if u >= 1.0 else 0.0]

## Ankle height that keeps the lowest edge of the boot on the floor. The toe joint bends, so the boot rolls over its ball.
func _sole(pitch: float) -> float:
	if pitch < 0: return SOLE+TOE_PIVOT.y*(1.0-cos(pitch))+TOE_PIVOT.z*sin(pitch)
	return SOLE*cos(pitch)+.098*sin(pitch)

# The boot leaves and returns at ground speed. Ease the leg through the
# recovery, then extend past the landing spot and sweep back into contact.
func _swing_offset(u: float, span: float, free_distance: float) -> float:
	var edge := .105
	var over := free_distance*edge*.5
	if u < edge: return -free_distance*u*(1.0-.5*u/edge)
	if u > 1.0-edge:
		var remaining := 1.0-u
		return span+free_distance*remaining*(1.0-.5*remaining/edge)
	return lerpf(-over,span+over,smoothstep(edge,1.0-edge,u))

func _gait(index: int, contact: float, distance: float) -> Array:
	var side := -1 if index == 0 else 1
	var t := fposmod(phase/TAU+index*.5,1.0)
	var span := distance*contact
	# Runners land a little ahead of the hips and push off well behind them.
	var ahead := span*lerpf(.5,.37+.045*absf(travel.x),kick)
	var offset: float
	var lift := 0.0
	var pitch: float
	var bearing := 1.0
	var forward_roll := -travel.z
	if t < contact:
		# The boot travels back exactly as fast as the actor advances during contact.
		var stance := t/contact
		offset = lerpf(ahead,ahead-span,stance)
		var heel := lerpf(.24,.08,run)*(1.0-smoothstep(0,.24,stance))
		var push := lerpf(.62,.80,kick)*smoothstep(lerpf(.55,.37,kick),1.0,stance)
		pitch = (heel-push)*forward_roll
		# Going sideways or backward the heel still peels a little as the leg trails.
		pitch -= .30*smoothstep(.6,1.0,stance)*(1.0-absf(forward_roll))
	else:
		var swing := (t-contact)/(1.0-contact)
		# The hips start down to meet the floor before the boot does, and let go of it gradually.
		bearing = maxf(smoothstep(.62,1.0,swing),1.0-smoothstep(0.0,.25,swing))
		# Walking: a low arc. Running: the heel folds up behind, the knee drives
		# through high, the shin reaches forward and paws back into the next strike.
		offset = ahead-span+_swing_offset(swing,span,distance-span)
		var walk_lift := sin(PI*swing)*(.10-.03*crouch-.03*maxf(0,travel.z))
		var peak := lerpf(.48,.32,kick)
		var arc := sin(PI*.5*minf(swing/peak,1.0))*(1.0-smoothstep(peak,1.0,swing))
		var run_lift := arc*lerpf(.12,.36,kick)
		lift = lerpf(walk_lift,run_lift,run)
		pitch = -lerpf(.62,.80,kick)-.36*kick*smoothstep(0,.27,swing)
		pitch = lerpf(pitch,lerpf(.24,.08,run),smoothstep(.27,.88,swing))*forward_roll
		pitch -= .30*(1.0-smoothstep(.1,.8,swing))*(1.0-absf(forward_roll))
	pitch *= stride
	var track := lerpf(.128,.088,run)
	var ankle := Vector3(side*(track+.045*crouch+.03*absf(travel.x)),0,side*.035*(1.0-run)).rotated(Vector3.UP,pelvis_yaw)
	ankle += travel*offset
	var yaw := pelvis_yaw-side*.07
	# Pivot about the heel on landing and the ball on push-off.
	var pivot := Vector3(0,-SOLE,.098) if pitch > 0 else TOE_PIVOT
	var roll := pivot.z*(1.0-cos(pitch))-pivot.y*sin(pitch)
	ankle += Vector3.BACK.rotated(Vector3.UP,yaw)*roll*(1.0-smoothstep(.0,.31,lift))
	return [Vector4(ankle.x,_sole(pitch)+lift*stride,ankle.z,yaw),pitch,bearing]

## Airborne legs: one knee drives up on the way out, both gather at the top and reach for the ground coming down.
func _hang(index: int, climb: float) -> Array:
	var up := smoothstep(-1.0,5.0,climb)
	var down := smoothstep(.5,-5.5,climb)
	var peak := 1.0-maxf(up,down)
	var lead := index == 0
	var rise := Vector3(-.120,.36,-.22) if lead else Vector3(.130,.09,.30)
	var gather := Vector3(-.140,.27,-.17) if lead else Vector3(.150,.22,.33)
	var reach := Vector3(-.165,.070,-.20) if lead else Vector3(.180,.060,.12)
	var at := (rise*up+gather*peak+reach*down)/(up+peak+down)
	at.y = lerpf(at.y,.16,crouch*.7)
	at += travel*-.05*stride
	var pitch := (-.20 if lead else -1.05)*up+(-.30 if lead else -1.00)*peak+(.05 if lead else -.35)*down
	return [Vector4(at.x,at.y,at.z,pelvis_yaw-(-.06 if lead else .12)),pitch,0.0]

func _feel_ground(i: int, here: Transform3D, foot: Vector4, delta: float) -> void:
	var height := 0.0
	var normal := Vector3.UP
	if probe and mode != AIR and is_inside_tree():
		var over := here*Vector3(foot.x,0,foot.z)
		var query := PhysicsRayQueryParameters3D.create(over+Vector3.UP*.55,over+Vector3.DOWN*.60,1)
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty() and hit.normal.y > .6:
			height = clampf(hit.position.y-here.origin.y,-.42,.42)
			normal = here.basis.inverse()*hit.normal
	var follow := 1.0-exp(-delta*26.0)
	ground[i] = lerpf(ground[i],height,follow)
	slope[i] = (slope[i] as Vector3).lerp(normal,follow).normalized()

func _place_hips(delta: float, here: Transform3D, yaw: float, weight: float, loading: float, support: float, contact: float,
		backpedal: float, goals: Array, loaded: Array) -> void:
	var moving := float(mode == MOVE)
	var at := Vector3.ZERO
	var turn := STANCE_YAW*(1.0-.35*crouch)
	if mode == STAND:
		# Hips follow the feet, not the aim: the waist takes up the difference until the feet catch up.
		var twist := 0.0
		for i in 2: twist += angle_difference(yaw+_ideal(i).z,plant_yaw[i])*.5
		turn += clampf(twist,-.85,.85)
		var shift := sin(breath*.5)*.014*smoothstep(1.0,3.0,still)
		at = Vector3((goals[0].x+goals[1].x)*.42+shift,0,(goals[0].z+goals[1].z)*.42)
		for i in 2:
			# Weight moves over the standing leg while the other one steps.
			if step[i] < 1.0: at += Vector3(goals[1-i].x,0,goals[1-i].z)*.22*sin(PI*step[i])
	elif mode == MOVE:
		# Turn the hips into a sidestep while the shoulders keep the weapon on target.
		turn = -travel.x*(.92-.25*backpedal)-.10*(1.0-run)*(1.0-absf(travel.x))
	else:
		turn = -.18
	pelvis_yaw = lerp_angle(pelvis_yaw,turn,1.0-exp(-delta*(12.0 if mode == MOVE else 15.0)))
	# A walker vaults over the planted leg; a runner sinks into it and floats between steps.
	var walk_drop := .012+.055*(1.0-support)
	# Compression peaks just before mid-stance. Keep rising after toe-off.
	var run_drop := lerpf(.070,.080,kick)+lerpf(.020,.030,kick)*cos(2.0*(phase-contact*PI*.84))
	var ride := lerpf(.912,.918,weight)-lerpf(.525,.335,weight)*crouch-weight*lerpf(walk_drop,run_drop,run)*(1.0-.77*crouch)
	ride += (bounce[0] as float)*(1.0-.6*crouch)*(.55 if local_body else 1.0)+sin(breath)*.0025*(1.0-weight)
	var swing := loading*lerpf(.13,.19,kick)*weight*(1.0-.40*crouch)
	at.x += -cos(phase-contact*PI)*lerpf(.032,.026,run)*weight*moving
	at += Vector3(lean[0].x,0,lean[0].z)*-.05+Vector3(shove[0].x,0,shove[0].z)*.05
	# A lean from the hips is balanced by sitting back a little over the heels.
	at.z += lerpf(.030*(1.0-weight),.055,crouch)
	# Stand on the ground the boots found, no higher than both planted legs can reach.
	var tall: float = ride+(ground[0]+ground[1])*.5+absf(ground[0]-ground[1])*.10
	at.y = tall
	var frame := Basis.from_euler(Vector3(-.08*(1.0-weight)*(1.0-crouch)-(.05+.09*kick)*weight-.10*crouch,pelvis_yaw+swing,-loading*lerpf(.040,.062,run)*weight-lean[0].x*.05))
	for i in 2:
		if loaded[i] <= 0: continue
		var socket := frame*Vector3((i*2-1)*.122,0,0)
		var gap := Vector2(goals[i].x-at.x-socket.x,goals[i].z-at.z-socket.z).length()
		var limit: float = goals[i].y+ground[i]+sqrt(maxf(.01,REACH*REACH-gap*gap))-socket.y
		at.y = _soft_min(at.y,lerpf(tall+.06,limit,loaded[i]),lerpf(.015,.06,weight))
	# Past a point let the heel lift instead: sinking further would carry the head out of the capsule.
	at.y = maxf(at.y,tall-.075)
	hips.transform = Transform3D(frame,at)

## The lower of the two, rounding off the corner where they cross.
func _soft_min(a: float, b: float, width: float) -> float:
	var near := maxf(width-absf(a-b),0)/width
	return minf(a,b)-near*near*width*.25

## A boot in the air follows the hips rather than stretching the leg straight.
func _within_reach(index: int, foot: Vector4) -> Vector4:
	var socket := hips.transform*Vector3((index*2-1)*.122,0,0)
	var offset := Vector3(foot.x,foot.y+ground[index],foot.z)-socket
	var excess := offset.length()-REACH
	if excess <= 0: return foot
	var pull := offset.normalized()*excess
	return Vector4(foot.x-pull.x,foot.y-pull.y,foot.z-pull.z,foot.w)

func _pose_leg(index: int, foot: Vector4, pitch: float, planted: bool) -> void:
	var side := index*2-1
	var up: Vector3 = Vector3.UP.lerp(slope[index],1.0 if planted else .35).normalized()
	var boot := Basis(Quaternion(Vector3.UP,up))*Basis.from_euler(Vector3(pitch,foot.w,0))
	var ankle := Vector3(foot.x,foot.y+ground[index],foot.z)
	var inverse := hips.transform.affine_inverse()
	# Knees track between the hips and the toes.
	var pole := (inverse.basis*Vector3(0,.12,-1).rotated(Vector3.UP,lerp_angle(pelvis_yaw,foot.w,.72)))+Vector3(side*lerpf(.20,.10,stride),0,0)
	# The kneeling leg folds down toward the floor instead of up in front.
	if crouch > .01 and index == 1: pole += Vector3(.10,-1.5,0)*crouch*(1.0-stride)
	_place_limb(legs[index],Vector3(side*.122,0,0),inverse*ankle,pole,THIGH,SHIN,-1.0)
	legs[index][2].basis = inverse.basis*boot
	# A knee guard rides the patella as the shin folds back under the thigh.
	var thigh: Node3D = legs[index][0]
	var shin: Node3D = legs[index][1]
	kneecaps[index].transform = Transform3D(thigh.basis.slerp(shin.basis,.55),shin.position)
	# Hold the toes flat through push-off, then release them as the boot clears the floor.
	var release := smoothstep(0,.16,foot.y-_sole(pitch))
	toes[index].rotation.x = clampf(-pitch*lerpf(1.0,.35,release),-.15,.85)

func _place_torso(look: float, weight: float, loading: float, backpedal: float) -> void:
	var share := .35 if local_body else 1.0
	var rest := maxf(low_ready,smoothstep(0,1,calm))
	var swing := lerpf(loading,-cos(phase-.12),run)*lerpf(.13,.24,kick)*weight*(1.0-.40*crouch)
	var charge := (.08+.20*kick)*maxf(0.0,-travel.z)-.05*backpedal
	var tilt: float = -.150*(1.0-rest)-.090*rest-lerpf(.50,.94,weight)*crouch-charge*weight-.032*sin(2.0*phase-.75)*kick*weight+(bounce[0] as float)*1.5+lean[0].z*.30+sin(breath)*.010
	tilt += .36*look*(1.0-.4*crouch)+.050*(recoil[0] as float)-airborne*.08
	var blade := lerpf(-.30,-.10,run*(1.0-aim_weight))
	var roll: float = -travel.x*weight*.09+loading*.045*weight-lean[0].x*.20+sin(breath*.5)*.006
	var twist := _twist()
	var facing := Vector3(tilt*(share if tilt < 0 else 1.0)+shove[0].z*.32+twist.x,blade-swing*.65-spin*.012-(recoil[0] as float)*.10-shove[0].x*.18+twist.y,roll-shove[0].x*.26+twist.z)
	var chest := Basis.from_euler(facing)
	var base := hips.basis
	# Split the difference between hips and chest over two joints so the trunk bends instead of hinging.
	var middle := Basis(base.get_rotation_quaternion().slerp(chest.get_rotation_quaternion(),.45))
	waist.transform = Transform3D(base.inverse()*middle,Vector3(0,(bounce[0] as float)*.10,0))
	var upper := base.inverse()*chest
	spine.transform = Transform3D(upper,waist.transform*Vector3(0,WAIST,0)-upper*Vector3(0,WAIST,0)+Vector3(0,sin(breath)*.003,0))
	# The head stays level on its target while the body works underneath it.
	var idle := smoothstep(2.0,4.0,still)*(1.0-aim_weight)*float(alert <= 0)
	var gaze := Basis.from_euler(Vector3(clampf(look*.92,-1.0,.95)-.05*aim_weight-(recoil[0] as float)*.05+shove[0].z*.20,
		sin(breath*.375)*.16*idle+spin*.018,roll*.25-.10*aim_weight-shove[0].x*.18))
	var neck := (chest.inverse()*gaze).get_rotation_quaternion()
	var bend := neck.get_angle()
	if bend > .95: neck = Quaternion.IDENTITY.slerp(neck,.95/bend)
	var settle := run*weight*.015*cos(2.0*phase-1.55)
	head.transform = Transform3D(Basis(neck),Vector3(0,.493-.045*crouch+settle-.020*rest,.004-.012*aim_weight-.024*rest))

## How the trunk drives the current strike or throw: pitch, yaw, roll.
func _twist() -> Vector3:
	if action_time <= 0: return Vector3.ZERO
	if action == "frag":
		return Moves.track([[0.0,Vector3(.10,.32,.05)],[.10,Vector3(.14,.42,.08)],[.34,Vector3(-.20,-.52,-.06)],[.55,Vector3(-.16,-.40,-.04)],[1.0,Vector3.ZERO]],1.0-action_time/.54)
	var u := swing()
	if action == "sword":
		return Moves.track([[0.0,Vector3(.05,-.45,-.05)],[.32,Vector3(-.22,.70,.08)],[.52,Vector3(-.18,.62,.08)],[1.0,Vector3.ZERO]],u)
	return Moves.track([[0.0,Vector3.ZERO],[.13,Vector3(.06,-.48,-.05)],[.30,Vector3(-.28,.88,.10)],[.46,Vector3(-.24,.78,.08)],[1.0,Vector3.ZERO]],u)

func _pose_arms(look: float, weapon: String, weight: float) -> void:
	var chest := hips.basis*spine.basis
	var inverse := chest.inverse()
	var elevation := clampf(look,-1.25,1.25)
	var carried := weight*(1.0-aim_weight)
	var turn := Vector3(elevation,0,0)+(sway[0] as Vector3)*(1.0-.5*aim_weight)
	# Let the weapon lag the opposite shoulder and absorb the vertical impulse at the elbows.
	var pump := cos(phase-.46)
	turn += Vector3(-.32+.055*sin(2.0*phase-.84),.46+.125*pump,.15)*stow+Vector3(0,0,.065*pump)*carried
	turn += Vector3(sin(breath)*.008,sin(breath*.7)*.006,0)*(1.0-weight)
	var kicked: float = recoil[0]
	turn.x += kicked*.17
	turn.z -= kicked*.05
	# The stock sits in the shoulder; it rides up to the cheek when aiming.
	var at := Vector3(.142,.322,-.150)+Vector3(-.030,.082,.015)*aim_weight+Vector3(-.030,-.030,-.010)*stow
	var rest := maxf(low_ready,smoothstep(0,1,calm))
	turn += Vector3(-.48,.74,.09)*rest
	at += Vector3(-.015,-.035,-.046)*rest
	at += Vector3(.020*sin(phase),lerpf(.012*cos(2.0*phase),.024*sin(2.0*phase-.56),run),.026*pump*run)*carried
	at.y += sin(breath)*.004+(bounce[0] as float)*-.22
	var slide := Vector3(0,0,kicked*.085)
	if weapon == "rocket": at += Vector3(.075,.075,.060)
	elif weapon == "pistol": at += Vector3(-.075,.055,-.130)
	elif weapon == "sword":
		at += Vector3(.085,-.090,-.050)
		turn += Vector3(.06,.10,-.20)
	elif weapon == "flag":
		# Carried upright out to the side, whatever the bearer looks at.
		at += Vector3(.150,-.050,-.100)
		turn = Vector3(-.10+elevation*.15,0,-.24)+(sway[0] as Vector3)*.6
	var wrist: Vector3 = Moves.SUPPORT.get(weapon,Moves.SUPPORT.br)
	var wrist_basis := Basis.IDENTITY
	if reload_clock > 0:
		var grips := reload_handling(weapon)
		turn += grips.turn
		slide += grips.move
		wrist = grips.hand
		wrist_basis = grips.wrist
		Moves.feed(parts,grips,true)
	_work_action(weapon)
	if reload_clock <= 0 and parts.has("Pump") and is_instance_valid(parts.Pump.node): wrist.z += parts.Pump.node.position.z-parts.Pump.rest.z
	if draw > 0:
		# A fresh weapon swings up from the hip.
		var low := draw*draw*(3.0-2.0*draw)
		turn += Vector3(-1.05,.35,.45)*low
		at += Vector3(.03,-.20,.10)*low
		wrist += Vector3(-.10,-.10,.16)*low
	if action_time > 0 and action != "frag":
		var u := swing()
		if weapon == "sword":
			turn += Moves.track([[0.0,Vector3(.65,-1.05,-.5)],[.34,Vector3(-.35,1.05,.7)],[.55,Vector3(-.40,1.15,.7)],[1.0,Vector3.ZERO]],u)
			at += Moves.track([[0.0,Vector3(.06,.12,.04)],[.32,Vector3(-.10,.04,-.22)],[1.0,Vector3.ZERO]],u)
		else:
			# Drive the butt of the gun across and forward.
			turn += Moves.track([[0.0,Vector3.ZERO],[.13,Vector3(.10,-.35,-.25)],[.30,Vector3(.45,1.40,.60)],[.46,Vector3(.38,1.28,.54)],[1.0,Vector3.ZERO]],u)
			at += Moves.track([[0.0,Vector3.ZERO],[.13,Vector3(.05,.02,.10)],[.30,Vector3(-.06,.09,-.34)],[.46,Vector3(-.06,.07,-.29)],[1.0,Vector3.ZERO]],u)
	var gun := inverse*Basis.from_euler(turn)
	weapon_mount.transform = Transform3D(gun,at+gun*slide)
	var grip: Vector3 = weapon_mount.transform*Moves.TRIGGER.get(weapon,Moves.GRIP)
	var off := weapon_mount.transform*wrist
	var grip_basis := gun*Moves.grip_basis(weapon)
	var off_basis := gun*wrist_basis
	if weapon in ["sword","flag"]:
		# The free hand counterbalances.
		off = Vector3(-.30,.14,-.10)+Vector3(-.10,.04,.22)*strike_weight+Vector3(0,.055*sin(phase),.22*pump)*carried
		off_basis = Basis.from_euler(Vector3(-.5,.3,-.4))
	if throw_weight > 0:
		# The arm is already cocked as the grenade leaves; it whips over, follows through and finds the gun again.
		var u := 1.0-throw_weight
		var arc := Moves.track([[0.0,Vector3(-.36,.62,.16)],[.10,Vector3(-.34,.72,.14)],[.30,Vector3(-.20,.70,-.42)],[.50,Vector3(-.04,.30,-.42)],[.62,Vector3(-.06,.20,-.34)]],u)
		off = arc.lerp(off,smoothstep(.62,1.0,u))
		off_basis = Basis(Basis.from_euler(Vector3(lerpf(1.3,-.5,smoothstep(.10,.40,u)),0,0)).get_rotation_quaternion().slerp(gun.get_rotation_quaternion(),smoothstep(.62,1.0,u)))
	for index in 2:
		var side := index*2-1
		var hand := off if index == 0 else grip
		var start := Vector3(side*.236,.404,.018)
		# Collarbones give a little toward the hand.
		start += ((hand-start)*Vector3(.05,.10,.12)).limit_length(.04)
		# Give the shoulder a final few centimetres of travel at the limits
		# of a folded or extended arm so the wrist stays on the weapon.
		var reach := hand-start
		var span := clampf(reach.length(),absf(BICEP-FOREARM)+.001,BICEP+FOREARM-.001)
		start += reach.normalized()*clampf(reach.length()-span,-.035,.035)
		var pole := Vector3(-.42,-1,.20) if index == 0 else Vector3(lerpf(.62,.95,aim_weight),-1,.55)
		pole += Vector3(.16*sin(phase),0,-side*.32*pump)*stow
		if index == 0 and throw_weight > .4: pole = Vector3(-1,-.2,.5)
		_place_limb(arms[index],start,hand,pole,BICEP,FOREARM,1.0)
		arms[index][2].basis = off_basis if index == 0 else grip_basis
		# Shoulder armour rides the arm only part of the way.
		var hang := Basis.from_euler(Vector3(0,0,side*.10)).get_rotation_quaternion()
		pauldrons[index].transform = Transform3D(Basis(hang.slerp((arms[index][0] as Node3D).basis.get_rotation_quaternion(),.42)),start)

## Slide, bolt and pump on the gun other players see.
func _work_action(weapon: String) -> void:
	var state := {"Slide": 0.0, "Bolt": 0.0, "Pump": 0.0}
	if since_shot < 1.0 and shot == weapon:
		state.Slide = Moves.bump(since_shot,.03,.02,.07)*.062
		state.Bolt = Moves.bump(since_shot,.54,.08,.14)*.085 if weapon == "sniper" else Moves.bump(since_shot,.02,.015,.04)*.055
		state.Pump = Moves.bump(since_shot,.45,.10,.12)*.105
	if reload_clock > 0:
		var pull: float = Moves.handling(weapon,reload_clock).bolt
		state.Bolt = pull*(.085 if weapon == "sniper" else .055)
		state.Slide = pull*.062
	for id: String in state:
		if parts.has(id) and is_instance_valid(parts[id].node): parts[id].node.position = parts[id].rest+Vector3(0,0,state[id])

# The pole places the knee or elbow in the bend plane. Segment lengths stay
# constant through crouching, high steps and weapon movement.
# `front` says which way a joint's plates face: -1 puts them over the knee, 1 behind the elbow.
func _place_limb(joints: Array, start: Vector3, goal: Vector3, pole: Vector3, upper: float, lower: float, front: float) -> void:
	var offset := goal-start
	var axis := offset.normalized()
	var distance := clampf(offset.length(),absf(upper-lower)+.001,upper+lower-.001)
	var along := (upper*upper-lower*lower+distance*distance)/(2*distance)
	var bend := (pole-axis*axis.dot(pole)).normalized()
	var hinge := start+axis*along+bend*sqrt(maxf(0,upper*upper-along*along))
	var end := start+axis*distance
	# Both halves share the hinge axis, so neither can roll over however far the joint folds.
	var pin := bend.cross(axis).normalized()*front
	_segment(joints[0],start,hinge,pin)
	_segment(joints[1],hinge,end,pin)
	joints[2].position = end

func _segment(node: Node3D, start: Vector3, end: Vector3, pin: Vector3) -> void:
	var y := (start-end).normalized()
	node.transform = Transform3D(Basis(pin,y,pin.cross(y)),start)
