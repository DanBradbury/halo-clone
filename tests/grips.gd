extends SceneTree
## godot --headless --fixed-fps 60 --path . --script res://tests/grips.gd
## Keep the first-person gloves and the animated soldier on the same grips.

const Pilot = preload("res://player.gd")
const STEP := 1.0/60.0
var failures: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func expect(ok: bool, message: String) -> void:
	if not ok: failures.append(message)

func run() -> void:
	var pilot := Pilot.new()
	pilot.peer_id = 1
	root.add_child(pilot)
	pilot.set_physics_process(false)
	pilot.feel.set_process(false)
	for gun: String in Pilot.CAPACITY:
		pilot.equip(gun)
		await process_frame
		var right := pilot.support_hand.get_parent().get_node("Wrist") as Node3D
		var left := pilot.support_wrist
		if gun != "sword": check_parts(pilot,gun)
		for pose in ["idle","aim","crouch","up","down"]:
			var pitch := 1.2 if pose == "up" else -1.2 if pose == "down" else 0.0
			for tick in 90:
				pilot.avatar.pose(STEP,Vector3.ZERO,true,float(pose=="crouch"),pose=="aim",pitch,gun,0.0)
			var trigger := pilot.world_mount.to_local(pilot.avatar.arms[1][2].global_position)
			expect(trigger.distance_to(right.position)<.001,gun+" trigger hand slipped during "+pose)
			if gun != "sword":
				var support := pilot.world_mount.to_local(pilot.avatar.arms[0][2].global_position)
				expect(support.distance_to(left.position)<.001,gun+" support hand slipped during "+pose)
		if gun == "sword":
			expect(not pilot.support_hand.visible,"Sword showed a second hand")
			expect(right.basis.y.dot(Vector3.FORWARD)>.99,"Knuckles are not aligned with the hilt")
			continue
		if gun == "crystal":
			for time in [.08,.34,.56,1.34]:
				var hand: Vector3 = Pilot.Moves.handling(gun,time).hand
				expect(hand.x < -.18,"Hand crossed through the crystal rack")
		pilot.avatar.reload_clock = 1.05
		pilot.view_tick(STEP)
		if gun == "smg":
			var palm_up := pilot.support_hand.basis*left.basis.y
			expect(palm_up.dot(Vector3.DOWN)>.99,"Palm faced away from the action")
		pilot.avatar.reload_clock = 0
		pilot.view_tick(STEP)
		expect(pilot.support_hand.transform.is_equal_approx(Transform3D.IDENTITY) and left.basis.is_equal_approx(Basis.IDENTITY),gun+" retained its reload pose")
		expect(pilot.support_hand.visible == (gun != "pistol"),gun+" incorrect support hand visibility")
		if gun == "shotgun":
			var pump: Node3D = pilot.feel.parts.Pump.node
			for time in [0.0,.36,.46,.54,.65]:
				pilot.feel.since = time
				pilot.feel._work_parts()
				var palm := pump.to_local(left.to_global(Vector3(.045,.020,-.055)))
				expect(absf(palm.z)<.02 and absf(palm.y+.046)<.005,"Palm left the pump at %.2f s" % time)
		if gun == "smg":
			var mag: Node3D = pilot.feel.parts.Mag.node
			expect(left.position.y+.073 < mag.position.y-.025,"Thumb intersects the side magazine")
	for failure in failures: printerr(failure)
	print("Weapon grips: ",failures.size()," failures")
	quit(int(not failures.is_empty()))

func check_parts(pilot: Pilot, gun: String) -> void:
	var view := pilot.support_hand.get_parent()
	var action: String = {"pistol":"Slide","smg":"Bolt","br":"Bolt","sniper":"Bolt","shotgun":"Pump"}.get(gun,"")
	var geometry := ["Mag"]
	if action: geometry.append(action)
	for model in [view,pilot.world_mount.get_child(-1)]:
		expect(model.has_node("Muzzle"),gun+" missing muzzle")
		if action: expect(model.has_node("Eject"),gun+" missing ejection port")
		if gun == "rocket": expect(model.has_node("Exhaust"),"Missing launcher exhaust")
		for id in geometry:
			var part: Node = model.get_node_or_null(id)
			expect(part != null and part.get_child_count() > 0 and part.get_child(0) is MeshInstance3D,
				gun+" missing geometry on "+id)
	var mag := view.get_node_or_null("Mag") as Node3D
	if not mag: return
	var seat := mag.position
	var loose := gun in ["shotgun","rocket"]
	expect(mag.visible != loose,gun+" incorrect round visibility at rest")
	pilot.avatar.reload_clock = .4 if loose else .29
	pilot.feel._work_parts()
	expect(mag.visible and mag.position.distance_to(seat) > .03,gun+" feed stayed in place")
	pilot.avatar.reload_clock = 0.0
	pilot.feel._work_parts()
	expect(mag.visible != loose and mag.position.is_equal_approx(seat),gun+" failed to reset feed")
	if gun == "crystal": check_crystals(pilot,mag)
	if gun == "repeater": check_cell(pilot,mag)
	if not action: return
	var display := "Slide/Readout/Rounds" if gun == "pistol" else "Readout/Rounds"
	expect(pilot.ammo_counter != null and view.get_node_or_null(display) == pilot.ammo_counter,
		gun+" ammo display is on the wrong part")
	if not pilot.feel.parts.has(action): return
	var moving: Node3D = pilot.feel.parts[action].node
	var rest := moving.position
	pilot.feel.since = .44 if gun == "shotgun" else .56 if gun == "sniper" else .017
	pilot.feel._work_parts()
	expect(moving.position.z > rest.z+.05,gun+" failed to cycle")
	pilot.feel.since = 1.0
	pilot.feel._work_parts()
	expect(moving.position.is_equal_approx(rest),gun+" failed to return to battery")

func check_cell(pilot: Pilot, mag: Node3D) -> void:
	var arc := mag.get_parent().get_node("Arc") as Node3D
	for step in [[.05,0.0,true],[.40,Pilot.Moves.CELL_TWIST,false],[.75,Pilot.Moves.CELL_TWIST,false],[1.05,0.0,true]]:
		pilot.avatar.reload_clock = step[0]
		pilot.feel._work_parts()
		expect(is_equal_approx(mag.rotation.z,step[1]),"Cell turned wrongly at %.2f s" % step[0])
		expect(arc.visible == step[2],"Arc ignored the missing cell at %.2f s" % step[0])
	pilot.avatar.reload_clock = .75
	pilot.feel._work_parts()
	pilot.avatar.reload_clock = 0.0
	pilot.feel._work_parts()
	expect(arc.visible and mag.rotation.z == 0.0,"Interrupted reload left the cell unlocked")

func check_crystals(pilot: Pilot, mag: Node3D) -> void:
	var rack := mag.get_node_or_null("Spikes")
	expect(rack != null and rack.get_child_count() == 10,"Missing expendable crystal rack")
	if not rack or rack.get_child_count() != 10: return
	var ammo: int = pilot.ammo.crystal
	var reserve: int = pilot.reserve.crystal
	pilot.ammo.crystal = 0
	pilot.reserve.crystal = 9
	for i in 15: pilot.feel._work_parts()
	expect(rack.get_child(0).scale.x < .02,"Spent crystals remained visible")
	pilot.avatar.reload_clock = .61
	for i in 15: pilot.feel._work_parts()
	expect(rack.get_child(4).scale.x > .98 and rack.get_child(5).scale.x < .02,
		"Replacement rack did not reflect the remaining reserve")
	expect(pilot.ammo.crystal == 0 and pilot.reserve.crystal == 9,"Reload preview changed ammunition")
	expect(rack.get_child(4).scale.z < .5,"Needles rose before the rack was slapped home")
	pilot.avatar.reload_clock = 1.25
	for i in 15: pilot.feel._work_parts()
	expect(rack.get_child(4).scale.z > .98,"Needles stayed low after the slap")
	pilot.avatar.reload_clock = 0
	pilot.ammo.crystal = ammo
	pilot.reserve.crystal = reserve
