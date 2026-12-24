extends RefCounted

const SoldierMesh = preload("res://player/soldier_mesh.gd")
const DARK := Color("#2c2f2c")
const PLATE := Color("#4b4f48")
const EDGE := Color("#6e7168")
const GUNMETAL := preload("res://look/gunmetal.gdshader")
static var _unshadowed: Shader
const LIGHT := Color("#9ff6ff")
const ORANGE := Color("#f09a4e")

static func part(parent: Node3D, mesh: Mesh, p: Vector3, color: Color, glow := false) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	var mat: Material
	if glow:
		var lit := StandardMaterial3D.new()
		lit.albedo_color = color
		lit.roughness = 0.6
		lit.emission_enabled = true
		lit.emission = color
		lit.emission_energy_multiplier = 2.0
		mat = lit
	else:
		# Worn gunmetal; the mesh bounds tell the shader where each part's edges are.
		var worn := ShaderMaterial.new()
		worn.shader = GUNMETAL
		worn.set_shader_parameter("albedo",color)
		var extents := mesh.get_aabb().size*.5
		worn.set_shader_parameter("extents",extents)
		# Thin bars are all edge; keep their wear from turning the whole part bright.
		var thin := minf(extents.x,minf(extents.y,extents.z))
		worn.set_shader_parameter("wear",clampf((thin-.004)/.02,.1,1.0))
		worn.set_shader_parameter("shape",1 if mesh is CylinderMesh else 0)
		mat = worn
	item.mesh = mesh
	item.material_override = mat
	item.position = p
	parent.add_child(item)
	return item

static func box(parent: Node3D, p: Vector3, size: Vector3, tint: Color, glow := false) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return part(parent, mesh, p, tint, glow)

static func tube(parent: Node3D, p: Vector3, radius: float, length: float, tint: Color, glow := false) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = length
	mesh.radial_segments = 12
	var item := part(parent, mesh, p, tint, glow)
	item.rotation.x = PI/2
	return item

const SHELL_PROFILE := [Vector2(-0.38,-0.5),Vector2(0.38,-0.5),Vector2(0.5,-0.3),Vector2(0.5,0.28),Vector2(0.31,0.5),Vector2(-0.31,0.5),Vector2(-0.5,0.28),Vector2(-0.5,-0.3)]
# A peaked spine: flat underside, steep flanks and a narrow ridge.
const KEEL_PROFILE := [Vector2(-0.4,-0.5),Vector2(0.4,-0.5),Vector2(0.5,-0.3),Vector2(0.5,0.05),Vector2(0.1,0.5),Vector2(-0.1,0.5),Vector2(-0.5,0.05),Vector2(-0.5,-0.3)]
const HEX_PROFILE := [Vector2(-0.25,-0.5),Vector2(0.25,-0.5),Vector2(0.5,0.0),Vector2(0.25,0.5),Vector2(-0.25,0.5),Vector2(-0.5,0.0)]
const BRASS := Color("#9a7d45")
const SHELL_RED := Color("#7a2c22")
const RUBBER := Color("#1c1e1d")
const CRYSTAL := Color("#c18af4")
# Dimmer glow tints for lit parts that sit right in front of the camera.
const COIL := Color("#2d8494")
const CRYSTAL_DEEP := Color("#6a3d98")
const ArcSpark = preload("res://player/arc_spark.gd")
const GunFx = preload("res://player/gun_fx.gd")

# A bevelled metal extrusion with clipped shoulders and a flat upper rail.
static func shell(parent: Node3D, p: Vector3, size: Vector3, tint: Color, glow := false) -> MeshInstance3D:
	return extrude(parent,p,size,SHELL_PROFILE,tint,glow)

## Extrudes a convex profile (in -0.5..0.5 units) along local Z.
static func extrude(parent: Node3D, p: Vector3, size: Vector3, profile: Array, tint: Color, glow := false) -> MeshInstance3D:
	var n := profile.size()
	var points := PackedVector3Array()
	for depth in [-0.5,0.5]:
		for c: Vector2 in profile:
			points.append(Vector3(c.x*size.x,c.y*size.y,depth*size.z))
	var surf := SurfaceTool.new()
	surf.begin(Mesh.PRIMITIVE_TRIANGLES)
	surf.set_smooth_group(-1)
	for i in n:
		var j := (i+1)%n
		for index in [i,i+n,j,j,i+n,j+n]:
			surf.add_vertex(points[index])
	for i in range(1,n-1):
		for index in [0,i,i+1,n,i+n+1,i+n]:
			surf.add_vertex(points[index])
	surf.generate_normals()
	return part(parent,surf.commit(),p,tint,glow)

## A bar running from a to b.
static func strut(parent: Node3D, a: Vector3, b: Vector3, thickness: Vector2, tint: Color, glow := false) -> MeshInstance3D:
	var item := box(parent,(a+b)*.5,Vector3(thickness.x,thickness.y,a.distance_to(b)),tint,glow)
	item.basis = Basis.looking_at(b-a,Vector3.UP)
	return item

## An empty marker that other scripts find by name: "Muzzle" for flashes, "Eject" for spent cases,
## and "Slide", "Bolt", "Pump" and "Spikes" for the parts that move when the gun fires.
static func marker(parent: Node3D, id: String, p: Vector3) -> Node3D:
	var node := Node3D.new()
	node.name = id
	node.position = p
	parent.add_child(node)
	return node

static func glow_level(item: MeshInstance3D, energy: float) -> MeshInstance3D:
	(item.material_override as StandardMaterial3D).emission_energy_multiplier = energy
	return item

static func gun(id: String, hands := true, tint := Color("#5a5f52")) -> Node3D:
	var root := Node3D.new()
	match id:
		"sword":
			box(root,Vector3(0,-0.03,0),Vector3(.07,.07,.24),DARK)
			shell(root,Vector3(0,0,-.12),Vector3(.25,.08,.12),EDGE)
			for side in [-1,1]:
				var blade := CylinderMesh.new()
				blade.top_radius = 0
				blade.bottom_radius = .068
				blade.height = .72
				blade.radial_segments = 4
				var edge := part(root,blade,Vector3(side*.085,.012,-.49),Color("#a9f3ff"),true)
				edge.rotation.x = -PI/2
				edge.rotation.y = side*.09
		"repeater":
			_repeater(root)
		"smg":
			_smg(root,hands)
		"crystal":
			_crystal(root)
		"rocket":
			_rocket(root)
		"shotgun":
			_shotgun(root,hands)
		"sniper":
			_sniper(root,hands)
		"pistol":
			_pistol(root,hands)
		_:
			_battle_rifle(root,hands)
	if hands:
		# Both hands and forearms move with the weapon. Their world counterparts cast its shadow.
		gauntlet(root, Vector3(.035,-.087,.065), Vector3(.18,-.22,.37), tint)
		var support := Node3D.new()
		support.name = "SupportHand"
		root.add_child(support)
		support.visible = id not in ["sword","pistol"]
		gauntlet(support, Vector3(-.068,-.065,-.235), Vector3(-.27,-.24,.15), tint)
	return root

## Lightning gun: a ridged keel ending in a capacitor cell, with two splayed prongs at the muzzle.
## The prong tips centre on the tether's MUZZLE point.
static func _repeater(root: Node3D) -> void:
	var alloy := Color("#3f4540")
	extrude(root,Vector3(0,.0,-.055),Vector3(.105,.12,.52),KEEL_PROFILE,alloy)
	shell(root,Vector3(0,-.078,.012),Vector3(.075,.17,.093),DARK)
	shell(root,Vector3(0,-.07,-.24),Vector3(.07,.07,.12),DARK)
	# Chevron ribs climb the ridge toward the shooter.
	for i in 6:
		var z := .15 - i*.075
		for side in [-1,1]:
			var rib := box(root,Vector3(side*.026,.05,z),Vector3(.062,.016,.02),DARK)
			rib.rotation = Vector3(0,side*.55,-side*.62)
	# Capacitor cell where a stock would be, banded with glowing coils.
	tube(root,Vector3(0,.0,.235),.06,.09,DARK)
	for z in [.212,.258]:
		tube(root,Vector3(0,.0,z),.063,.007,COIL,true)
	tube(root,Vector3(0,.0,.283),.03,.006,COIL,true)
	for side in [-1,1]:
		box(root,Vector3(side*.056,-.02,.1),Vector3(.006,.01,.2),COIL,true)
	# Emitter head and the forked prongs.
	shell(root,Vector3(0,.02,-.34),Vector3(.12,.1,.07),DARK)
	var tips: Array[Vector3] = []
	for side in [-1,1]:
		# Each prong sweeps up and out from the emitter, then hooks back in toward its partner.
		var base := Vector3(side*.05,.04,-.355)
		var elbow := Vector3(side*.175,.095,-.4)
		var tip := Vector3(side*.07,.06,-.485)
		strut(root,base,elbow,Vector2(.034,.04),alloy)
		strut(root,elbow,tip,Vector2(.028,.034),alloy)
		box(root,elbow,Vector3(.045,.05,.045),DARK)
		var reach := (tip-elbow).normalized()
		strut(root,tip-reach*.016,tip+reach*.01,Vector2(.018,.018),LIGHT,true)
		tips.append(tip+reach*.01)
	var arc := ArcSpark.new()
	arc.setup(tips[0],tips[1])
	root.add_child(arc)
	marker(root,"Muzzle",(tips[0]+tips[1])*.5)

## Compact machine pistol: no stock, a side-mounted magazine and a wire stock folded along the flank.
static func _smg(root: Node3D, hands: bool) -> void:
	var alloy := Color("#454943")
	shell(root,Vector3(0,0,-.1),Vector3(.11,.12,.3),alloy)
	shell(root,Vector3(0,-.078,.012),Vector3(.075,.17,.093),DARK)
	tube(root,Vector3(0,.008,-.30),.031,.17,DARK)
	tube(root,Vector3(0,.008,-.39),.024,.04,EDGE)
	shell(root,Vector3(-.105,-.012,-.14),Vector3(.11,.05,.065),DARK)
	box(root,Vector3(-.163,-.012,-.14),Vector3(.012,.06,.072),PLATE)
	for side in [-1,1]:
		strut(root,Vector3(side*.062,.025,.05),Vector3(side*.062,.0,-.2),Vector2(.009,.009),EDGE)
	box(root,Vector3(0,.0,-.205),Vector3(.135,.035,.012),EDGE)
	# The charging handle rattles back with every round.
	var bolt := marker(root,"Bolt",Vector3(.062,.035,-.06))
	box(bolt,Vector3.ZERO,Vector3(.012,.022,.07),EDGE)
	tube(bolt,Vector3(.016,.0,-.02),.010,.026,EDGE).rotation = Vector3(0,0,PI*.5)
	for i in 3:
		box(root,Vector3(0,.052,-.285-i*.034),Vector3(.05,.012,.014),DARK)
	marker(root,"Eject",Vector3(.07,.03,-.05))
	marker(root,"Muzzle",Vector3(0,.008,-.42))
	if hands:
		ammo_display(root,Vector3(0,.058,.05),Vector2(.07,.045))

## Crystal seeker: hexagonal body, an exposed glowing crystal magazine and a guard cage.
static func _crystal(root: Node3D) -> void:
	var alloy := Color("#3f423f")
	extrude(root,Vector3(0,.0,-.1),Vector3(.13,.12,.4),HEX_PROFILE,alloy)
	shell(root,Vector3(0,-.078,.012),Vector3(.075,.17,.093),DARK)
	# The rack: two rows of needles raked forward. They disappear as the magazine is spent.
	var rack := marker(root,"Spikes",Vector3(0,.052,-.275))
	for i in 10:
		var spike := Node3D.new()
		rack.add_child(spike)
		spike.position = Vector3((i%2-.5)*.058,.004,floori(i*.5)*.050)
		var shard := GunFx.crystal(spike,.62)
		shard.basis = Basis.from_euler(Vector3(.80,(i%2-.5)*-.55,0)).scaled_local(Vector3(.62,.62,.54))
	# The magazine: a cluster of crystals behind the grip, held in two bent guard bars.
	for c: Vector4 in [Vector4(0,.065,.13,.09),Vector4(-.026,.055,.17,.065),Vector4(.026,.05,.16,.07),Vector4(0,.045,.2,.05)]:
		var shard := GunFx.crystal(root,.5)
		shard.position = Vector3(c.x,c.y-.01,c.z)
		shard.basis = Basis.from_euler(Vector3(1.15,c.x*-8,0)).scaled_local(Vector3(.75,.75,c.w*4.4))
	box(root,Vector3(0,.0,.16),Vector3(.11,.04,.14),DARK)
	for side in [-1,1]:
		strut(root,Vector3(side*.055,.02,.08),Vector3(side*.045,.11,.16),Vector2(.012,.012),EDGE)
		strut(root,Vector3(side*.045,.11,.16),Vector3(side*.045,.03,.235),Vector2(.012,.012),EDGE)
	box(root,Vector3(0,.0,-.31),Vector3(.15,.15,.03),DARK)
	# Three claws cradle the shard as it leaves.
	for i in 3:
		var spoke := Vector3.UP.rotated(Vector3.BACK,TAU*i/3)
		strut(root,spoke*.062+Vector3(0,0,-.315),spoke*.040+Vector3(0,0,-.43),Vector2(.020,.020),EDGE)
	marker(root,"Muzzle",Vector3(0,0,-.44))

## Twin-tube launcher: two slim barrels side by side, a warhead showing in each.
static func _rocket(root: Node3D) -> void:
	var olive := Color("#4c5340")
	for side in [-1,1]:
		tube(root,Vector3(side*.078,.02,-.22),.070,.74,olive)
		tube(root,Vector3(side*.078,.02,-.585),.078,.05,DARK)
		tube(root,Vector3(side*.078,.02,.145),.077,.05,DARK)
		# Sooty bore with a dull heat ring, so the rear reads as a vent rather than a flat cap.
		tube(root,Vector3(side*.078,.02,.171),.056,.004,Color("#0c0d0d"))
		glow_level(tube(root,Vector3(side*.078,.02,.1735),.030,.002,Color("#5c2412"),true),.5)
		for i in 4:
			var vane := box(root,Vector3(side*.078,.02,.176),Vector3(.112,.008,.006),EDGE)
			vane.rotation.z = PI*.25*i
		var nose := CylinderMesh.new()
		nose.top_radius = .008
		nose.bottom_radius = .052
		nose.height = .10
		nose.radial_segments = 12
		part(root,nose,Vector3(side*.078,.02,-.625),SHELL_RED).rotation.x = -PI/2
	for z in [-.44,-.16,.06]:
		shell(root,Vector3(0,.02,z),Vector3(.315,.165,.045),DARK)
	box(root,Vector3(0,.088,-.20),Vector3(.045,.02,.56),PLATE)
	for i in 4:
		box(root,Vector3(0,.100,-.34+i*.06),Vector3(.030,.006,.028),Color("#8c6a2c"))
	shell(root,Vector3(0,-.085,.012),Vector3(.075,.15,.093),DARK)
	shell(root,Vector3(0,-.07,-.24),Vector3(.07,.08,.12),DARK)
	box(root,Vector3(0,-.07,.10),Vector3(.15,.04,.12),RUBBER)
	box(root,Vector3(-.10,.126,-.06),Vector3(.06,.055,.16),DARK)
	glow_level(box(root,Vector3(-.10,.126,.023),Vector3(.040,.032,.006),ORANGE,true),1.1)
	marker(root,"Muzzle",Vector3(0,.02,-.68))
	marker(root,"Exhaust",Vector3(0,.02,.20))

## Bullpup burst rifle: magazine behind the grip, optic bridge and a slotted muzzle brake.
static func _battle_rifle(root: Node3D, hands: bool) -> void:
	shell(root,Vector3(0,0,-.12),Vector3(.126,.125,.49),PLATE)
	tube(root,Vector3(0,.012,-.435),.024,.16,DARK)
	shell(root,Vector3(0,-.025,.126),Vector3(.12,.118,.17),DARK)
	box(root,Vector3(0,-.11,.105),Vector3(.065,.1,.055),DARK)
	for i in 3:
		box(root,Vector3(0,-.025,.218+i*.008),Vector3(.122,.12-i*.012,.006),RUBBER)
	shell(root,Vector3(0,-.062,-.26),Vector3(.115,.085,.19),DARK)
	for i in 4:
		box(root,Vector3(0,.035,-.36+i*.035),Vector3(.130,.018,.012),DARK)
	# Muzzle brake: three collars with gaps between them.
	tube(root,Vector3(0,.013,-.53),.022,.13,DARK)
	for i in 3:
		tube(root,Vector3(0,.013,-.490-i*.038),.036,.022,EDGE)
	for z in [-.18,-.03]:
		box(root,Vector3(0,.076,z),Vector3(.055,.065,.04),DARK)
	tube(root,Vector3(0,.125,-.10),.046,.23,DARK)
	tube(root,Vector3(0,.125,.017),.036,.007,Color("#45678f"))
	box(root,Vector3(.065,.025,-.06),Vector3(.006,.032,.15),DARK)
	var bolt := marker(root,"Bolt",Vector3(.070,.028,-.10))
	box(bolt,Vector3.ZERO,Vector3(.012,.020,.055),EDGE)
	marker(root,"Eject",Vector3(.075,.03,-.07))
	marker(root,"Muzzle",Vector3(0,.013,-.60))
	_readout(root,hands,.125,.142)

## Bolt-action anti-materiel rifle: long fluted barrel, slab brake and a tall optic.
static func _sniper(root: Node3D, hands: bool) -> void:
	var paint := Color("#4d5546")
	extrude(root,Vector3(0,0,-.12),Vector3(.112,.125,.49),HEX_PROFILE,paint)
	# Skeleton stock: two struts to a tall butt plate, with a cheek riser.
	strut(root,Vector3(0,.035,.12),Vector3(0,.03,.33),Vector2(.03,.03),DARK)
	strut(root,Vector3(0,-.05,.1),Vector3(0,-.09,.33),Vector2(.03,.035),DARK)
	box(root,Vector3(0,-.03,.34),Vector3(.055,.17,.03),RUBBER)
	box(root,Vector3(0,.052,.24),Vector3(.040,.022,.12),PLATE)
	shell(root,Vector3(0,-.062,-.26),Vector3(.1,.07,.19),DARK)
	box(root,Vector3(0,-.10,-.06),Vector3(.05,.09,.10),DARK)
	tube(root,Vector3(0,.013,-.60),.026,.48,EDGE)
	for i in 6:
		var flute := box(root,Vector3.ZERO,Vector3(.008,.008,.34),DARK)
		flute.position = Vector3(0,.026,0).rotated(Vector3.BACK,TAU*i/6)+Vector3(0,.013,-.62)
	# The brake vents left and right, which is where its flash goes.
	for i in 3:
		box(root,Vector3(0,.013,-.855-i*.034),Vector3(.105,.058,.018),DARK)
	box(root,Vector3(0,.013,-.89),Vector3(.060,.050,.11),DARK)
	for z in [-.2,.0]:
		box(root,Vector3(0,.08,z),Vector3(.05,.06,.035),DARK)
	tube(root,Vector3(0,.14,-.1),.036,.34,DARK)
	tube(root,Vector3(0,.14,-.29),.056,.07,DARK)
	tube(root,Vector3(0,.14,.075),.043,.03,DARK)
	tube(root,Vector3(0,.14,.0915),.034,.003,Color("#31506f"))
	tube(root,Vector3(0,.14,-.326),.05,.005,Color("#45678f"))
	box(root,Vector3(.05,.14,-.08),Vector3(.03,.035,.035),PLATE)
	var bolt := marker(root,"Bolt",Vector3(.040,.040,.045))
	tube(bolt,Vector3(0,0,-.03),.013,.09,EDGE)
	strut(bolt,Vector3(0,0,0),Vector3(.075,-.018,.010),Vector2(.013,.013),EDGE)
	var knob := SphereMesh.new()
	knob.radius = .018
	knob.height = .036
	knob.radial_segments = 10
	knob.rings = 5
	part(bolt,knob,Vector3(.084,-.020,.011),RUBBER)
	marker(root,"Eject",Vector3(.06,.05,-.05))
	marker(root,"Muzzle",Vector3(0,.013,-.96))
	_readout(root,hands,.125,.142)

## Pump shotgun: a fat vented barrel over a tube magazine, bronze pump and shells on the flank.
static func _shotgun(root: Node3D, hands: bool) -> void:
	var bronze := Color("#3d2c1e")
	shell(root,Vector3(0,-.005,-.03),Vector3(.122,.135,.31),Color("#3d403c"))
	shell(root,Vector3(0,-.045,.175),Vector3(.092,.115,.17),bronze)
	box(root,Vector3(0,-.045,.27),Vector3(.098,.125,.03),RUBBER)
	shell(root,Vector3(0,-.10,.035),Vector3(.066,.12,.075),bronze)
	# Barrel above, magazine tube below, and a slotted heat shield wrapped over the top.
	tube(root,Vector3(0,.032,-.42),.037,.50,EDGE)
	tube(root,Vector3(0,-.042,-.38),.030,.42,DARK)
	tube(root,Vector3(0,-.042,-.60),.034,.03,EDGE)
	tube(root,Vector3(0,.032,-.665),.046,.035,DARK)
	for i in 7:
		shell(root,Vector3(0,.048,-.225-i*.052),Vector3(.092,.058,.030),DARK)
	for side in [-1,1]:
		box(root,Vector3(side*.043,.042,-.38),Vector3(.010,.016,.36),PLATE)
	box(root,Vector3(0,-.005,-.56),Vector3(.030,.06,.025),DARK)
	var pump := marker(root,"Pump",Vector3(0,-.046,-.40))
	shell(pump,Vector3.ZERO,Vector3(.104,.084,.18),bronze)
	for i in 5:
		shell(pump,Vector3(0,0,-.066+i*.033),Vector3(.112,.092,.012),RUBBER)
	box(root,Vector3(-.065,.0,-.02),Vector3(.010,.06,.2),DARK)
	for i in 5:
		var shell_case := tube(root,Vector3(-.082,.0,-.1+i*.04),.016,.05,SHELL_RED)
		shell_case.rotation = Vector3.ZERO
		box(root,Vector3(-.082,-.028,-.1+i*.04),Vector3(.032,.012,.032),BRASS)
	box(root,Vector3(.0625,.018,-.05),Vector3(.004,.044,.11),Color("#121413"))
	glow_level(box(root,Vector3(0,.092,-.63),Vector3(.014,.020,.016),ORANGE,true),1.2)
	marker(root,"Eject",Vector3(.075,.02,-.04))
	marker(root,"Muzzle",Vector3(0,.032,-.69))
	_readout(root,hands,.125,.122)

## Heavy sidearm: a squared magnum slide that kicks back over a compact frame.
static func _pistol(root: Node3D, hands: bool) -> void:
	shell(root,Vector3(0,-.030,-.13),Vector3(.070,.055,.27),DARK)
	shell(root,Vector3(0,-.085,.012),Vector3(.062,.13,.085),DARK)
	strut(root,Vector3(0,-.058,-.11),Vector3(0,-.095,-.07),Vector2(.014,.010),DARK)
	tube(root,Vector3(0,.022,-.27),.020,.12,EDGE)
	var slide := marker(root,"Slide",Vector3(0,.026,-.12))
	shell(slide,Vector3.ZERO,Vector3(.080,.074,.30),Color("#5b605a"))
	box(slide,Vector3(0,.040,-.02),Vector3(.018,.012,.25),DARK)
	for i in 5:
		box(slide,Vector3(0,-.004,.072+i*.015),Vector3(.084,.048,.006),DARK)
	box(slide,Vector3(.034,.018,-.02),Vector3(.016,.030,.07),Color("#121413"))
	glow_level(box(slide,Vector3(0,.048,-.135),Vector3(.010,.014,.010),ORANGE,true),1.0)
	marker(root,"Eject",Vector3(.045,.05,-.12))
	marker(root,"Muzzle",Vector3(0,.022,-.33))
	if hands:
		ammo_display(slide,Vector3(0,.012,.145),Vector2(.066,.04))
	else:
		box(slide,Vector3(0,.010,.152),Vector3(.05,.018,.006),LIGHT,true)

## A recessed readout on the rear of the receiver shows rounds left in the magazine.
static func _readout(root: Node3D, hands: bool, rear: float, width: float) -> void:
	if hands:
		ammo_display(root,Vector3(0,.05,rear),Vector2(.102,.06))
	else:
		box(root,Vector3(0,.035,rear+.003),Vector3(width*.58,.024,.007),LIGHT,true)

static func ammo_display(root: Node3D, rear: Vector3, screen: Vector2) -> void:
	# A slim readout set into the top of the receiver, tilted up toward the shooter's eye.
	var mount := Node3D.new()
	mount.name = "Readout"
	mount.position = rear+Vector3(0,.03,-.025)
	mount.rotation.x = -.7
	root.add_child(mount)
	for part_mesh in [box(mount,Vector3(0,0,-.004),Vector3(screen.x+.012,screen.y+.012,.012),DARK),
			box(mount,Vector3(0,0,.0025),Vector3(screen.x,screen.y,.002),Color("#061214"))]:
		# Too thin for edge wear to read as anything but noise.
		(part_mesh.material_override as ShaderMaterial).set_shader_parameter("wear",.0)
	var counter := Label3D.new()
	counter.name = "Rounds"
	counter.text = "00"
	counter.font_size = 34
	counter.pixel_size = .00105*screen.y/.06
	counter.outline_size = 0
	counter.font = preload("res://look/ui.gd").font(true)
	# Over-bright so the digits bloom like the rest of the energy accents.
	counter.modulate = Color(.62,1.55,1.75)
	counter.position = Vector3(0,0,.004)
	mount.add_child(counter)

static func gauntlet(root: Node3D, hand: Vector3, elbow: Vector3, tint: Color) -> void:
	var axis := elbow-hand
	var length := axis.length()
	var arm := Node3D.new()
	root.add_child(arm)
	arm.position = hand
	arm.basis = Basis.looking_at(-axis.normalized(), Vector3.UP)
	arm.rotate_object_local(Vector3.RIGHT,PI/2)
	SoldierMesh.view_gauntlet(arm,length,1 if hand.x > 0 else -1,tint)

static func set_cast_mode(root: Node3D, mode: GeometryInstance3D.ShadowCastingSetting) -> void:
	for item: GeometryInstance3D in root.find_children("*","GeometryInstance3D",true,false):
		item.cast_shadow = mode
		if mode == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and item is MeshInstance3D:
			var material := item.material_override as StandardMaterial3D
			if material:
				material.disable_receive_shadows = true
			var worn := item.material_override as ShaderMaterial
			if worn and worn.shader == GUNMETAL:
				if not _unshadowed:
					_unshadowed = Shader.new()
					_unshadowed.code = GUNMETAL.code.replace("render_mode ","render_mode shadows_disabled, ")
				worn.shader = _unshadowed
