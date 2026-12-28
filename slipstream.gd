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
	_stock_station()
	if DisplayServer.get_name() != "headless":
		_weather()
		_trusses()
		_guides()
		_glow_items()
		gate_sound = _chime()
	_flush_geometry()

func _paint(tint: String, pattern := 4) -> Material:
	return Look.surface(Color(tint),pattern,{"moss_amount": 0.0,"rough": .54,"metal": .23,
		"bevel": .065,"stains": .32,"carve": .3})

func _crossing() -> void:
	_deck(-10,10,-10,10,L1,"lamp")
	_deck(-10,10,-10,10,0,"lamp")
	_cylinder(Vector3(0,6.01,0),4.5,.02,"bronze",false)
	_cylinder(Vector3(0,6.03,0),4.3,.025,"monolith",false)
	_cylinder(Vector3(0,6.05,0),4,.02,"deck",false)

	# The switchyard stays open overhead. Solid fins block crossfire at the
	# launcher but leave a lane round each end and a duel above the roofline.
	for s: int in [-1,1]:
		var paint := "west" if s < 0 else "east"
		var stripe := "amber" if s < 0 else "mint"
		_panel("z",s*5.3,-3.8,6.4,6,11.8,paint,1)
		_box(Vector3(s*5.3,11.8,1.3),Vector3(1.16,.25,10.4),"shell")
		_box(Vector3(s*5.3,11.5,1.3),Vector3(1.06,.12,10),stripe)
		_cover(s*3.9,-3.1,6,Vector3(1.7,1.15,1.4),"shell")
		_cover(s*7.7,1.1,6,Vector3(1.9,1.25,2),"shell")
		# The machinery bay below has a cross passage and two separate exits up.
		_wall("z",s*9.6,-10,10,0,5.4,paint,[[s*5.5-2.8,s*5.5+2.8,0,4.2,stripe]])
		_cover(s*3.5,s*2,0,Vector3(2.3,5.4,4.8),"shell")
		_light(Vector3(s*6,3.7,-s*4),Color("#bedfff"),11,2.6)
		_box(Vector3(s*6,5,-s*4),Vector3(.35,.2,5),"lamp")
	_cover(-.7,-7,6,Vector3(3.6,2.6,1.1),"monolith")
	_deck(-10,-3,-15,-10,0,"lamp",[Vector3.BACK])
	_deck(-2,2,10,15,0,"lamp",[Vector3.FORWARD])
	_lift(Vector3(-6.5,0,-11.7),Vector3.BACK,"lamp",WHITE)
	_lift(Vector3(0,0,11.7),Vector3.FORWARD,"lamp",WHITE)
	_wall("x",-9.6,-9.2,9.2,0,5.4,"shell",[[-8.5,-4.5,0,4.5,"lamp"]])
	_wall("x",9.6,-9.2,9.2,0,5.4,"shell",[[-1.8,1.8,0,4.4,"lamp"],[3.5,8.5,0,4.4,"amber"]])
	_light(Vector3(0,4,0),WHITE,10,2)

# Build the shared approaches facing east. Turning the west side by 180 degrees
# puts its protected entry on the south side of the yard, opposite the east entry.
func _approach(paint: String, stripe: String, tint: Color) -> void:
	# The exposed high road is a shortcut. Directly beneath it a wider ramp
	# descends behind a solid wall into the machinery bay.
	_incline(Vector3(10,6,5.5),Vector3(28,12,5.5),3.8,paint,.45)
	_incline(Vector3(10,0,5.5),Vector3(28,6,5.5),6,"deck",.45)
	var tilt := Vector3(0,0,atan2(6,18))
	for side in [2.7,8.3]:
		var h := 4.6 if side < 5 else 1.25
		_box(Vector3(19,3+h*.5,side),Vector3(18.9,h*.95,.4),paint,true,tilt)
		_box(Vector3(19,3+h,side),Vector3(18.9,.13,.5),"shell",false,tilt)
	_light(Vector3(19,6,5.5),tint,9,1.4)

	# The middle route is a lighted gallery. The offset bulkheads stop a
	# player standing in one doorway from firing straight through the other.
	_deck(10,28,-10,-2,L1,stripe,[Vector3.LEFT,Vector3.RIGHT])
	_panel("z",10.4,-9.2,-5.8,6,11.5,paint)
	_wall("x",-9.6,10,28,6,11.5,"shell",[[13,17,7.3,9.8,stripe],[21,25,7.3,9.8,stripe]])
	_panel("x",-2.4,10,28,6,11.5,paint)
	_panel("z",22,-9.2,-5.7,6,11.5,"monolith")
	_panel("z",16,-6.3,-2.8,6,11.5,"monolith")
	_slab(10,28,-10,-2,HIGH,"deck")
	_cover(13.5,-5,12,Vector3(1.4,2.8,5.2),paint)
	_cover(18,-9.2,12,Vector3(6,1.15,1.2),"shell")
	_panel("x",-2.5,10,20,12,14.8,paint)
	_panel("z",10.5,-10,-2.9,12,13.2,"shell")
	_panel("z",27.6,-7,-2.9,12,15.5,"shell")
	for x in [13,19,25]:
		_box(Vector3(x,11.4,-6),Vector3(.28,.15,5.7),"lamp")
		_light(Vector3(x,9.8,-6),Color("#ffe7cc"),8,1.8)
	_box(Vector3(19,10.55,-1.96),Vector3(17,.12,.1),stripe)
	_label("YARD",Vector3(16.43,8.5,-4.55),PI/2,.018,WHITE)

	# Both spawn halls have two exits towards the centre and a side door to
	# the lift courtyard. The upper floor is their ceiling.
	_deck(28,48,-14,20,L1,stripe)
	_deck(28,48,-2,20,HIGH,stripe)
	_deck(20,28,-2,2,HIGH,stripe,[Vector3.RIGHT])
	_tower(47,10,paint,stripe,"01" if paint == "west" else "02",-1)
	_wall("z",28.4,-2,20,6,11.5,paint,[[2.6,8.4,6,10.4,"lamp"]])
	_wall("x",-1.6,28.8,47.2,6,11.5,"shell",[[31,36,6,10,stripe],[40,44,6,10,stripe]])
	_panel("z",47.6,-14,20,6,11.5,"shell")
	_panel("x",19.6,28.8,47.2,6,11.5,paint)
	_wall("z",37.5,2,19.2,6,11.5,"shell",[[7,12,6,10.4,stripe]])
	_cover(32.8,12.4,6,Vector3(3.5,2.6,1.6),paint)
	_cover(42.5,4,6,Vector3(4,2.65,1.4),paint)
	for x in [33,42]:
		for z in [5,15]:
			_box(Vector3(x,11,z),Vector3(4,.25,.35),"lamp")
			_light(Vector3(x,10,z),Color("#d2e5ff"),10,2.1)
	_lift(Vector3(42,6,-3.7),Vector3.BACK,stripe,tint)
	_cover(38,-8,6,Vector3(1.6,3.8,6),paint)
	_panel("z",28.4,-14,-10,6,9,paint)
	_cover(36.5,2.2,12,Vector3(1.5,3.6,5),paint)
	_cover(30,9.8,12,Vector3(1.5,1.25,4.5),"shell")
	_panel("z",47.6,-2,20,12,13.2,"shell")
	_panel("x",19.6,28,47.2,12,13.2,paint)
	_start(Vector3(43,6,16),Vector3(40,6,9))
	_start(Vector3(31,6,17),Vector3(36,6,16))
	_start(Vector3(44,6,.6),Vector3(39,6,.6))
	_start(Vector3(35,6,5),Vector3(34,6,10))

func _west() -> void:
	_quarter = 2
	_approach("west","amber",AMBER)
	_quarter = 0
	# The west wing overlooks the approach to Intake.
	_deck(-28,-18,-20,-12,HIGH,"amber",[Vector3.LEFT])
	_cover(-23,-18.6,12,Vector3(7,1.2,1.4),"west")
	_panel("x",-12.5,-34,-23,12,15.8,"west")
	_panel("x",13.6,-47.2,-38,6,10.8,"shell")
	_panel("x",13.6,-30,-28.8,6,9.4,"shell")

func _east() -> void:
	_approach("east","mint",MINT)
	_deck(28,48,-36,-14,L1,"mint",[Vector3.BACK])

	_incline(Vector3(23,6,-24),Vector3(23,12,-10),4.5,"east",.4)
	_cover(34,15,12,Vector3(7,3.2,1.5),"east")
	_panel("z",28.4,-24,-14,6,10.6,"east")
	_panel("z",47.6,-36,-14,6,10.6,"shell")
	_panel("x",-35.6,28,47.2,6,10.6,"east")
	_panel("x",-18,28.8,40,6,10.6,"shell")
	_panel("x",-25,37,47.2,6,10.6,"east")
	_cover(34,-30,6,Vector3(2,2.4,5),"shell")

func _north() -> void:
	# Intake is a roofed switching hall with an east exit, sniper bridge
	# and the outside climb to Tower 02.
	_deck(-8,28,-36,-24,L1,"mint",[Vector3.RIGHT])
	_slab(-8,28,-36,-24,11.6,"shell",.6)
	_panel("x",-35.6,-8,28,6,11,"east")
	_wall("z",-7.6,-35.2,-24,6,11,"shell",[[-33,-27,7.6,10,"mint"]])
	_wall("x",-24.4,-7.2,28,6,11,"east",[[-2.6,2.6,6,10,"lamp"],[20.5,25.5,6,10,"mint"]])
	_panel("z",7,-35.2,-29,6,11,"shell")
	_panel("z",16,-30.8,-24.8,6,11,"shell")
	for x in [-2,11,22]:
		_box(Vector3(x,10.9,-30),Vector3(6,.22,.32),"lamp")
		_light(Vector3(x,10,-30),Color("#bafff3"),12,2.4)
	_label("INTAKE",Vector3(11.5,9,-23.97),0,.032,WHITE)
	_bridge(Vector3(0,6,-24),Vector3(0,6,-10),5.5,"lamp")
	_panel("z",-2.5,-21,-13,6,11.2,"shell",.45)
	_panel("z",2.5,-22,-14,6,11.2,"east",.45)
	_start(Vector3(12,6,-27),Vector3(5,6,-27))
	_start(Vector3(4,6,-33),Vector3(-2,6,-31))
	_pylon(Vector3(7,6,-30),"east")

func _service() -> void:
	_deck(-42,11,32,44,0,"amber")
	_incline(Vector3(-34,0,32),Vector3(-34,6,14),6,"deck",.45)
	_incline(Vector3(-5.5,0,32),Vector3(-5.5,6,10),5.4,"west",.45)
	_bridge(Vector3(6,0,32),Vector3(6,0,10),5.8,"amber")
	_panel("z",3.4,16,27,0,5,"west",.45)
	_panel("z",8.6,14,25,0,5,"shell",.45)
	_wall("x",32.4,-42,11,0,5.5,"west",[[-37,-31,0,4.5,"amber"],[-8.3,-2.7,0,4.5,"amber"],[3.1,8.9,0,4.5,"lamp"]])
	_panel("x",43.6,-42,11,0,5.5,"shell")
	_panel("z",-41.6,32.8,43.2,0,5.5,"shell")
	_panel("z",10.6,32.8,43.2,0,5.5,"shell")
	_slab(-42,11,32,44,6,"shell")
	for x in [-35,-22,-10,4]:
		_light(Vector3(x,4,38),Color("#ffdb9f"),12,2.2)
		_box(Vector3(x,5.4,38),Vector3(6,.22,.36),"lamp")
	_cover(-26,35.8,0,Vector3(2,4.2,5.8),"monolith")
	_cover(-15,40.2,0,Vector3(2,4.2,5.8),"monolith")
	_cover(0,35.8,0,Vector3(2,3.5,5.8),"west")
	_start(Vector3(-23,0,36),Vector3(-17,0,36))
	_start(Vector3(-18,0,41),Vector3(-24,0,41))
	_label("SERVICE",Vector3(-19.5,3.5,31.96),PI,.042,WHITE)
	_pylon(Vector3(-19,0,38),"west")

func _stock_station() -> void:
	skull_home = Vector3(0,6,0)
	skull_place = "Back at the switchyard"
	_arms([["rocket",Vector3(0,6,3.5),45],["sniper",Vector3(0,6,-17),35],
		["shotgun",Vector3(6,0,21),25],["frags",Vector3(-33,6,8),18],
		["frags",Vector3(33,6,-8),18]])
	patrol_points = [skull_home,Vector3(-31,12,-5),Vector3(32,12,5),Vector3(-21,12,-15),
		Vector3(-33,6,-5),Vector3(33,6,5),Vector3(0,0,0),Vector3(-8,0,39),Vector3(2,6,-31)]
	for item: Node3D in pickup_nodes.values():
		patrol_points.append(item.position-Vector3.UP*.68)

func _opening_side(team: int, at: Vector3) -> bool:
	return at.x < -28 if team == 0 else at.x > 28


func _lift(at: Vector3, heading: Vector3, stripe: String, tint: Color) -> void:
	_jet(at,heading,stripe,tint)
	_link("lift",at,at+Vector3.UP*L1+heading*3.6,false)
	_light(at+Vector3.UP*1.6,tint,5,1.6)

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
		_turbine(site*Vector3(1.55,1,1.55))
	_probe(Vector3(0,8,0),Vector3(100,24,86))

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

# Roof fans and the dark strip around the fascia distinguish the two enclosed
# halls from the flat, walkable roofs on the short routes.
func _fan_bank(first: float, count: int, z: float, y: float, stripe: String) -> void:
	for i in count:
		var hub := Vector3(first+i*10,y,z)
		_cylinder(hub,4.1,.15,"monolith",false)
		_cylinder(hub+Vector3.UP*.08,3.8,.06,stripe,false)
		_cylinder(hub+Vector3.UP*.12,3.65,.06,"monolith",false)
		_cylinder(hub+Vector3.UP*.2,.9,.2,"shell",false)
		for j in 12:
			var yaw := TAU*j/12
			var pos := hub+Vector3.UP*.17+Vector3(0,0,2.1).rotated(Vector3.UP,yaw)
			_box(pos,Vector3(.61,.12,2.75),"deck",false,Vector3(0,yaw+.32,0))
		var edge := hub+Vector3(0,-.65,6.05)
		_box(edge,Vector3(10,1,.16),"monolith")
		_box(edge,Vector3(7,.12,.18),stripe)
		_box(edge+Vector3(-4.8,-2,0),Vector3(.4,5,.3),"monolith")

func _guides() -> void:
	_fan_bank(-35,5,38,6,"amber")
	_fan_bank(0,3,-30,11.6,"mint")
	for s: int in [-1,1]:
		var stripe := "amber" if s < 0 else "mint"
		var number := "01" if s < 0 else "02"
		# Identify the tower even when its beacon is out of view.
		_label(number,Vector3(s*4.77,9.3,1.3),-s*PI/2,.048,WHITE)
		for z in [-3.6,6.2]:
			_box(Vector3(s*5.3,8.8,z),Vector3(1.12,5.6,.34),"monolith")
			_box(Vector3(s*4.72,8.8,z),Vector3(.08,4.6,.12),stripe)
		# Vent stacks and the painted band on the long exterior wall.
		_quarter = 2 if s < 0 else 0
		for x in [32,38,44]:
			_box(Vector3(x,8.8,20.03),Vector3(5,4.2,.12),"monolith")
			for j in 6:
				_box(Vector3(x,7.3+.58*j,20.12),Vector3(4.5,.29,.2),"deck")
		_box(Vector3(38,11.1,20.1),Vector3(19,.13,.16),stripe)
		_label("BAY  "+number,Vector3(33.5,10.88,-1.16),0,.012,WHITE)
		_label("YARD",Vector3(38.84,8.4,-8),PI/2,.016,WHITE)
		_label("YARD",Vector3(37.16,8.4,-8),-PI/2,.016,WHITE)
		_box(Vector3(19,11.78,-1.97),Vector3(18,.25,.14),"monolith")
		_box(Vector3(19,11.78,-10.03),Vector3(18,.25,.14),"monolith")
		_quarter = 0
	_label("UP",Vector3(-2.7,2.7,-9.16),0,.025,WHITE)
	_label("UP",Vector3(-3.4,2.7,9.16),PI,.025,WHITE)

func _trusses() -> void:
	# Brackets under the decks and paired ribs beneath the exposed walkways.
	for station: Vector3 in [Vector3(-45,6,-10),Vector3(45,6,10),Vector3(7,6,-30),Vector3(-19,0,38)]:
		for s: int in [-1,1]:
			var extension := 15
			if absf(station.x) > 40: extension = 2 if station.x*s > 0 else 14
			var joint := station+Vector3(1.5*s,-10,0)
			var end := station+Vector3(extension*s,-.8,0)
			_strut(joint,end,.8,"monolith")
			_strut(joint+Vector3.DOWN,end+Vector3.DOWN*.6,.22,"bronze")
	for s: int in [-1,1]:
		for offset in [-2.7,2.7]:
			_strut(Vector3(s*10,-.6,s*5.5+offset),Vector3(s*28,5.4,s*5.5+offset),.32,"monolith")
		for z in [-9.6,-2.4]:
			var start := Vector3(s*10,5.5,s*z)
			for i in 6:
				var a := start+Vector3.RIGHT*s*i*3
				var b := a+Vector3.RIGHT*s*3
				var joint := (a+b)*.5-Vector3.UP*1.3
				_strut(a,joint,.18,"monolith")
				_strut(b,joint,.18,"monolith")
			_strut(start-Vector3.UP*1.3,start+Vector3(s*18,-1.3,0),.25,"shell")
	_cylinder(Vector3(0,-2,0),6,2.2,"monolith",false)
	_cylinder(Vector3(0,-2.6,0),6.1,.16,"amber",false)
	_cylinder(Vector3(0,-3.6,0),5,1.1,"shell",false)
	_cylinder(Vector3(0,-17,0),3,26,"monolith",false)
