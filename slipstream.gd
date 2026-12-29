extends "res://temple_kit.gd"
## A wind farm above a cloud inversion. The switchyard is at 6 m, the service
## deck at 0 and the two turbine control decks at 12. North is negative Z.

const AMBER := Color("#ffad32")
const MINT := Color("#43ffda")
const HIGH := 12.0

func _build() -> void:
	_static_body.name = "Station"
	add_child(_static_body)
	_materials = {
		"deck": _paint("#828c96",5),
		"shell": _paint("#e3ded1"),
		"monolith": _paint("#253446",3),
		"bronze": _paint("#ffb125",2),
		"west": _paint("#ec651d"),
		"east": _paint("#078988"),
		"relay": _paint("#c9971c"),
		"dynamo": _paint("#7c4a86"),
		"amber": Look.glow(AMBER,1.6),
		"mint": Look.glow(MINT,1.6),
		"lamp": Look.glow(Color("#fff2cc"),2.1)}
	for key: String in _materials:
		_batches[key] = []
		_batches[key+"_detail"] = []
	_crossing()
	_west()
	_east()
	_north()
	_service()
	_relay()
	_dynamo()
	_man_cannons()
	_stock_station()
	if DisplayServer.get_name() != "headless":
		_weather()
		_trusses()
		_guides()
		_glow_items()
	_flush_geometry()

func _paint(tint: String, pattern := 4) -> Material:
	return Look.surface(Color(tint),pattern,{"moss_amount": 0.0,"rough": .54,"metal": .23,
		"bevel": .065,"stains": .32,"carve": .3})

func _crossing() -> void:
	_deck(-15,15,-15,15,L1,"lamp")
	_deck(-15,15,-15,15,0,"lamp")
	_cylinder(Vector3(0,6.01,0),6.2,.02,"bronze",false)
	_cylinder(Vector3(0,6.03,0),6,.025,"monolith",false)
	_cylinder(Vector3(0,6.05,0),5.6,.02,"deck",false)

	# The switchyard stays open overhead. Solid fins block crossfire at the
	# launcher but leave a lane round each end and a duel above the roofline.
	for s: int in [-1,1]:
		var paint := "west" if s < 0 else "east"
		var stripe := "amber" if s < 0 else "mint"
		_panel("z",s*8,-5.7,9.6,6,11.8,paint,1)
		_box(Vector3(s*8,11.8,1.95),Vector3(1.16,.25,15.6),"shell")
		_box(Vector3(s*8,11.5,1.95),Vector3(1.06,.12,15),stripe)
		_cover(s*5.8,-4.7,6,Vector3(2.4,1.15,1.6),"shell")
		_cover(s*11.7,1,6,Vector3(2.2,1.25,2.8),"shell")
		_cover(s*3.9,9.8,6,Vector3(1.6,1.25,2.6),"monolith")
		# The machinery bay below has a cross passage and separate exits up.
		_wall("z",s*14.6,-15,15,0,5.4,paint,[[s*8.25-4.2,s*8.25+4.2,0,4.2,stripe]])
		_cover(s*5.4,s*3,0,Vector3(3,5.4,7),"shell")
		_cover(s*10.5,-s*8,0,Vector3(1.8,1.3,3),"monolith")
		_light(Vector3(s*9,3.7,-s*6),Color("#bedfff"),15,2.8)
		_box(Vector3(s*9,5,-s*6),Vector3(.35,.2,7),"lamp")
	_cover(-1,-10.4,6,Vector3(5.2,2.6,1.3),"monolith")
	# The low road runs under the sniper bridge's west side and climbs to Relay.
	_deck(-15,-5,-36,-15,0,"lamp",[Vector3.BACK])
	_incline(Vector3(-15,0,-32),Vector3(-30,6,-32),6,"relay",.45)
	_cover(-9,-25,0,Vector3(1.6,2.6,5),"monolith")
	_deck(-3,3,15,21,0,"lamp",[Vector3.FORWARD])
	_lift(Vector3(-10,0,-16.7),Vector3.BACK,WHITE)
	_lift(Vector3(0,0,16.7),Vector3.FORWARD,WHITE)
	_wall("x",-14.6,-14.2,14.2,0,5.4,"shell",[[-13,-7,0,4.5,"lamp"]])
	_wall("x",14.6,-14.2,14.2,0,5.4,"shell",[[-2.4,2.4,0,4.4,"lamp"],[5.2,12.8,0,4.4,"amber"]])
	_light(Vector3(0,4,0),WHITE,14,2.2)

# Build the shared approaches facing east. Turning the west side by 180 degrees
# puts its protected entry on the south side of the yard, opposite the east entry.
func _approach(paint: String, stripe: String, tint: Color) -> void:
	# The exposed high road is a shortcut. Directly beneath it a wider ramp
	# descends behind a solid wall into the machinery bay.
	_incline(Vector3(15,6,8.25),Vector3(42,12,8.25),5,paint,.45)
	_incline(Vector3(15,0,8.25),Vector3(42,6,8.25),8,"deck",.45)
	var tilt := Vector3(0,0,atan2(6,27))
	for side in [4.45,12.05]:
		var h := 4.6 if side < 8 else 1.25
		_box(Vector3(28.5,3+h*.5,side),Vector3(27.6,h*.95,.4),paint,true,tilt)
		_box(Vector3(28.5,3+h,side),Vector3(27.6,.13,.5),"shell",false,tilt)
	for x in [23,34]:
		_light(Vector3(x,1.5+(x-15)*6/27.0+3,8.25),tint,10,1.4)

	# The middle route is a lighted gallery. The offset bulkheads stop a
	# player standing in one doorway from firing straight through the other.
	_deck(15,42,-15,-4,L1,stripe,[Vector3.LEFT,Vector3.RIGHT])
	_panel("z",15.5,-14.2,-8.8,6,11.5,paint)
	_wall("x",-14.6,15,42,6,11.5,"shell",[[18,23,7.3,9.8,stripe],[26.5,31,7.3,9.8,stripe],[34.5,39,7.3,9.8,stripe]])
	_panel("x",-4.4,15,42,6,11.5,paint)
	_panel("z",24,-10.4,-4.8,6,11.5,"monolith")
	_panel("z",33,-14.2,-8.6,6,11.5,"monolith")
	_cover(28.5,-6.2,6,Vector3(3,1.25,1.5),"shell")
	_slab(15,42,-15,-4,HIGH,"deck")
	_cover(20,-7.8,12,Vector3(1.6,2.8,6.6),paint)
	_cover(28,-13.9,12,Vector3(8,1.15,1.4),"shell")
	_panel("x",-4.5,15,29.4,12,14.8,paint)
	_panel("z",15.5,-15,-4.9,12,13.2,"shell")
	_panel("z",41.6,-11,-4.4,12,15.5,"shell")
	for x in [19.7,28.5,37.5]:
		_box(Vector3(x,11.4,-9.5),Vector3(.28,.15,8.5),"lamp")
		_light(Vector3(x,9.8,-9.5),Color("#ffe7cc"),10.5,2)
	_box(Vector3(28.5,10.55,-3.96),Vector3(26,.12,.1),stripe)
	_label("YARD",Vector3(24.43,8.5,-7.6),PI/2,.022,WHITE)

	# Both spawn halls have two exits towards the centre, a side door to the
	# lift courtyard and two more to the outer loop. The upper floor is their ceiling.
	_deck(42,72,-21,30,L1,stripe)
	_deck(42,72,-3,30,HIGH,stripe)
	_deck(29.4,42,-4,3,HIGH,stripe,[Vector3.RIGHT,Vector3.FORWARD])
	_tower(71,15,paint,stripe,"01" if paint == "west" else "02",-1)
	_wall("z",42.4,-3,30,6,11.5,paint,[[4,12.5,6,10.4,"lamp"]])
	_wall("x",-2.6,42.8,71.2,6,11.5,"shell",[[46,52,6,10,stripe],[57.5,62.5,6,10,stripe]])
	_panel("z",71.6,-21,30,6,11.5,"shell")
	_wall("x",29.6,42.8,71.2,6,11.5,paint,[[47,53,6,10,stripe],[61,67,6,10,stripe]])
	_wall("z",56.5,3,29.2,6,11.5,"shell",[[7.5,13.5,6,10.4,stripe],[20,26,6,10.4,stripe]])
	_cover(49,19.8,6,Vector3(5,2.6,1.8),paint)
	_cover(64.5,6,6,Vector3(6,2.65,1.6),paint)
	_cover(64.5,20,6,Vector3(1.8,2.6,5),"monolith")
	_cover(47.5,1.2,6,Vector3(3,1.25,1.5),"shell")
	for x in [49.5,64.5]:
		for z in [3,13.5,24]:
			_box(Vector3(x,11,z),Vector3(6,.25,.35),"lamp")
			_light(Vector3(x,10,z),Color("#d2e5ff"),12,2.2)
	_lift(Vector3(67,6,-4.7),Vector3.BACK,tint)
	_cover(55,-12,6,Vector3(2,3.8,8),paint)
	_cover(65.5,-14.5,6,Vector3(4,1.25,1.6),"shell")
	_panel("z",42.4,-21,-15,6,9,paint)
	_cover(54.5,3.5,12,Vector3(1.8,3.6,7.5),paint)
	_cover(45.5,15.5,12,Vector3(1.8,1.25,6.5),"shell")
	_cover(62,12,12,Vector3(1.8,2.6,5),"monolith")
	_cover(61,24,12,Vector3(6,1.25,1.6),"shell")
	_panel("z",71.6,-3,30,12,13.2,"shell")
	_panel("x",29.6,42,71.2,12,13.2,paint)
	_start(Vector3(67.5,6,26),Vector3(62,6,14))
	_start(Vector3(46,6,26),Vector3(54,6,24))
	_start(Vector3(67,6,.6),Vector3(59,6,.6))
	_start(Vector3(53,6,15.5),Vector3(50,6,8))
	_start(Vector3(60,6,15),Vector3(66,6,14))
	_start(Vector3(45,6,15.5),Vector3(52,6,15))

func _west() -> void:
	_quarter = 2
	_approach("west","amber",AMBER)
	_quarter = 0
	# The west wing overlooks the low road and the approach to Intake.
	_deck(-42,-27,-30,-18,HIGH,"amber",[Vector3.LEFT])
	_cover(-31.3,-27.8,12,Vector3(6,1.2,1.4),"west")
	_panel("x",-18.6,-51,-34.5,12,15.8,"west")
	_panel("x",20.6,-71.2,-56,6,10.8,"shell")
	_panel("x",20.6,-46,-42.8,6,9.4,"shell")

func _east() -> void:
	_approach("east","mint",MINT)
	_deck(42,72,-54,-21,L1,"mint",[Vector3.BACK])

	_incline(Vector3(34.5,6,-36),Vector3(34.5,12,-15),6,"east",.4)
	_cover(51,22.5,12,Vector3(10,3.2,1.6),"east")
	_panel("z",42.4,-36,-21,6,10.6,"east")
	_panel("z",71.6,-54,-21,6,10.6,"shell")
	_panel("x",-53.6,42,71.2,6,10.6,"east")
	_panel("x",-26.6,42.8,60,6,10.6,"shell")
	_panel("x",-38,55,71.2,6,10.6,"east")
	_cover(50,-46,6,Vector3(2.4,2.4,7),"shell")
	_cover(62,-46,6,Vector3(4,1.25,1.8),"monolith")
	_cover(50,-32,6,Vector3(4,1.25,1.8),"monolith")
	_start(Vector3(67,6,-49),Vector3(60,6,-49))
	_start(Vector3(54,6,-35.3),Vector3(61,6,-34))
	_start(Vector3(46,6,-23.5),Vector3(53,6,-23.5))

func _north() -> void:
	# Intake is a roofed switching hall with an east exit, sniper bridge
	# and the outside climb to Tower 02.
	_deck(-12,42,-54,-36,L1,"mint",[Vector3.RIGHT])
	_slab(-12,42,-54,-36,11.6,"shell",.6)
	_panel("x",-53.6,-12,42,6,11,"east")
	_wall("z",-11.6,-53.2,-36,6,11,"shell",[[-49,-41,6,10,"mint"]])
	_wall("x",-36.4,-11.2,42,6,11,"east",[[-4,4,6,10,"lamp"],[30.5,38.5,6,10,"mint"]])
	_panel("z",10.5,-53.2,-43.5,6,11,"shell")
	_panel("z",24,-46.2,-36.8,6,11,"shell")
	_cover(-3,-48.5,6,Vector3(1.6,2.6,5),"east")
	_cover(17,-49,6,Vector3(4,1.25,1.8),"monolith")
	_cover(33,-44.5,6,Vector3(4,1.25,1.8),"monolith")
	for x in [-3,8,17,33]:
		_box(Vector3(x,10.9,-45),Vector3(6,.22,.32),"lamp")
		_light(Vector3(x,10,-45),Color("#bafff3"),14,2.4)
	_label("INTAKE",Vector3(17,9,-35.97),0,.045,WHITE)
	_bridge(Vector3(0,6,-36),Vector3(0,6,-15),8,"lamp")
	_panel("z",-3.7,-32,-20,6,11.2,"shell",.45)
	_panel("z",3.7,-33,-21,6,11.2,"east",.45)
	_start(Vector3(18,6,-39.5),Vector3(12,6,-39.5))
	_start(Vector3(6,6,-50),Vector3(0,6,-45))
	_start(Vector3(28,6,-50),Vector3(36,6,-50))
	_pylon(Vector3(10.5,6,-45),"east")

func _service() -> void:
	_deck(-63,16.5,48,66,0,"amber",[Vector3.RIGHT])
	_incline(Vector3(-51,0,48),Vector3(-51,6,21),8,"deck",.45)
	_incline(Vector3(-8.25,0,48),Vector3(-8.25,6,15),7,"west",.45)
	_bridge(Vector3(9,0,48),Vector3(9,0,15),8,"amber")
	_panel("z",5.3,23,41,0,5,"west",.45)
	_panel("z",12.7,20,31,0,5,"shell",.45)
	_wall("x",48.4,-63,16.5,0,5.5,"west",[[-55.5,-46.5,0,4.5,"amber"],[-12.2,-4.3,0,4.5,"amber"],[4.6,13.4,0,4.5,"lamp"]])
	_panel("x",65.6,-63,16.5,0,5.5,"shell")
	_panel("z",-62.6,48.8,65.2,0,5.5,"shell")
	_wall("z",16.1,48.8,65.2,0,5.5,"shell",[[53,61,0,4.5,"amber"]])
	_slab(-63,16.5,48,66,6,"shell")
	for x in [-55,-43,-31,-19,-7,7]:
		_light(Vector3(x,4,57),Color("#ffdb9f"),14,2.2)
		_box(Vector3(x,5.4,57),Vector3(7,.22,.36),"lamp")
	for baffle: Array in [[-41,53.1,"monolith"],[-27,60.9,"west"],[-15,53.1,"monolith"],[1,60.9,"west"]]:
		_cover(baffle[0],baffle[1],0,Vector3(2.2,4.2,8.6),baffle[2])
	_cover(-34,61.5,0,Vector3(4,1.25,1.8),"shell")
	_cover(-20.5,52.5,0,Vector3(1.8,1.25,4),"shell")
	_cover(-7,61,0,Vector3(4,1.25,1.8),"shell")
	_start(Vector3(-35.5,0,53),Vector3(-28,0,53))
	_start(Vector3(-22,0,62),Vector3(-15,0,61))
	_start(Vector3(-58,0,61),Vector3(-50,0,59))
	_start(Vector3(8,0,62),Vector3(9,0,55))
	_label("SERVICE",Vector3(-29.5,3.5,47.96),PI,.06,WHITE)
	_pylon(Vector3(-28.5,0,57),"west")

func _relay() -> void:
	# Relay closes the loop between Tower 01 and Intake: an open alley behind the
	# hall, a roofed switch room, and outside climbs to the overlook and the bay.
	_deck(-72,-30,-54,-30,L1,"amber",[Vector3.BACK])
	_slab(-72,-42,-54,-39,11.6,"shell",.6)
	_panel("x",-53.6,-72,-42,6,11,"relay")
	_panel("z",-71.6,-53.2,-39.8,6,11,"shell")
	_panel("z",-71.6,-39.8,-30,6,9.4,"relay")
	_wall("x",-39.4,-72,-42,6,11,"relay",[[-69.5,-63.5,6,10,"amber"],[-52.5,-46.5,6,10,"amber"]])
	_wall("z",-42.4,-53.2,-39.8,6,11,"relay",[[-53,-48.6,6,10,"amber"]])
	_panel("z",-57.5,-53.2,-46.2,6,11,"shell")
	_cover(-49.5,-44.6,6,Vector3(4,2.5,1.6),"monolith")
	_cover(-65.5,-46.5,6,Vector3(4,1.25,1.8),"monolith")
	for x in [-65,-50]:
		_box(Vector3(x,10.9,-46.5),Vector3(6,.22,.32),"lamp")
		_light(Vector3(x,10,-46.5),Color("#ffe3a8"),13,2.4)
	_label("RELAY",Vector3(-57.5,8.6,-38.97),0,.045,WHITE)
	_cover(-58,-34.6,6,Vector3(2,2.6,4.4),"relay")
	_incline(Vector3(-38,6,-48),Vector3(-38,12,-30),5,"relay",.4)
	_panel("x",-53.7,-42,-30,6,8.6,"shell",.6)
	_bridge(Vector3(-30,6,-45),Vector3(-12,6,-45),8,"amber")
	_panel("z",-24,-49,-44.4,6,8.6,"relay",.45)
	_panel("z",-18,-45.6,-41,6,8.6,"east",.45)
	_start(Vector3(-68,6,-50),Vector3(-61,6,-50))
	_start(Vector3(-60,6,-42),Vector3(-66,6,-42.5))
	_start(Vector3(-54,6,-50.5),Vector3(-47,6,-50.5))
	_pylon(Vector3(-57.5,6,-46),"relay")

func _dynamo() -> void:
	# Dynamo joins Service to Tower 02's hall. A terrace on the hall's level
	# wraps an open generator floor, with cover in the undercroft beneath it.
	_deck(16.5,60,40,66,0,"mint",[Vector3.LEFT])
	_deck(42,60,30,40,0,"mint",[Vector3.BACK])
	_deck(16.5,24,31,40,0,"mint",[Vector3.BACK])
	_deck(13,16.5,32,39,0,"mint",[Vector3.LEFT,Vector3.RIGHT])
	_deck(42,72,30,40,L1,"mint",[Vector3.FORWARD])
	_deck(60,72,40,66,L1,"mint",[Vector3.FORWARD])
	_incline(Vector3(24,0,35),Vector3(42,6,35),6,"dynamo",.45)
	_incline(Vector3(40,0,62),Vector3(60,6,62),6,"dynamo",.45)
	_lift(Vector3(56,0,41.7),Vector3.FORWARD,WHITE)
	_panel("x",30.4,42,60,0,5.1,"shell")
	_panel("z",59.6,30.8,40,0,5.1,"dynamo")
	_panel("z",42.4,30.8,40,0,5.1,"dynamo")
	_cover(49,38.6,0,Vector3(5,2.6,1.4),"monolith")
	for x in [47,55]:
		_light(Vector3(x,4,35),Color("#d8ffe9"),10,2.2)
		_box(Vector3(x,4.95,35),Vector3(5,.2,.32),"lamp")
	# The generator itself: too tall to see over from the floor.
	_cylinder(Vector3(38,2.4,51),4.6,4.8,"dynamo",true)
	_cylinder(Vector3(38,4.86,51),4.2,.14,"monolith",false)
	for h in [.5,3.9]: _cylinder(Vector3(38,h,51),4.72,.3,"mint" if h > 1 else "monolith",false)
	_cylinder(Vector3(38,5.4,51),1.6,1.2,"shell",false)
	_cover(23,57,0,Vector3(1.6,3.2,7),"dynamo")
	_cover(28,46,0,Vector3(4.5,1.25,1.8),"shell")
	_cover(30,61,0,Vector3(1.8,1.25,4.5),"shell")
	_cover(50,51,0,Vector3(1.8,2.6,6),"dynamo")
	_cover(45,45,0,Vector3(3,1.25,1.8),"shell")
	_panel("x",65.7,18,34,0,2.8,"dynamo",.6)
	_panel("z",16.8,40.5,48,0,2.8,"shell",.6)
	_panel("x",39.7,42.2,53,6,7.2,"shell",.5)
	_panel("z",60.3,40.2,57.5,6,7.2,"shell",.5)
	_panel("z",71.6,30,66,6,9.2,"dynamo")
	_panel("x",65.6,60,71.2,6,9.2,"dynamo")
	_cover(66,45,6,Vector3(5,2.6,1.6),"monolith")
	_cover(66.5,55,6,Vector3(1.8,1.25,4),"shell")
	_cover(57,35,6,Vector3(2,2.6,4),"dynamo")
	_label("DYNAMO",Vector3(26,1.6,65.36),PI,.03,WHITE)
	_start(Vector3(45,0,33),Vector3(52,0,34))
	_start(Vector3(51.5,0,32.5),Vector3(53,0,38))
	_start(Vector3(57.5,0,33.5),Vector3(54,0,38))
	_pylon(Vector3(38,0,51),"dynamo")

func _man_cannons() -> void:
	# Two pairs, one along each open side of the yard. Each joins a tower to the wing diagonally beyond it,
	# the longest walks on the station, and leaves over a lethal drop.
	_launcher(Vector3(-62,6,17.5),Vector3(26.5,0,51.5),3.6,"amber")
	_launcher(Vector3(20,0,37.5),Vector3(-50.5,6,18),3.6,"amber")
	_launcher(Vector3(60,6,-34.5),Vector3(-51,6,-35),3.9,"mint")
	_launcher(Vector3(-32,6,-38.5),Vector3(57,6,-29.5),3.6,"mint")

## A cannon and its housing: a dark pad between two rails, with a pair of raked fins aimed up the arc.
func _launcher(at: Vector3, landing: Vector3, seconds: float, stripe: String) -> void:
	_cannon(at,landing,seconds,AMBER if stripe == "amber" else MINT)
	var launch: Vector3 = cannons[-1].launch
	var yaw := atan2(-launch.x,-launch.z)
	var tilt := atan2(launch.y,Vector2(launch.x,launch.z).length())
	var frame := Basis(Vector3.UP,yaw)
	var place := func(offset: Vector3, size: Vector3, surface: String, solid := false, pitch := 0.0) -> void:
		_box(at+frame*offset,size,surface,solid,Vector3(pitch,yaw,0))
	place.call(Vector3(0,.012,0),Vector3(2.3,.03,3.0),"monolith")
	for i in 3: place.call(Vector3(0,.03,.85-i*.75),Vector3(1.5,.02,.12),stripe)
	for s: int in [-1,1]:
		place.call(Vector3(s*1.32,.4,.1),Vector3(.36,.8,3.0),"shell",true)
		place.call(Vector3(s*1.32,.08,.1),Vector3(.44,.16,3.08),"monolith")
		place.call(Vector3(s*1.32,.82,.1),Vector3(.2,.05,2.9),stripe)
		place.call(Vector3(s*1.36,1.15,-1.2),Vector3(.3,.75,2.6),"monolith",true,tilt)
		place.call(Vector3(s*1.19,1.15,-1.2),Vector3(.06,.14,2.3),stripe,false,tilt)

static func armory() -> Array:
	return spots_of([["rocket",Vector3(0,6,5.3),45],["sniper",Vector3(0,6,-26),35],["sword",Vector3.ZERO,90],
		["shotgun",Vector3(9,0,26),25],["shotgun",Vector3(-66,6,-43),45],
		["repeater",Vector3(31,0,54),35],["crystal",Vector3(-31.5,12,-23),40],["crystal",Vector3(66,6,60),40],
		["smg",Vector3(35,6,-40.5),25],["smg",Vector3(-46,0,57),25],
		["br",Vector3(-50,6,-13),25],["br",Vector3(50,6,13),25],
		["frags",Vector3(-49,6,12),18],["frags",Vector3(49,6,-12),18],
		["frags",Vector3(-46,6,-35),25],["frags",Vector3(66,6,36),25],
		["stickies",Vector3(-10,0,59),30],["stickies",Vector3(3,6,-46),30],
		["stickies",Vector3(27,0,42.5),30],["stickies",Vector3(47,6,-41),30]])

func _stock_station() -> void:
	skull_home = Vector3(0,6,0)
	skull_place = "Back at the switchyard"
	_arms(armory())
	# Bots wander between these. The yard and the crossings come up most, so patrols meet.
	patrol_points = [skull_home,Vector3(11,6,-9),Vector3(-11,6,9),Vector3(-46,12,-8),Vector3(47,12,8),
		Vector3(-30,12,-22),Vector3(-50,6,-8),Vector3(50,6,8),Vector3(0,0,0),Vector3(-12,0,57),
		Vector3(3,6,-46),Vector3(-34,6,-36),Vector3(32,0,56),Vector3(50,6,35)]
	for item: Node3D in pickup_nodes.values():
		patrol_points.append(Vector3(item.position.x,item.get_meta("floor"),item.position.z))

func _opening_side(team: int, at: Vector3) -> bool:
	return at.x < -42 if team == 0 else at.x > 42


func _lift(at: Vector3, heading: Vector3, tint: Color) -> void:
	_jet(at,heading,tint)
	_link("lift",at,at+Vector3.UP*L1+heading*3.6,false)

# ---- Fabrication -------------------------------------------------------------

func _deck(x0: float, x1: float, z0: float, z1: float, top: float, stripe: String, joined := []) -> void:
	_slab(x0,x1,z0,z1,top,"deck",.6)
	var center := Vector3((x0+x1)*.5,top,(z0+z1)*.5)
	var size := Vector3(x1-x0,.38,z1-z0)
	_box(center-Vector3.UP*.74,size-Vector3(.4,0,.4),"monolith")
	for s: int in [-1,1]:
		for axis in [Vector3.RIGHT,Vector3.BACK]:
			# The neighbouring slab already supplies the trim on a shared edge.
			if axis*s in joined: continue
			var along: Vector3 = axis.cross(Vector3.UP).abs()
			var edge: Vector3 = center+axis*s*size*.5
			var span: Vector3 = along*size
			_box(edge-Vector3.UP*.35,span+Vector3.UP*.39+axis*.12,"shell")
			_box(edge-Vector3.UP*.17,span*.83+Vector3.UP*.08+axis*.15,stripe)
			for i in int(span.length()/2):
				_box(edge-axis*s*.17+along*(i*2+1-span.length()*.5),along*.6+axis*.14+Vector3.UP*.025,"bronze")

func _bridge(a: Vector3, b: Vector3, width: float, stripe: String) -> void:
	_incline(a,b,width,"deck",.36)
	var along := (b-a).normalized()
	var side := along.cross(Vector3.UP)
	for s: int in [-1,1]:
		var edge := (a+b)*.5+side*s*width*.5
		var span := along.abs()*((b-a).length()-.08)+side.abs()*.14
		_box(edge-Vector3.UP*.32,span+Vector3.UP*.45,"monolith")
		_box(edge-Vector3.UP*.09,span+Vector3.UP*.085+side.abs()*.03,stripe)

func _pylon(at: Vector3, paint: String) -> void:
	_cylinder(at-Vector3.UP*21,1.9,40,paint,false)
	for h in [1.5,3.5,11,20]:
		_cylinder(at-Vector3.UP*h,2.1,.6,"monolith",false)
		_cylinder(at-Vector3.UP*(h+.36),2.05,.12,"lamp",false)

func _tower(x: float, z: float, paint: String, stripe: String, number: String, face: int) -> void:
	_pylon(Vector3(x+face*2,6,z),paint)
	# Keep the numbered face at x + face. Recess the back from the perimeter
	# wall and let the end caps wrap past the paint on both sides.
	_box(Vector3(x+face*.04,13,z),Vector3(1.92,14,6),paint,true)
	_box(Vector3(x,20.2,z),Vector3(2.25,.45,6.25),"shell")
	_label(number,Vector3(x+face*1.02,16.9,z),face*PI/2,.075,WHITE)
	for s: int in [-1,1]:
		var end := z+s*2.86
		_box(Vector3(x,13,end),Vector3(2.3,14,.4),"shell")
		_box(Vector3(x+face*1.17,13,end),Vector3(.09,13.6,.13),stripe)
	for i in 5:
		_box(Vector3(x+face*1.03,13+i*.24,z),Vector3(.14,.14,4),"monolith")
	_box(Vector3(x,22,z),Vector3(.23,4,.23),"monolith")
	_box(Vector3(x,24,z),Vector3(.33,.55,.33),"amber")

# ---- Beyond the playable decks ----------------------------------------------

func _weather() -> void:
	Look.world(self,Vector3(-33,-38,0),{"key": Color("#ffe0b6"),"key_energy": 2.2,
		"ambient": Color("#b7c9e5"),"ambient_energy": .82,"air": .001,
		"fog": Color("#f5c9ae"),"fog_density": .0018,
		"sky": {"ring": 0.0,"cover": .20,"zenith": Color("#205589"),
			"horizon": Color("#f9ac84"),"ground": Color("#efd6bc")}})
	var bank := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(1200,1200)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://look/clouds.gdshader")
	mat.set_shader_parameter("detail",Look.DETAIL)
	bank.mesh = plane
	bank.material_override = mat
	bank.position.y = -26
	bank.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(bank)
	for site: Vector3 in [Vector3(-57,13,-40),Vector3(26,22,-78),Vector3(71,6,-21),
			Vector3(40,18,63),Vector3(-29,3,85),Vector3(-81,27,23)]:
		_turbine(site*Vector3(2.2,1,2.2))
	_probe(Vector3(0,8,6),Vector3(150,24,126))

func _turbine(hub: Vector3) -> void:
	var yaw := atan2(-hub.x,-hub.z)
	var support := hub+hub.normalized()*3*Vector3(1,0,1)
	_cylinder(support-Vector3.UP*32,1.4,64,"shell",false)
	_cylinder(support-Vector3.UP*10,1.48,2,"west",false)
	_box(support,Vector3(3.4,3.2,6),"shell",false,Vector3(0,yaw,0))
	var nacelle := Node3D.new()
	add_child(nacelle)
	nacelle.position = hub
	nacelle.rotation.y = yaw
	var rotor := Node3D.new()
	nacelle.add_child(rotor)
	rotor.rotation.z = hub.x
	var cap := SphereMesh.new()
	cap.radius = 1.9
	cap.height = 3.8
	Models.part(rotor,cap,Vector3.ZERO,Color("#dee5eb"))
	for i in 3:
		var blade := Node3D.new()
		rotor.add_child(blade)
		blade.rotation.z = TAU*i/3
		var foil := CylinderMesh.new()
		foil.radial_segments = 8
		foil.rings = 0
		foil.bottom_radius = 1.45
		foil.top_radius = .36
		foil.height = 21
		var vane := Models.part(blade,foil,Vector3(0,11,0),Color("#f7f1dc"))
		vane.scale.z = .25
		vane.rotation.y = .35
		Models.box(blade,Vector3(0,22.2,0),Vector3(.66,1.5,.2),Color("#ee5525"))
	rotor.create_tween().set_loops().tween_property(rotor,"rotation:z",TAU,16.0+hub.y*.3).as_relative()

func _strut(a: Vector3, b: Vector3, width: float, paint: String) -> void:
	_box((a+b)*.5,Vector3(width,width,(b-a).length()),paint,false,Basis.looking_at(b-a).get_euler())

# Roof fans and the dark strip around the fascia distinguish the enclosed halls
# from the flat, walkable roofs on the short routes. `front` is the wall the strip hangs on.
func _fan_bank(first: float, count: int, step: float, z: float, y: float, front: float, stripe: String) -> void:
	for i in count:
		var hub := Vector3(first+i*step,y,z)
		_cylinder(hub,6.1,.15,"monolith",false)
		_cylinder(hub+Vector3.UP*.08,5.7,.06,stripe,false)
		_cylinder(hub+Vector3.UP*.12,5.5,.06,"monolith",false)
		_cylinder(hub+Vector3.UP*.2,1.3,.2,"shell",false)
		for j in 12:
			var yaw := TAU*j/12
			var pos := hub+Vector3.UP*.17+Vector3(0,0,3.2).rotated(Vector3.UP,yaw)
			_box(pos,Vector3(.9,.12,4.2),"deck",false,Vector3(0,yaw+.32,0))
		var edge := Vector3(hub.x,y-.65,front)
		_box(edge,Vector3(step,1,.16),"monolith")
		_box(edge,Vector3(step*.7,.12,.18),stripe)
		_box(edge+Vector3(-step*.48,-2,0),Vector3(.4,5,.3),"monolith")

func _guides() -> void:
	_fan_bank(-55,5,15.9,57,6,66.05,"amber")
	_fan_bank(-3,3,18,-45,11.6,-35.95,"mint")
	_fan_bank(-64.5,2,15,-46.5,11.6,-38.95,"amber")
	for s: int in [-1,1]:
		var stripe := "amber" if s < 0 else "mint"
		var number := "01" if s < 0 else "02"
		# Identify the tower even when its beacon is out of view.
		_label(number,Vector3(s*7.47,9.3,1.95),-s*PI/2,.06,WHITE)
		for z in [-5.5,9.4]:
			_box(Vector3(s*8,8.8,z),Vector3(1.12,5.6,.34),"monolith")
			_box(Vector3(s*7.42,8.8,z),Vector3(.08,4.6,.12),stripe)
		# Vent stacks and the painted band on the long exterior wall.
		_quarter = 2 if s < 0 else 0
		for z in [-13,2,25]:
			_box(Vector3(72.03,8.8,z),Vector3(.12,4.2,7),"monolith")
			for j in 6:
				_box(Vector3(72.12,7.3+.58*j,z),Vector3(.2,.29,6.4),"deck")
		_box(Vector3(72.1,11.1,4.5),Vector3(.16,.13,49),stripe)
		_label("BAY  "+number,Vector3(49,10.88,-2.16),0,.016,WHITE)
		_label("YARD",Vector3(56.04,8.4,-12),PI/2,.02,WHITE)
		_label("YARD",Vector3(53.96,8.4,-12),-PI/2,.02,WHITE)
		_box(Vector3(28.5,11.78,-3.97),Vector3(27,.25,.14),"monolith")
		_box(Vector3(28.5,11.78,-15.03),Vector3(27,.25,.14),"monolith")
		_quarter = 0
	# The outer doors say where they lead.
	_label("RELAY",Vector3(-57,9.4,-29.16),0,.02,WHITE)
	_label("DYNAMO",Vector3(57,9.4,29.16),PI,.02,WHITE)
	_label("UP",Vector3(-5.6,2.7,-14.16),0,.03,WHITE)
	_label("UP",Vector3(-3.8,2.7,14.16),PI,.03,WHITE)

func _trusses() -> void:
	# Brackets under the decks and paired ribs beneath the exposed walkways.
	for station: Array in [[Vector3(-69,6,-15),3,24],[Vector3(69,6,15),24,3],[Vector3(10.5,6,-45),21,24],
			[Vector3(-28.5,0,57),24,24],[Vector3(-57.5,6,-46),13,24],[Vector3(38,0,51),19,19]]:
		for s: int in [-1,1]:
			var joint: Vector3 = station[0]+Vector3(1.5*s,-13,0)
			var end: Vector3 = station[0]+Vector3((station[1] if s < 0 else station[2])*s,-.8,0)
			_strut(joint,end,1,"monolith")
			_strut(joint+Vector3.DOWN,end+Vector3.DOWN*.6,.28,"bronze")
	for s: int in [-1,1]:
		for offset in [-3.7,3.7]:
			_strut(Vector3(s*15,-.6,s*8.25+offset),Vector3(s*42,5.4,s*8.25+offset),.4,"monolith")
		for z in [-14.4,-4.6]:
			var start := Vector3(s*15,5.5,s*z)
			for i in 9:
				var a := start+Vector3.RIGHT*s*i*3
				var b := a+Vector3.RIGHT*s*3
				var joint := (a+b)*.5-Vector3.UP*1.3
				_strut(a,joint,.18,"monolith")
				_strut(b,joint,.18,"monolith")
			_strut(start-Vector3.UP*1.3,start+Vector3(s*27,-1.3,0),.25,"shell")
	_cylinder(Vector3(0,-2,0),9,2.2,"monolith",false)
	_cylinder(Vector3(0,-2.6,0),9.1,.16,"amber",false)
	_cylinder(Vector3(0,-3.6,0),7.5,1.1,"shell",false)
	_cylinder(Vector3(0,-17,0),4.4,26,"monolith",false)
