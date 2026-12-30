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
		"shell": _paint("#d9d6cd"),
		"monolith": _paint("#253446",3),
		"bronze": _paint("#ffb125",2),
		"west": _paint("#ec651d"),
		"east": _paint("#078988"),
		"relay": _paint("#c9971c"),
		"dynamo": _paint("#7c4a86"),
		"amber": Look.glow(AMBER,1.6),
		"mint": Look.glow(MINT,1.6),
		"lamp": Look.glow(Color("#fff2cc"),1.7)}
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
	_finish_walls()
	_flush_geometry()

func _paint(tint: String, pattern := 4) -> Material:
	return Look.surface(Color(tint),pattern,{"alt": Color(tint).darkened(.10),"moss_amount": 0.0,"rough": .54,"metal": .23,
		"bevel": .045,"stains": .14,"carve": .42})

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
		_cover(s*6.1,-4.7,6,Vector3(3,1.15,1.6),"shell")
		_cover(s*11.7,1,6,Vector3(2.2,1.25,2.8),"shell")
		_cover(s*3.9,9.8,6,Vector3(1.6,1.25,2.6),"monolith")
		# The machinery bay below has a cross passage and separate exits up.
		_wall("z",s*14.6,-15,15,0,5.4,paint,[[s*8.25-3.6,s*8.25+3.6,0,3.8,stripe]])
		_cover(s*5.4,s*3,0,Vector3(3,5.4,7),"shell")
		_cover(s*10.5,-s*8,0,Vector3(1.8,1.3,3),"monolith")
		_light(Vector3(s*9,3.7,-s*6),Color("#bedfff"),15,2.8)
		_strip(Vector3(s*9,4.93,-s*6),Vector3(.35,.2,7))
		_beams("x",-14.2,14.2,[s*11.6],5.07)
	_cover(-1,-10.4,6,Vector3(5.2,2.6,1.3),"monolith")
	# The low road runs under the sniper bridge's west side and climbs to Relay.
	_deck(-15,-5,-36,-15,0,"lamp",[Vector3.BACK])
	_incline(Vector3(-15,0,-32),Vector3(-30,6,-32),6,"relay",.45)
	_cover(-9,-25,0,Vector3(1.6,2.6,5),"monolith")
	_parapet(Vector3(-14.8,0,-35.8),Vector3(-5.2,0,-35.8),"shell")
	_parapet(Vector3(-5.2,0,-35.8),Vector3(-5.2,0,-15),"shell")
	_parapet(Vector3(-14.8,0,-28.8),Vector3(-14.8,0,-15),"relay")
	_deck(-3,3,15,21,0,"lamp",[Vector3.FORWARD])
	_parapet(Vector3(-2.8,0,15),Vector3(-2.8,0,20.8),"shell")
	_parapet(Vector3(-2.8,0,20.8),Vector3(2.8,0,20.8),"shell")
	_parapet(Vector3(2.8,0,20.8),Vector3(2.8,0,15),"shell")
	# Low walls close the yard's corners. The sides with a lift under them stay open.
	_parapet(Vector3(4.2,6,-14.8),Vector3(15.1,6,-14.8),"east")
	_parapet(Vector3(4.2,6,14.8),Vector3(14.8,6,14.8),"shell")
	_parapet(Vector3(-15.1,6,14.8),Vector3(-11.9,6,14.8),"west")
	_lift(Vector3(-10,0,-16.7),Vector3.BACK,WHITE)
	_lift(Vector3(0,0,16.7),Vector3.FORWARD,WHITE)
	_wall("x",-14.6,-14.2,14.2,0,5.4,"shell",[[-13,-7,0,4.5,"lamp"]])
	_wall("x",14.6,-14.2,14.2,0,5.4,"shell",[[-2.4,2.4,0,4.4,"lamp"],[5.2,12.8,0,4.4,"amber"]])
	_light(Vector3(0,4,0),WHITE,14,2.2)

# Build the shared approaches facing east. Turning the west side by 180 degrees
# puts its protected entry on the south side of the yard, opposite the east entry.
func _approach(paint: String, stripe: String, tint: Color) -> void:
	# The exposed high road is a shortcut. Directly beneath it a wider ramp
	# descends into the machinery bay, enclosed all the way.
	_incline(Vector3(15,6,8.25),Vector3(42,12,8.25),5,paint,.45)
	_incline(Vector3(15,0,8.25),Vector3(42,6,8.25),8,"deck",.45)
	_bay_ramp(paint)
	for x in [20,28.5,37]:
		_light(Vector3(x,1.5+(x-15)*6/27.0+2.6,8.25),tint,10,1.4)

	# The middle route is a lighted gallery. The offset bulkheads stop a
	# player standing in one doorway from firing straight through the other.
	_deck(15,42,-15,-4,L1,stripe,[Vector3.LEFT,Vector3.RIGHT])
	_panel("z",15.5,-14.2,-8.8,6,11.5,paint)
	_wall("x",-14.6,15,42,6,11.5,"shell",[[18,23,7.3,9.8,stripe],[26.5,31,7.3,9.8,stripe],[34.5,39,7.3,9.8,stripe]])
	_panel("x",-4.4,15,42,6,11.5,paint)
	_panel("z",24,-10.4,-4.8,6,11.5,"monolith")
	_panel("z",33,-14.2,-8.6,6,11.5,"monolith")
	_cover(28.5,-5.875,6,Vector3(3,1.25,2.15),"shell")
	_slab(15,42,-15,-4,HIGH,"deck")
	_cover(20,-7.8,12,Vector3(1.6,2.8,6.6),paint)
	_cover(28,-13.9,12,Vector3(8,1.15,1.4),"shell")
	_panel("x",-4.5,15,29.4,12,14.8,paint)
	_panel("z",15.5,-15,-4.9,12,13.2,"shell")
	_panel("z",41.6,-11,-4.4,12,15.5,"shell")
	for x in [19.7,28.5,37.5]:
		_strip(Vector3(x,11.36,-9.5),Vector3(.28,.15,8.5))
		_light(Vector3(x,9.8,-9.5),Color("#ffe7cc"),10.5,2)
	_beams("z",-14.2,-4.8,[17.3,21.9,26.2,30.8,35.2,39.8],11.5)
	_box(Vector3(28.5,10.55,-3.96),Vector3(26,.12,.1),stripe)
	_label("YARD",Vector3(24.43,8.5,-7.6),PI/2,.022,WHITE)

	# Both spawn halls have two exits towards the centre, a side door to the
	# lift courtyard and two more to the outer loop. The upper floor is their ceiling.
	_deck(42,72,-21,30,L1,stripe)
	_deck(42,72,-3,30,HIGH,stripe)
	_deck(29.4,42,-4,3,HIGH,stripe,[Vector3.RIGHT,Vector3.FORWARD])
	_tower(71,15,paint,stripe,"01" if paint == "west" else "02",-1)
	_wall("z",42.4,-3,30,6,11.5,paint,[[4.65,11.85,6,9.7,"lamp"]])
	_panel("z",42.4,-4.8,-3,6,11.5,paint)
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
			_strip(Vector3(x,10.94,z),Vector3(6,.25,.35))
			_light(Vector3(x,9,z),Color("#d2e5ff"),12,2.2)
	_beams("x",42.8,56.1,[8.2,18.8],11.07)
	_beams("x",56.9,71.2,[8.2,18.8],11.07)
	_lift(Vector3(67,6,-4.7),Vector3.BACK,tint)
	_cover(55,-12,6,Vector3(2,3.8,8),paint)
	_cover(65.5,-14.5,6,Vector3(4,1.25,1.6),"shell")
	_panel("z",42.4,-21,-14.2,6,9,paint)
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
	# This stops short of the ramp, so that a rider can swerve on the way out of the cannon beside it.
	_panel("x",20.6,-71.2,-58.5,6,10.8,"shell")
	_panel("x",20.6,-46,-42.8,6,9.4,"shell")

func _east() -> void:
	_approach("east","mint",MINT)
	_deck(42,72,-54,-21,L1,"mint",[Vector3.BACK])

	_incline(Vector3(34.5,6,-36),Vector3(34.5,12,-15),6,"east",.4)
	_ramp_rails(Vector3(34.5,6,-36),Vector3(34.5,12,-15),6,"shell")
	_cover(51,22.5,12,Vector3(10,3.2,1.6),"east")
	_panel("z",42.4,-36.8,-21,6,10.6,"east")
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
		_strip(Vector3(x,10.88,-45),Vector3(6,.22,.32))
		_light(Vector3(x,9,-45),Color("#bafff3"),14,2.4)
	_label("INTAKE",Vector3(17,9,-35.97),0,.045,WHITE)
	_bridge(Vector3(0,6,-36),Vector3(0,6,-15),8,"lamp")
	# The way to the sniper is a covered gallery. It has no windows where the towers could see the rifle.
	_wall("z",-3.6,-36.1,-15,6,10.45,"shell",[[-34,-29.5,7.3,9.4,"mint"],[-20.3,-16.8,7.3,9.4,"mint"]])
	_wall("z",3.6,-36.1,-15,6,10.45,"east",[[-34,-29.5,7.3,9.4,"mint"],[-20.3,-16.8,7.3,9.4,"mint"]])
	_panel("x",-15.4,-3.2,3.2,9.8,10.45,"shell")
	_slab(-4,4,-36,-15,10.95,"shell")
	_beams("x",-3.2,3.2,[-33.7,-27.6,-23.4,-17.2],10.45)
	for z in [-30.7,-20.3]:
		_strip(Vector3(0,10.34,z),Vector3(.3,.18,3.6))
		_light(Vector3(0,9.6,z),Color("#d9fff6"),9,1.5)
	_beams("z",-53.2,-36.8,[-8,2.5,13,26.5,38.5],11)
	_start(Vector3(18,6,-39.5),Vector3(12,6,-39.5))
	_start(Vector3(6,6,-50),Vector3(0,6,-45))
	_start(Vector3(28,6,-50),Vector3(36,6,-50))
	_pylon(Vector3(10.5,6,-45),"east")

func _service() -> void:
	_deck(-63,16.5,48,66,0,"amber",[Vector3.RIGHT])
	_incline(Vector3(-51,0,48),Vector3(-51,6,21),8,"deck",.45)
	_incline(Vector3(-8.25,0,48),Vector3(-8.25,6,15),7,"west",.45)
	_ramp_rails(Vector3(-51,0,48),Vector3(-51,6,21),8,"shell")
	_ramp_rails(Vector3(-8.25,0,48),Vector3(-8.25,6,15),7,"shell")
	_bridge(Vector3(9,0,48),Vector3(9,0,15),8,"amber")
	# The crossing is covered at both ends. Its middle stays open to the sky,
	# because the man cannon on the Dynamo side fires over it, still low there.
	_wall("z",5.4,15,48,0,4.7,"west",[[17,20.5,1.3,3.4,"amber"],[33,38,1.3,3.4,"amber"],[41.5,45.5,1.3,3.4,"amber"]])
	_panel("z",12.6,15,32,0,4.7,"shell")
	_wall("z",12.6,39,48,0,4.7,"shell",[[41.5,45.5,1.3,3.4,"amber"]])
	for roof: Array in [[15,32],[39,48]]:
		_slab(5,13,roof[0],roof[1],5.2,"shell")
		var middle: float = (roof[0]+roof[1])*.5
		_strip(Vector3(9,4.59,middle),Vector3(.3,.18,4))
		_light(Vector3(9,3.8,middle),Color("#ffdb9f"),11,1.7)
		_beams("x",5.8,12.2,[middle-3.2,middle+3.2],4.7)
	_wall("x",48.4,-63,16.5,0,5.5,"west",[[-55.5,-46.5,0,4.5,"amber"],[-12.2,-4.3,0,4.5,"amber"],[4.6,13.4,0,4.5,"lamp"]])
	_panel("x",65.6,-63,16.5,0,5.5,"shell")
	_panel("z",-62.6,48.8,65.2,0,5.5,"shell")
	_wall("z",16.1,48.8,65.2,0,5.5,"shell",[[53,61,0,4.5,"amber"]])
	_slab(-63,16.5,48,66,6,"shell")
	for x in [-55,-43,-31,-19,-7,7]:
		_light(Vector3(x,3.2,57),Color("#ffdb9f"),14,2.2)
		_strip(Vector3(x,5.38,57),Vector3(7,.22,.36))
	_beams("z",48.8,65.2,[-49,-37,-25,-13,0],5.5)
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
		_strip(Vector3(x,10.88,-46.5),Vector3(6,.22,.32))
		_light(Vector3(x,9,-46.5),Color("#ffe3a8"),13,2.4)
	_label("RELAY",Vector3(-57.5,8.6,-38.97),0,.045,WHITE)
	_cover(-58,-34.6,6,Vector3(2,2.6,4.4),"relay")
	_incline(Vector3(-38,6,-48),Vector3(-38,12,-30),5,"relay",.4)
	# Only a kerb here: riders of the northern man cannon come in low over the top of this ramp.
	_ramp_rails(Vector3(-38,6,-48),Vector3(-38,12,-30),5,"shell",.3)
	_ramp_rails(Vector3(-15,0,-32),Vector3(-30,6,-32),6,"shell")
	_beams("z",-53.2,-39.8,[-70,-60.5,-54.5,-45],11)
	_panel("x",-53.7,-42,-29.2,6,8.6,"shell",.6)
	_bridge(Vector3(-30,6,-45),Vector3(-12,6,-45),8,"amber")
	_wall("x",-48.6,-30,-11.9,6,10.45,"shell",[[-28,-24.8,7.3,9.4,"amber"],[-17.2,-14,7.3,9.4,"mint"]])
	_wall("x",-41.4,-30,-11.9,6,10.45,"relay",[[-28,-24.8,7.3,9.4,"amber"],[-17.2,-14,7.3,9.4,"mint"]])
	_panel("z",-29.6,-48.2,-41.8,9.8,10.45,"relay")
	_panel("z",-29.6,-53.4,-49,6,8.6,"shell",.6)
	_slab(-30,-12,-49,-41,10.95,"shell")
	for x in [-26.5,-15.5]:
		_strip(Vector3(x,10.34,-45),Vector3(3.2,.18,.3))
		_light(Vector3(x,9.6,-45),Color("#ffe3a8") if x < -20 else Color("#bafff3"),9,1.5)
	_panel("z",-24,-48.2,-44.4,6,10.45,"relay",.45)
	_panel("z",-18,-45.6,-41.8,6,10.45,"east",.45)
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
	_panel("x",30.4,42,60,0,5.4,"shell")
	_panel("z",59.6,30.8,40,0,5.4,"dynamo")
	_panel("z",42.4,30.8,40,0,5.4,"dynamo")
	_ramp_rails(Vector3(24,0,35),Vector3(42,6,35),6,"shell")
	_ramp_rails(Vector3(40,0,62),Vector3(60,6,62),6,"shell")
	_parapet(Vector3(13,0,32.2),Vector3(16.5,0,32.2),"shell")
	_parapet(Vector3(13,0,38.8),Vector3(16.5,0,38.8),"shell")
	_cover(49,38.6,0,Vector3(5,2.6,1.4),"monolith")
	for x in [47,55]:
		_light(Vector3(x,4,35),Color("#d8ffe9"),10,2.2)
		_strip(Vector3(x,4.93,35),Vector3(5,.2,.32))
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
	_panel("z",16.8,40.5,48.8,0,2.8,"shell",.6)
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
	_launcher(Vector3(-62,6,17.5),Vector3(29.5,0,52.5),3.6,"amber")
	_launcher(Vector3(20,0,37.5),Vector3(-50.5,6,18),3.6,"amber")
	_launcher(Vector3(60,6,-34.5),Vector3(-51,6,-35),3.9,"mint")
	_launcher(Vector3(-32,6,-38.5),Vector3(57,6,-29.5),3.6,"mint")

## A cannon and the two arms of its housing, which look/man_cannon.gd draws.
func _launcher(at: Vector3, landing: Vector3, seconds: float, stripe: String) -> void:
	_cannon(at,landing,seconds,AMBER if stripe == "amber" else MINT)
	var launch: Vector3 = cannons[-1].launch
	var yaw := atan2(-launch.x,-launch.z)
	var tilt := atan2(launch.y,Vector2(launch.x,launch.z).length())
	for s: int in [-1,1]:
		for part: Array in [[Vector3(s*1.32,.4,.1),Vector3(.36,.8,3.0),0.0],[Vector3(s*1.36,1.15,-1.2),Vector3(.3,.75,2.6),tilt]]:
			var collider := CollisionShape3D.new()
			collider.shape = BoxShape3D.new()
			collider.shape.size = part[1]
			collider.position = at+Basis(Vector3.UP,yaw)*part[0]
			collider.rotation = Vector3(part[2],yaw,0)
			_static_body.add_child(collider)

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
	hills = [[Vector3(0,L1,0),5.6,"Switchyard"],[Vector3(4,L1,-44.8),5.0,"Intake"],[Vector3(-64.6,L1,-44.5),4.7,"Relay"],
		[Vector3(-34,0,57),5.0,"Service"],[Vector3(29.5,0,55),5.0,"Dynamo"]]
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

# ---- Finish ------------------------------------------------------------------

## A box between two points on a slope that keeps its ends upright, so it meets the walls at both ends without a
## wedge of daylight. `rise` is the way its sides point: straight up for a wall, or leaning in for a coving.
func _sloped(a: Vector3, b: Vector3, rise: Vector3, thick: float, surface: String, solid := false) -> void:
	var way := b-a
	var turned := Basis(Vector3.UP,_quarter*PI/2)
	var frame := turned*Basis(way,rise,way.cross(rise).normalized()*thick)
	var center := turn((a+b+rise)*.5,_quarter)
	_batches[surface if solid else surface+"_detail"].append(Transform3D(frame,center))
	if not solid: return
	var points := PackedVector3Array()
	for x: float in [-.5,.5]:
		for y: float in [-.5,.5]:
			for z: float in [-.5,.5]: points.append(frame*Vector3(x,y,z))
	var collider := CollisionShape3D.new()
	collider.shape = ConvexPolygonShape3D.new()
	collider.shape.points = points
	collider.position = center
	_static_body.add_child(collider)

## A low wall with a cap and an end post, level or along a ramp.
func _parapet(a: Vector3, b: Vector3, surface: String, height := 1.0) -> void:
	var way := (b-a).normalized()
	_sloped(a,b,Vector3.UP*height,.3,surface,true)
	# The trim stops just short of the ends, inside the posts.
	var from := a+way*.02
	var to := b-way*.02
	_sloped(from,to,Vector3.UP*.16,.38,"monolith")
	_sloped(from+Vector3.UP*(height-.05),to+Vector3.UP*(height-.05),Vector3.UP*.12,.42,"monolith")
	_sloped(from+Vector3.UP*(height-.14),to+Vector3.UP*(height-.14),Vector3.UP*.05,.35,"bronze")
	for foot: Vector3 in [a+way*.2,b-way*.2]:
		_box(foot+Vector3.UP*(height*.5+.06),Vector3(.46,height+.24,.46),"monolith")

func _ramp_rails(foot: Vector3, lip: Vector3, width: float, surface: String, height := 1.0) -> void:
	var side := (lip-foot).cross(Vector3.UP).normalized()*(width*.5-.17)
	for s: int in [-1,1]: _parapet(foot+side*s,lip+side*s,surface,height)

## The tunnel round the ramp into the machinery bay. The high road is its ceiling. The coving between
## that and the walls is too steep to stand on, so falling off the road is still fatal.
func _bay_ramp(paint: String) -> void:
	var foot := Vector3(15,0,0)
	var lip := Vector3(42,6,0)
	var place := func(along: float, h: float, z: float) -> Vector3: return foot.lerp(lip,along)+Vector3(0,h,z)
	_sloped(place.call(0,-.45,4.45),place.call(1,-.45,4.45),Vector3.UP*4.3,.4,paint,true)
	# The outer side looks out over the drop through a long window.
	_sloped(place.call(0,-.45,12.05),place.call(1,-.45,12.05),Vector3.UP*1.7,.4,paint,true)
	_sloped(place.call(0,3.0,12.05),place.call(1,3.0,12.05),Vector3.UP*.85,.4,paint,true)
	for h: float in [1.2,2.96]:
		_sloped(place.call(0,h,12.05),place.call(1,h,12.05),Vector3.UP*.1,.52,"monolith")
	_sloped(place.call(0,3.8,4.35),place.call(1,3.8,4.35),Vector3(0,1.75,1.5),.22,"shell",true)
	_sloped(place.call(0,3.8,12.15),place.call(1,3.8,12.15),Vector3(0,1.75,-1.5),.22,"shell",true)
	for z: float in [4.45,12.05]:
		var lean := 1.5 if z < 8 else -1.5
		_sloped(place.call(0,0,z),place.call(1,0,z),Vector3.UP*.3,.52,"monolith")
		_sloped(place.call(0,3.7,z),place.call(1,3.7,z),Vector3.UP*.2,.5,"monolith")
		for i in 6:
			var from := i*.192+.002
			var to := from+.036
			_sloped(place.call(from,0,z),place.call(to,0,z),Vector3.UP*3.85,.56,"monolith",z > 8)
			_sloped(place.call(from,3.76,z+lean*.02),place.call(to,3.76,z+lean*.02),Vector3(0,1.75,lean),.36,"monolith")
	for i in 5:
		var middle := i*.192+.115
		_sloped(place.call(middle-.055,5.38,8.25),place.call(middle+.055,5.38,8.25),Vector3.UP*.18,.55,"monolith")
		_sloped(place.call(middle-.05,5.33,8.25),place.call(middle+.05,5.33,8.25),Vector3.UP*.1,.28,"lamp")

## A ceiling light in a dark housing.
func _strip(at: Vector3, size: Vector3) -> void:
	_box(at,size,"lamp")
	_box(at+Vector3.UP*size.y*.35,Vector3(size.x+.24,size.y*.8,size.z+.24),"monolith")

## Beams from a to b along `axis` at each of these places, under a ceiling at height `under`.
func _beams(axis: String, a: float, b: float, places: Array, under: float) -> void:
	for at: float in places:
		_place(axis,at,(a+b)*.5,under-.13,Vector3(b-a,.3,.5),"deck")
		_place(axis,at,(a+b)*.5,under-.29,Vector3(b-a,.05,.16),"bronze")

## Every wall as it goes up, so that _finish_walls can trim it once its neighbours are known.
var _walls: Array[Dictionary] = []
var _wall_now := []
## Where each sign is and half its width.
var _captions: Array[Array] = []

func _wall(axis: String, at: float, from: float, to: float, y0: float, y1: float, surface: String, holes := []) -> void:
	_wall_now = [y0,y1,holes]
	super(axis,at,from,to,y0,y1,surface,holes)
	_wall_now = []

func _panel(axis: String, at: float, a: float, b: float, y0: float, y1: float, surface: String, thick := T) -> void:
	super(axis,at,a,b,y0,y1,surface,thick)
	if b-a < .02 or y1-y0 < .02: return
	var wall := {"axis": axis,"at": at,"a": a,"b": b,"y0": y0,"y1": y1,"thick": thick,"quarter": _quarter,
		"foot": true,"head": true,"full": y1-y0,"open": [true,true]}
	if _wall_now:
		wall.full = _wall_now[1]-_wall_now[0]
		wall.foot = y0 == _wall_now[0]
		wall.head = y1 == _wall_now[1]
		for hole: Array in _wall_now[2]:
			# Doorways and windows bring their own frame.
			if is_equal_approx(a,hole[1]) or is_equal_approx(a,hole[0]): wall.open[0] = false
			if is_equal_approx(b,hole[0]) or is_equal_approx(b,hole[1]): wall.open[1] = false
	_walls.append(wall)

func _label(caption: String, pos: Vector3, yaw: float, scale_per_pixel: float, tint: Color) -> void:
	super(caption,pos,yaw,scale_per_pixel,tint)
	_captions.append([turn(pos,_quarter),caption.length()*17*scale_per_pixel])

## Whether something put up here would cover a sign.
func _captioned(at: Vector3) -> bool:
	at = turn(at,_quarter)
	for caption: Array in _captions:
		var off: Vector3 = at-caption[0]
		if Vector2(off.x,off.z).length() < caption[1]+.5 and absf(off.y) < 5: return true
	return false

## Skirting, a cornice, ribs and end caps for every wall. They also cover the joints where walls, floors and ceilings meet.
func _finish_walls() -> void:
	var solids: Array[Transform3D] = []
	for key: String in _batches:
		if not key.ends_with("_detail"):
			for box: Transform3D in _batches[key]: solids.append(box.affine_inverse())
	for wall in _walls:
		_quarter = wall.quarter
		var length: float = wall.b-wall.a
		var tall: float = wall.y1-wall.y0
		var middle: float = (wall.a+wall.b)*.5
		if wall.foot:
			_place(wall.axis,wall.at,middle,wall.y0+.15,Vector3(length+.04,.34,wall.thick+.12),"monolith")
			_place(wall.axis,wall.at,middle,wall.y0+.35,Vector3(length+.04,.05,wall.thick+.07),"bronze")
		if wall.head:
			# Tall walls run up behind the ceiling, so their cornice reaches down below it.
			var drop := .62 if wall.full > 5 else .3
			_place(wall.axis,wall.at,middle,wall.y1-drop*.5+.02,Vector3(length+.04,drop+.04,wall.thick+.12),"monolith")
		if wall.foot and wall.head:
			if tall > 2 and length > 6:
				var bays := floori(length/4.4)
				for i in range(1,bays):
					var along: float = lerpf(wall.a,wall.b,float(i)/bays)
					var spot := Vector3(along,wall.y0+tall*.5,wall.at) if wall.axis == "x" else Vector3(wall.at,wall.y0+tall*.5,along)
					if _captioned(spot): continue
					_place(wall.axis,wall.at,along,wall.y0+tall*.5,Vector3(.46,tall-.02,wall.thick+.16),"monolith")
					_place(wall.axis,wall.at,along,wall.y0+tall*.5,Vector3(.1,tall*.45,wall.thick+.2),"bronze")
		for end in 2:
			if not wall.open[end]: continue
			var edge: float = wall.b if end else wall.a
			var out := .06 if end else -.06
			var probe := Vector3(edge+out,wall.y0+tall*.5,wall.at) if wall.axis == "x" else Vector3(wall.at,wall.y0+tall*.5,edge+out)
			probe = turn(probe,_quarter)
			var buried := false
			for solid in solids:
				var off := (solid*probe).abs()
				if off[off.max_axis_index()] < .5:
					buried = true
					break
			if buried: continue
			_place(wall.axis,wall.at,edge-signf(out)*.16,wall.y0+tall*.5+.02,Vector3(.4,tall+.06,wall.thick+.2),"monolith")
	_quarter = 0
	_walls.clear()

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
