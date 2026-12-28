extends RefCounted

const Moves = preload("res://player/moves.gd")
const SoldierMesh = preload("res://player/soldier_mesh.gd")
const Look = preload("res://look/look.gd")
const DARK := Color("#34393d")
const PLATE := Color("#7b8486")
const EDGE := Color("#a3aaaa")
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
		lit.emission_energy_multiplier = 2.4
		mat = lit
	else:
		# Worn gunmetal; the mesh bounds tell the shader where each part's edges are.
		var worn := ShaderMaterial.new()
		worn.shader = GUNMETAL
		worn.set_shader_parameter("albedo",color)
		worn.set_shader_parameter("detail",Look.DETAIL)
		worn.set_shader_parameter("detail_normal",Look.DETAIL_NORMAL)
		# Near-black parts are polymer and rubber; everything lighter is metal.
		var polymer := color.get_luminance() < .05
		worn.set_shader_parameter("metal",.05 if polymer else .38)
		worn.set_shader_parameter("rough",.58 if polymer else .40)
		var extents := mesh.get_aabb().size*.5
		worn.set_shader_parameter("extents",extents)
		# Thin bars are all edge; keep their wear from turning the whole part bright.
		var thin := minf(extents.x,minf(extents.y,extents.z))
		worn.set_shader_parameter("wear",clampf((thin-.004)/.02,.1,1.0)*(.25 if polymer else 1.0))
		worn.set_shader_parameter("shape",1 if mesh is CylinderMesh or mesh.has_meta("tube") else 0)
		mat = worn
	item.mesh = mesh
	item.material_override = mat
	item.position = p
	parent.add_child(item)
	return item

static func box(parent: Node3D, p: Vector3, size: Vector3, tint: Color, glow := false) -> MeshInstance3D:
	return part(parent, Look.solid_box(size), p, tint, glow)

static func tube(parent: Node3D, p: Vector3, radius: float, length: float, tint: Color, glow := false) -> MeshInstance3D:
	var item := part(parent, _tube_mesh(radius,length), p, tint, glow)
	item.rotation.x = PI/2
	return item

static var _tubes := {}

## A turned cylinder along local Y with chamfered rims.
static func _tube_mesh(radius: float, length: float) -> ArrayMesh:
	var key := Vector2(radius,length)
	if _tubes.has(key): return _tubes[key]
	const SIDES := 24
	var c := minf(.005,minf(radius,length)*.3)
	var rings := [Vector2(0,-length*.5),Vector2(radius-c,-length*.5),Vector2(radius,-length*.5+c),Vector2(radius,length*.5-c),Vector2(radius-c,length*.5),Vector2(0,length*.5)]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r in rings.size()-1:
		var a: Vector2 = rings[r]
		var b: Vector2 = rings[r+1]
		var lean := Vector2(b.y-a.y,a.x-b.x).normalized()
		for i in SIDES:
			var corners := []
			for step in [i,i+1]:
				var dir := Vector3(sin(TAU*step/SIDES),0,cos(TAU*step/SIDES))
				for ring: Vector2 in [a,b]:
					corners.append([dir*ring.x+Vector3.UP*ring.y,dir*lean.x+Vector3.UP*lean.y])
			for index: int in [0,1,2,1,3,2]:
				st.set_normal(corners[index][1])
				st.add_vertex(corners[index][0])
	var mesh := st.commit()
	mesh.set_meta("tube",true)
	_tubes[key] = mesh
	return mesh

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
	# Four outlines: the end faces are drawn in slightly, leaving a chamfer around both rims.
	var c := minf(.005,minf(size.x,minf(size.y,size.z))*.2)
	var points := PackedVector3Array()
	for ring: Vector2 in [Vector2(-.5*size.z,c),Vector2(-.5*size.z+c,0),Vector2(.5*size.z-c,0),Vector2(.5*size.z,c)]:
		for corner: Vector2 in profile:
			points.append(Vector3(corner.x*(size.x-ring.y*2),corner.y*(size.y-ring.y*2),ring.x))
	var surf := SurfaceTool.new()
	surf.begin(Mesh.PRIMITIVE_TRIANGLES)
	surf.set_smooth_group(-1)
	for ring in 3:
		for i in n:
			var j := (i+1)%n
			for index in [i,i+n,j,j,i+n,j+n]:
				surf.add_vertex(points[index+ring*n])
	for i in range(1,n-1):
		for index in [0,i,i+1,n*3,n*3+i+1,n*3+i]:
			surf.add_vertex(points[index])
	surf.generate_normals()
	return part(parent,surf.commit(),p,tint,glow)

## A bar running from a to b.
static func strut(parent: Node3D, a: Vector3, b: Vector3, thickness: Vector2, tint: Color, glow := false) -> MeshInstance3D:
	var item := box(parent,(a+b)*.5,Vector3(thickness.x,thickness.y,a.distance_to(b)),tint,glow)
	item.basis = Basis.looking_at(b-a,Vector3.UP)
	return item

## An empty marker that other scripts find by name: "Muzzle" for flashes, "Eject" for spent cases,
## "Slide", "Bolt", "Pump" and "Spikes" for the parts that move when the gun fires, and "Mag" for what a
## reload handles. A "Mag" with the "loose" meta is a single round, seen only while it is in the hand.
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
			_sword(root,hands)
		"flag":
			# In the hands of others the banner itself is carried, so only the bearer needs a pole.
			if hands: _flag_pole(root)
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
		var support := Node3D.new()
		support.name = "SupportHand"
		root.add_child(support)
		support.visible = id not in ["sword","pistol","flag"]
		if id == "flag":
			gauntlet(root, Vector3(.035,-.087,.065), Vector3(.18,-.22,.37), tint)
			gauntlet(support, Vector3(-.068,-.065,-.235), Vector3(-.27,-.24,.15), tint)
		else:
			gauntlet(root, Moves.TRIGGER[id], Vector3(.18,-.24,.40), tint, id)
			gauntlet(support, Moves.SUPPORT[id], Vector3(-.31,-.26,.13), tint, id)
	return root

## The standard as its bearer sees it: the pole leans up and out of the view.
static func _flag_pole(root: Node3D) -> void:
	var pole := Node3D.new()
	pole.name = "Pole"
	pole.position = Vector3(.012,-.074,.070)
	pole.rotation = Vector3(-.42,0,-.34)
	root.add_child(pole)
	box(pole,Vector3(0,.62,0),Vector3(.034,1.76,.034),Color("#3b3630"))
	for at: float in [-.20,.16,.30]: box(pole,Vector3(0,at,0),Vector3(.046,.03,.046),Color("#c9b580"))

static func flag_cloth(root: Node3D, dye: Color) -> void:
	var pole := root.get_node("Pole")
	box(pole,Vector3(0,.23,0),Vector3(.042,.07,.042),dye)
	box(pole,Vector3(.0,1.42,0),Vector3(.66,.034,.034),Color("#c9b580"))
	box(pole,Vector3(0,1.10,-.03),Vector3(.60,.60,.008),dye)

## Plasma sword: a guarded hilt and two blades that sweep apart and back toward each other.
static func _sword(root: Node3D, hands: bool) -> void:
	tube(root,Vector3(0,-.03,.02),.026,.20,DARK)
	for i in 5:
		tube(root,Vector3(0,-.03,-.045+i*.034),.030,.012,PLATE)
	tube(root,Vector3(0,-.03,.128),.034,.022,EDGE)
	extrude(root,Vector3(0,-.018,-.105),Vector3(.20,.075,.075),HEX_PROFILE,PLATE)
	extrude(root,Vector3(0,-.018,-.135),Vector3(.13,.085,.05),HEX_PROFILE,DARK)
	for side: int in [-1,1]:
		strut(root,Vector3(side*.085,-.018,-.10),Vector3(side*.125,-.012,-.17),Vector2(.026,.05),EDGE)
		glow_level(box(root,Vector3(side*.055,.0225,-.105),Vector3(.045,.004,.02),LIGHT,true),1.6)
		var blade := MeshInstance3D.new()
		blade.mesh = _blade_mesh(side)
		var plasma := ShaderMaterial.new()
		plasma.shader = preload("res://player/blade.gdshader")
		plasma.set_shader_parameter("detail",Look.DETAIL)
		blade.material_override = plasma
		blade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(blade)
	# The world sword already lights the player and the arena.
	if hands: return
	var lamp := OmniLight3D.new()
	lamp.light_color = Color("#7fdcff")
	lamp.light_energy = 1.4
	lamp.omni_range = 2.6
	lamp.position = Vector3(0,.05,-.5)
	root.add_child(lamp)

static func _blade_mesh(side: int) -> ArrayMesh:
	const STEPS := 18
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows: Array = []
	for i in STEPS+1:
		var t := float(i)/STEPS
		var z := lerpf(-.15,-.98,t)
		var middle := .072+.062*sin(PI*pow(t,.75))-.045*t
		var half := .046*sin(PI*pow(lerpf(.16,1.0,t),.62))+.002
		var thick := half*.30
		rows.append([Vector3(side*(middle+half),0,z),Vector3(side*middle,thick,z),Vector3(side*(middle-half),0,z),Vector3(side*middle,-thick,z),t])
	for i in STEPS:
		for edge in 4:
			var next := (edge+1)%4
			var across := [0.0,.5,1.0,.5]
			for pick: Vector2i in [Vector2i(0,edge),Vector2i(1,edge),Vector2i(0,next),Vector2i(0,next),Vector2i(1,edge),Vector2i(1,next)]:
				var row: Array = rows[i+pick.x]
				st.set_uv(Vector2(across[pick.y],row[4]))
				st.add_vertex(row[pick.y])
	st.generate_normals()
	return st.commit()

## Lightning gun: a ridged keel ending in a capacitor cell, with two splayed prongs at the muzzle.
## The prong tips centre on the tether's MUZZLE point.
static func _repeater(root: Node3D) -> void:
	var alloy := Color("#6d7a80")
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
	var alloy := Color("#757c78")
	shell(root,Vector3(0,0,-.1),Vector3(.11,.12,.3),alloy)
	shell(root,Vector3(0,-.078,.012),Vector3(.075,.17,.093),DARK)
	tube(root,Vector3(0,.008,-.30),.031,.17,DARK)
	tube(root,Vector3(0,.008,-.39),.024,.04,EDGE)
	# Drop the handguard below the side magazine so the thumb clears its underside.
	shell(root,Vector3(0,-.073,-.179),Vector3(.096,.044,.139),RUBBER)
	var mag := marker(root,"Mag",Vector3(-.105,-.012,-.14))
	shell(mag,Vector3.ZERO,Vector3(.11,.05,.065),DARK)
	box(mag,Vector3(-.058,0,0),Vector3(.012,.06,.072),PLATE)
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
	var alloy := Color("#5f5b72")
	extrude(root,Vector3(0,.0,-.1),Vector3(.13,.12,.4),HEX_PROFILE,alloy)
	shell(root,Vector3(0,-.078,.012),Vector3(.075,.17,.093),DARK)
	shell(root,Vector3(0,-.061,-.21),Vector3(.094,.036,.148),DARK)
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
	var olive := Color("#6f7a52")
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
	var loose := marker(root,"Mag",Vector3(-.078,.02,.22))
	loose.set_meta("loose",true)
	loose.visible = false
	tube(loose,Vector3(0,0,.05),.044,.20,DARK)
	tube(loose,Vector3(0,0,-.06),.050,.05,SHELL_RED)

## Bullpup burst rifle: a raked receiver under a carry bridge, a magnified optic and a slotted brake.
static func _battle_rifle(root: Node3D, hands: bool) -> void:
	var paint := Color("#8a9395")
	# Receiver: a tall spine over a wider lower shell, split by a dark channel down each flank.
	extrude(root,Vector3(0,.018,-.11),Vector3(.094,.088,.50),KEEL_PROFILE,paint)
	shell(root,Vector3(0,-.028,-.09),Vector3(.122,.066,.46),PLATE)
	box(root,Vector3(0,.004,-.10),Vector3(.112,.012,.44),DARK)
	# Bullpup rear: magazine, stock and butt pad.
	shell(root,Vector3(0,-.020,.150),Vector3(.112,.112,.16),PLATE)
	for i in 4:
		box(root,Vector3(0,-.022,.112+i*.026),Vector3(.118,.066,.008),DARK)
	var mag := marker(root,"Mag",Vector3(0,-.108,.128))
	box(mag,Vector3.ZERO,Vector3(.056,.11,.074),DARK)
	box(mag,Vector3(0,-.052,0),Vector3(.062,.014,.080),EDGE)
	shell(root,Vector3(0,-.022,.238),Vector3(.108,.128,.026),RUBBER)
	# Grip, trigger and guard.
	var grip := shell(root,Vector3(0,-.108,-.012),Vector3(.048,.115,.062),RUBBER)
	grip.rotation.x = .22
	strut(root,Vector3(0,-.060,-.105),Vector3(0,-.108,-.088),Vector2(.014,.008),DARK)
	strut(root,Vector3(0,-.108,-.090),Vector3(0,-.112,-.036),Vector2(.014,.008),DARK)
	strut(root,Vector3(0,-.062,-.062),Vector3(0,-.088,-.070),Vector2(.008,.008),EDGE)
	# Handguard with angled vents.
	shell(root,Vector3(0,-.030,-.375),Vector3(.092,.078,.16),DARK)
	for side: int in [-1,1]:
		for i in 5:
			var vent := box(root,Vector3(side*.046,-.026,-.318-i*.027),Vector3(.008,.040,.010),paint)
			vent.rotation.x = .5
			var rib := box(root,Vector3(side*.0605,-.030,-.245+i*.030),Vector3(.006,.034,.011),DARK)
			rib.rotation.x = .5
		box(root,Vector3(side*.0615,-.028,.03),Vector3(.005,.030,.10),paint)
		tube(root,Vector3(side*.0625,-.030,-.055),.010,.004,EDGE).rotation = Vector3(0,0,PI*.5)
		strut(root,Vector3(side*.030,.060,-.25),Vector3(side*.022,.092,-.19),Vector2(.014,.020),PLATE)
		strut(root,Vector3(side*.030,.056,.055),Vector3(side*.022,.092,.01),Vector2(.014,.020),PLATE)
	# Barrel and brake.
	tube(root,Vector3(0,.013,-.46),.021,.15,EDGE)
	tube(root,Vector3(0,.013,-.545),.026,.115,DARK)
	for i in 3:
		tube(root,Vector3(0,.013,-.505-i*.034),.033,.018,PLATE)
	box(root,Vector3(0,.052,-.40),Vector3(.014,.034,.018),DARK)
	# Carry bridge and optic.
	box(root,Vector3(0,.092,-.09),Vector3(.040,.016,.26),PLATE)
	for i in 7:
		box(root,Vector3(0,.102,-.195+i*.035),Vector3(.034,.008,.016),DARK)
	tube(root,Vector3(0,.138,-.095),.031,.21,DARK)
	tube(root,Vector3(0,.138,-.205),.043,.060,PLATE)
	tube(root,Vector3(0,.138,.004),.038,.036,PLATE)
	tube(root,Vector3(0,.138,-.236),.036,.004,Color("#2b5b86"))
	_lens(root,Vector3(0,.138,.0235),.031)
	tube(root,Vector3(.040,.138,-.095),.014,.022,EDGE).rotation = Vector3(0,0,PI*.5)
	tube(root,Vector3(0,.176,-.095),.014,.022,EDGE).rotation = Vector3.ZERO
	for z: float in [-.150,-.040]:
		tube(root,Vector3(0,.138,z),.0345,.016,EDGE)
	var bolt := marker(root,"Bolt",Vector3(.058,.028,-.10))
	box(bolt,Vector3.ZERO,Vector3(.018,.018,.050),EDGE)
	marker(root,"Eject",Vector3(.075,.03,-.07))
	marker(root,"Muzzle",Vector3(0,.013,-.61))
	_readout(root,hands,.125,.142)

## Coated glass at the shooter's end of a scope: dark, with a cool reflection.
static func _lens(root: Node3D, at: Vector3, radius: float) -> void:
	var glass := tube(root,at,radius,.004,DARK)
	var coated := StandardMaterial3D.new()
	coated.albedo_color = Color("#0a1c26")
	coated.metallic = .7
	coated.roughness = .08
	coated.emission_enabled = true
	coated.emission = Color("#0d4f63")
	coated.emission_energy_multiplier = .5
	glass.material_override = coated

## Bolt-action anti-materiel rifle: long fluted barrel, slab brake and a tall optic.
static func _sniper(root: Node3D, hands: bool) -> void:
	var paint := Color("#727d62")
	extrude(root,Vector3(0,0,-.12),Vector3(.112,.125,.49),HEX_PROFILE,paint)
	# A raked pistol grip behind the magazine and a guard around the trigger.
	strut(root,Vector3(0,-.045,.053),Vector3(0,-.175,.078),Vector2(.036,.047),RUBBER)
	box(root,Vector3(0,-.108,.020),Vector3(.016,.010,.055),DARK)
	box(root,Vector3(0,-.082,-.003),Vector3(.016,.052,.010),DARK)
	box(root,Vector3(0,-.076,.023),Vector3(.010,.033,.009),EDGE)
	# Skeleton stock: two struts to a tall butt plate, with a cheek riser.
	strut(root,Vector3(0,.035,.12),Vector3(0,.03,.33),Vector2(.03,.03),DARK)
	strut(root,Vector3(0,-.05,.1),Vector3(0,-.09,.33),Vector2(.03,.035),DARK)
	box(root,Vector3(0,-.03,.34),Vector3(.055,.17,.03),RUBBER)
	box(root,Vector3(0,.052,.24),Vector3(.040,.022,.12),PLATE)
	shell(root,Vector3(0,-.062,-.26),Vector3(.1,.07,.19),DARK)
	# Ribbed handguard under the barrel.
	for i in 6:
		shell(root,Vector3(0,-.063,-.19-i*.028),Vector3(.108,.073,.013),RUBBER)
	var mag := marker(root,"Mag",Vector3(0,-.10,-.06))
	box(mag,Vector3.ZERO,Vector3(.05,.09,.10),DARK)
	box(mag,Vector3(0,-.046,0),Vector3(.056,.012,.106),EDGE)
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
	_lens(root,Vector3(0,.14,.0915),.036)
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
	var bronze := Color("#7a4d2a")
	shell(root,Vector3(0,-.005,-.03),Vector3(.122,.135,.31),Color("#6c7275"))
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
	var loose := marker(root,"Mag",Vector3(0,-.075,-.06))
	loose.set_meta("loose",true)
	loose.visible = false
	tube(loose,Vector3(0,0,-.010),.0165,.050,SHELL_RED)
	tube(loose,Vector3(0,0,.022),.0172,.016,BRASS)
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
	var mag := marker(root,"Mag",Vector3(0,-.10,.014))
	box(mag,Vector3.ZERO,Vector3(.040,.10,.056),EDGE)
	box(mag,Vector3(0,-.054,0),Vector3(.066,.014,.088),PLATE)
	tube(root,Vector3(0,.022,-.27),.020,.12,EDGE)
	var slide := marker(root,"Slide",Vector3(0,.026,-.12))
	shell(slide,Vector3.ZERO,Vector3(.080,.074,.30),Color("#949b9a"))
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
		(part_mesh.material_override as ShaderMaterial).set_shader_parameter("metal",.0)
		(part_mesh.material_override as ShaderMaterial).set_shader_parameter("rough",.85)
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

static func gauntlet(root: Node3D, hand: Vector3, elbow: Vector3, tint: Color, weapon := "") -> void:
	var axis := elbow-hand
	var length := axis.length()
	var arm := Node3D.new()
	root.add_child(arm)
	arm.position = hand
	arm.basis = Basis.looking_at(-axis.normalized(), Vector3.UP)
	arm.rotate_object_local(Vector3.RIGHT,PI/2)
	SoldierMesh.view_gauntlet(arm,length,1 if hand.x > 0 else -1,tint,weapon)

static func set_cast_mode(root: Node3D, mode: GeometryInstance3D.ShadowCastingSetting) -> void:
	for item: GeometryInstance3D in root.find_children("*","GeometryInstance3D",true,false):
		item.cast_shadow = mode
		if mode == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF: item.layers = Look.VIEW_LAYER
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
