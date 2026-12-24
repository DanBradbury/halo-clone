extends Node3D

const Armor = preload("res://player/soldier_mesh.gd")
const THIGH := .445
const SHIN := .405
const BICEP := .295
const FOREARM := .253

var hips := Node3D.new()
var impact_pivot := Node3D.new()
var spine := Node3D.new()
var head := Node3D.new()
var weapon_mount := Node3D.new()
var legs: Array[Array] = []
var arms: Array[Array] = []
var phase := 0.0
var pelvis_yaw := 0.0
var breath := 0.0
var stride := 0.0
var run := 0.0
var kick := 0.0
var footfall := 0.0
var travel := Vector3.FORWARD
var crouch := 0.0
var airborne := 0.0
var recoil := 0.0
var action := ""
var action_time := 0.0
var aim_weight := 0.0
var reload_weight := 0.0
var strike_weight := 0.0
var throw_weight := 0.0
var settle := 0.0
var was_grounded := true
var local_body := false

func build(tint: Color, first_person: bool) -> void:
	local_body = first_person
	var paint := Armor.paint_for(tint)
	var marking := Armor.TRIM
	add_child(hips)
	hips.add_child(impact_pivot)
	impact_pivot.name = "UpperArmor"
	impact_pivot.add_child(spine)
	spine.add_child(head)
	spine.add_child(weapon_mount)
	Armor.pelvis(hips,paint)
	Armor.torso(spine,paint,marking,first_person)
	Armor.helmet(head,paint,first_person)
	for side: int in [-1,1]:
		var leg_nodes := _joints(hips)
		var arm_nodes := _joints(spine)
		legs.append(leg_nodes)
		arms.append(arm_nodes)
		Armor.leg(leg_nodes,side,paint)
		Armor.arm(arm_nodes,side,paint,marking,first_person)
	reset_pose()

func _joints(parent: Node3D) -> Array[Node3D]:
	var joints: Array[Node3D] = []
	for i in 3:
		var joint := Node3D.new()
		parent.add_child(joint)
		joints.append(joint)
	return joints

func reset_pose() -> void:
	phase = 0
	pelvis_yaw = 0
	breath = 0
	stride = 0
	run = 0
	kick = 0
	footfall = 0
	crouch = 0
	airborne = 0
	recoil = 0
	settle = 0
	aim_weight = 0
	was_grounded = true
	action_time = 0
	travel = Vector3.FORWARD
	pose(0, Vector3.ZERO, true, false, false, 0, "br", 0)

func play_action(id: String) -> void:
	match id:
		"frag", "sword", "melee":
			action = id
			action_time = .54 if id == "frag" else .42
		"br", "shotgun", "sniper", "rocket", "pistol", "smg", "repeater", "crystal", "turret":
			recoil = 1.5 if id in ["rocket","shotgun","sniper"] else (.95 if id == "pistol" else .57)

func pose(delta: float, motion: Vector3, grounded: bool, low: bool, aim: bool, look: float, weapon: String, reload_left: float) -> void:
	var planar := Vector3(motion.x,0,motion.z)
	var speed := planar.length()
	stride = move_toward(stride,clampf(speed/5.6,0,1) if grounded else 0.0,delta*5)
	if speed > .12:
		travel = travel.lerp(planar/speed,1.0-exp(-delta*16))
	breath = fmod(breath + delta*2.15,TAU)
	crouch = float(low) if local_body else move_toward(crouch,float(low),delta*8)
	aim_weight = move_toward(aim_weight,float(aim),delta*7)
	airborne = move_toward(airborne,float(not grounded),delta*8)
	if grounded and not was_grounded:
		settle = airborne
	was_grounded = grounded
	settle = move_toward(settle,0,delta*5)
	recoil = move_toward(recoil,0,delta*6)
	action_time = maxf(0,action_time-delta)
	var duration := 2.1 if weapon in ["shotgun","rocket"] else 1.45
	reload_weight = sin(PI*clampf(reload_left/duration,0,1))
	strike_weight = sin(PI*pow(1.0-action_time/.42,.65)) if action_time > 0 and action != "frag" else 0.0
	throw_weight = action_time/.54 if action == "frag" else 0.0
	var backpedal := maxf(0.0,travel.z)
	# 0 while walking, 1 at a full run: blends a grounded walk into a run with a flight phase.
	run = smoothstep(.62,.97,stride)*(1.0-crouch)
	kick = run*(1.0-backpedal)
	# Cadence climbs to a brisk walk, then a runner mostly lengthens the stride.
	var cadence := lerpf(1.12,1.86,smoothstep(0,.55,stride)) + stride*(.62*backpedal+.12*absf(travel.x))
	var walk_contact := lerpf(.62,.53,smoothstep(.2,.55,stride))
	var cycle_distance := minf(speed,5.6)/cadence
	# Never plant a boot further apart than the leg can cover, or it would skate.
	var longest := lerpf(lerpf(.84,.92,kick),.7,backpedal)/maxf(cycle_distance,.01)
	var contact := minf(minf(lerpf(walk_contact,.31,kick) + .04*run*backpedal + crouch*.12,.8),longest)
	if grounded and speed > .04:
		phase = fposmod(phase + delta*cadence*TAU,TAU)
	var weight := stride*(1.0-airborne)
	# Turn the hips into a sidestep while the shoulders keep the weapon on target.
	var desired_yaw := -travel.x*(1.06-.25*backpedal)*weight
	pelvis_yaw = lerp_angle(pelvis_yaw,desired_yaw,1.0-exp(-delta*11))
	var loading := sin(phase-contact*PI)
	# How far through its stance the supporting boot is: 0 at touchdown, toe-off and in flight.
	var support := 0.0
	for index in 2:
		var t := fposmod(phase/TAU+index*.5,1.0)
		if t < contact:
			support = maxf(support,sin(PI*t/contact))
	footfall = support
	# A walker vaults over the planted leg; a runner sinks into it and floats between steps.
	var walk_drop := .030+.024*(1.0-support)
	var run_drop := .034+.062*support
	var ride := .897-.535*crouch-weight*lerpf(walk_drop,run_drop,kick)*(1.0-.77*crouch)
	var hip_swing := loading*lerpf(.105,.15,kick)*weight*(1.0-.40*crouch)
	hips.position = Vector3(-cos(phase-contact*PI)*lerpf(.030,.018,run)*weight,ride-.075*settle,.105*crouch)
	hips.rotation = Vector3(0,pelvis_yaw+hip_swing,-loading*lerpf(.033,.05,run)*weight)
	impact_pivot.position.y = .104
	var lean := (.13+.21*kick)*maxf(0.0,-travel.z)-.09*backpedal
	spine.rotation = Vector3(-.075-.66*crouch-lean*weight-.05*support*kick+.12*look+.045*recoil-.11*settle,
		-pelvis_yaw*.92-hip_swing*1.3+.16*strike_weight,-travel.x*weight*.10+loading*.042*weight)
	spine.position.y = sin(breath)*.003
	head.position = Vector3(0,.493-.051*crouch,.004)
	head.rotation = Vector3(clampf(look*.67-spine.rotation.x,-.78,.88),-(hips.rotation.y+spine.rotation.y)*.7,-spine.rotation.z*.65)
	for index in 2:
		_pose_leg(index,contact,cycle_distance)
	_pose_arms(look,weapon)

func _pose_leg(index: int, contact: float, cycle_distance: float) -> void:
	var side := -1 if index == 0 else 1
	var t := fposmod(phase/TAU+index*.5,1.0)
	var span := cycle_distance*contact
	# Runners land a little ahead of the hips and push off well behind them.
	var ahead := span*lerpf(.5,.42,kick)
	var offset: float
	var lift := 0.0
	var pitch: float
	var forward_roll := -travel.z
	if t < contact:
		# The boot travels back exactly as fast as the actor advances during contact.
		var stance := t/contact
		offset = lerpf(ahead,ahead-span,stance)
		var heel := lerpf(.21,.10,run)*(1.0-smoothstep(0,.26,stance))
		var push := lerpf(.52,.78,kick)*smoothstep(lerpf(.57,.42,kick),1.0,stance)
		pitch = (heel-push)*forward_roll
	else:
		var swing := (t-contact)/(1.0-contact)
		# Walking: a low arc. Running: the heel folds up behind, the knee drives
		# through high, the shin reaches forward and paws back into the next strike.
		var progress := smoothstep(.14*kick,1.0-.16*kick,swing)
		offset = lerpf(ahead-span,ahead,progress)
		offset -= kick*.07*sin(PI*clampf(swing/.3,0,1))
		offset += kick*.05*sin(PI*clampf((swing-.55)/.45,0,1))
		var walk_lift := pow(sin(PI*swing),1.28)*(.17-.07*crouch-.05*maxf(0,travel.z))
		var run_lift := sin(PI*pow(swing,.62))*lerpf(.24,.38,kick)
		lift = lerpf(walk_lift,run_lift,run)
		var walk_pitch := lerpf(-.52,.21,smoothstep(.20,.88,swing))
		var run_pitch := lerpf(-.78,-1.05,smoothstep(0,.3,swing))
		run_pitch = lerpf(run_pitch,.14,smoothstep(.36,.9,swing))
		pitch = lerpf(walk_pitch,run_pitch,kick)*forward_roll
	var weight := stride*(1.0-airborne)
	pitch = pitch*weight+airborne*.20
	var track := lerpf(.158,.118,run)
	var ankle := Vector3(side*(track+.045*crouch+.022*absf(travel.x)*weight),0,side*.035*(1.0-run))
	ankle = ankle.rotated(Vector3.UP,pelvis_yaw)
	ankle += travel*offset*(1.0-airborne)
	# Roll from heel to toe around the sole, keeping its lowest edge at floor height.
	var sole := .092*cos(pitch) + maxf(.085*sin(pitch),-.19*sin(pitch))
	ankle.y = sole + lift*weight + airborne*(.11+.068*side)
	ankle.z += airborne*(.057+.098*side)
	var goal := hips.transform.affine_inverse()*ankle
	_place_limb(legs[index],Vector3(side*.122,0,0),goal,Vector3(side*.18,0,-1),THIGH,SHIN)
	var boot := Basis.from_euler(Vector3(pitch,pelvis_yaw-side*.09,0))
	legs[index][2].basis = hips.basis.inverse()*boot

func _pose_arms(look: float, weapon: String) -> void:
	var elevation := clampf(look,-1.13,1.13)
	var carry := stride*(1.0-aim_weight)*(1.0-airborne)
	var mount_pitch := elevation-spine.rotation.x-.13*carry
	# Breathe and absorb the footfalls through the elbows while both hands stay on the gun.
	var carry_roll := .046*cos(phase)*carry
	# A runner's gun dips as each boot takes the weight and floats between steps.
	var carry_bob := lerpf(.012*cos(2.0*phase),.010-.024*footfall,kick)*carry
	var origin := Vector3(.148,.32+.067*aim_weight,-.175) + Vector3(.016*sin(phase)*carry,-.035*stride+carry_bob,.015*stride)
	if weapon == "rocket":
		origin += Vector3(.088,.077,.055)
	if weapon == "sword":
		origin += Vector3(.074,-.094,-.012)
		mount_pitch += .27
	var basis_aim := Basis.from_euler(Vector3(mount_pitch+.11*recoil-.51*reload_weight, .13*reload_weight-.62*strike_weight, carry_roll-.32*reload_weight+.35*strike_weight))
	weapon_mount.basis = basis_aim
	weapon_mount.position = origin + Vector3(0,.008*sin(breath)-reload_weight*.035,recoil*.048-strike_weight*.19)
	var grip := weapon_mount.position + basis_aim*Vector3(.014,-.058,.045)
	var support := weapon_mount.position + basis_aim*Vector3(-.04,-.054,-.18)
	if weapon == "pistol":
		support = grip + basis_aim*Vector3(-.056,-.011,-.024)
	elif weapon == "sword":
		support = Vector3(-.262,.04,-.094+.125*strike_weight)
	support = support.lerp(weapon_mount.position + basis_aim*Vector3(-.03,-.15,-.012),reload_weight)
	# The throw hand follows through from beside the helmet toward the release.
	if throw_weight > 0:
		var reach := sin(PI*pow(1.0-throw_weight,.65))
		support = support.lerp(Vector3(-.26,.53+.085*throw_weight,.075-.49*reach),smoothstep(0,.19,throw_weight))
	for index in 2:
		var side := -1 if index == 0 else 1
		var start := Vector3(side*.245,.406,.026)
		var hand := support if index == 0 else grip
		_place_limb(arms[index],start,hand,Vector3(side*.64,-1,.52),BICEP,FOREARM)
		arms[index][2].basis = basis_aim

# The pole places the knee or elbow in the bend plane. Segment lengths stay
# constant through crouching, high steps and weapon movement.
func _place_limb(joints: Array, start: Vector3, goal: Vector3, pole: Vector3, upper: float, lower: float) -> void:
	var offset := goal-start
	var axis := offset.normalized()
	var distance := clampf(offset.length(),absf(upper-lower)+.001,upper+lower-.001)
	var along := (upper*upper-lower*lower+distance*distance)/(2*distance)
	var bend := (pole-axis*axis.dot(pole)).normalized()
	var hinge := start + axis*along + bend*sqrt(maxf(0,upper*upper-along*along))
	var end := start + axis*distance
	_segment(joints[0],start,hinge)
	_segment(joints[1],hinge,end)
	joints[2].position = end

func _segment(node: Node3D, start: Vector3, end: Vector3) -> void:
	var y := (start-end).normalized()
	var z := Vector3.RIGHT.cross(y).normalized()
	if z.is_zero_approx():
		z = Vector3.BACK
	node.transform = Transform3D(Basis(y.cross(z),y,z),start)
