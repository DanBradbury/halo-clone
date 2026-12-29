extends RefCounted

const Moves = preload("res://player/moves.gd")
const Firearm = preload("res://player/firearm.gd")
const SoldierMesh = preload("res://player/soldier_mesh.gd")
const Look = preload("res://look/look.gd")
const GUNMETAL := preload("res://look/gunmetal.gdshader")
static var _unshadowed: Shader
const ArcSpark = preload("res://player/arc_spark.gd")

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

## An empty marker that other scripts find by name: "Muzzle" for flashes, "Eject" for spent cases,
## "Slide", "Bolt", "Pump" and "Spikes" for the parts that move when the gun fires, and "Mag" for what a
## reload handles. A "Mag" with the "loose" meta is a single round, seen only while it is in the hand.
static func marker(parent: Node3D, id: String, p: Vector3) -> Node3D:
	var node := Node3D.new()
	node.name = id
	node.position = p
	parent.add_child(node)
	return node

static func frag(parent: Node3D) -> Node3D:
	var shell := Node3D.new()
	parent.add_child(shell)
	Firearm.fit(shell,Firearm.Part.GRENADE,false)
	return shell

static func sticky(parent: Node3D) -> Node3D:
	var shell := Node3D.new()
	parent.add_child(shell)
	Firearm.fit(shell,Firearm.Part.STICKY,false)
	# The plasma inside, showing through the gaps in the casing.
	var core := SphereMesh.new()
	core.radius = .088
	core.height = .176
	core.radial_segments = 20
	core.rings = 10
	var orb := part(shell,core,Vector3.ZERO,Color("#0a3cc8"),true)
	orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Any brighter and it blooms to white instead of blue.
	var plasma: StandardMaterial3D = orb.material_override
	plasma.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	plasma.albedo_color = Color("#2a8cff")
	plasma.emission_enabled = false
	return shell

static func gun(id: String, hands := true, tint := Color("#5a5f52")) -> Node3D:
	var root := Node3D.new()
	match id:
		"sword":
			_sword(root,hands)
		"flag":
			# In the hands of others the banner itself is carried, so only the bearer needs a pole.
			if hands: _flag_pole(root)
		"repeater":
			_repeater(root,hands)
		"smg":
			_smg(root,hands)
		"crystal":
			_crystal(root,hands)
		"rocket":
			_rocket(root,hands)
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
	Firearm.fit(root,Firearm.Part.HILT,hands)
	for side: int in [-1,1]:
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

## Both the idle arc and the live tether meet the electrode tips.
static func _repeater(root: Node3D, hands: bool) -> void:
	Firearm.fit(root,Firearm.Part.REPEATER,hands)
	var cell := marker(root,"Mag",Moves.FEED.repeater)
	Firearm.fit(cell,Firearm.Part.CELL,hands)
	var reach := Firearm.FORK_ELBOW.direction_to(Firearm.FORK_TIP)
	var tip := (Firearm.FORK_TIP+reach*10)*.001
	var arc := ArcSpark.new()
	arc.name = "Arc"
	arc.setup(Vector3(-tip.x,tip.y,tip.z),tip)
	root.add_child(arc)
	marker(root,"Muzzle",Vector3(0,tip.y,tip.z))

static func _smg(root: Node3D, hands: bool) -> void:
	Firearm.fit(root,Firearm.Part.SMG,hands)
	var mag := marker(root,"Mag",Vector3(-.105,-.012,-.14))
	Firearm.fit(mag,Firearm.Part.SIDE_MAG,hands)
	var bolt := marker(root,"Bolt",Vector3(.062,.035,-.06))
	Firearm.fit(bolt,Firearm.Part.SMG_BOLT,hands)
	marker(root,"Eject",Vector3(.07,.03,-.05))
	marker(root,"Muzzle",Vector3(0,.008,-.42))
	if hands: _instrument(root,Firearm.SMG_SCREEN)

static func _crystal(root: Node3D, hands: bool) -> void:
	Firearm.fit(root,Firearm.Part.SEEKER,hands)
	var mag := marker(root,"Mag",Moves.FEED.crystal)
	Firearm.fit(mag,Firearm.Part.RACK,hands)
	# Only the ten expendable needles are scaled as rounds are spent.
	var spikes := marker(mag,"Spikes",Vector3.ZERO)
	for i in 10:
		var side := i%2*2-1
		var spike := marker(spikes,"Needle%d"%i,Vector3(side*.027,-.005,-.097+floori(i*.5)*.048))
		spike.rotation = Vector3(.85,-side*.24,0)
		Firearm.fit(spike,Firearm.Part.SHARD,hands)
	for i in 3:
		var cluster := marker(root,"Cluster%d"%i,Vector3(0,.036,.083+i*.047))
		cluster.rotation = Vector3(1.02,(i-1)*.35,0)
		cluster.scale = Vector3(1.26,1.26,.90-.13*i)
		Firearm.fit(cluster,Firearm.Part.SHARD,hands)
	marker(root,"Muzzle",Vector3(0,0,-.44))

static func _rocket(root: Node3D, hands: bool) -> void:
	Firearm.fit(root,Firearm.Part.LAUNCHER,hands)
	marker(root,"Muzzle",Vector3(0,.02,-.68))
	marker(root,"Exhaust",Vector3(0,.02,.20))
	_loose_round(root,Firearm.Part.ROCKET,Moves.FEED.rocket,hands)

static func _loose_round(root: Node3D, part_id: Firearm.Part, seat: Vector3, hands: bool) -> void:
	var loose := marker(root,"Mag",seat)
	loose.set_meta("loose",true)
	loose.visible = false
	Firearm.fit(loose,part_id,hands)

## Bullpup burst rifle: a raked receiver under a carry bridge, a magnified optic and a slotted brake.
static func _battle_rifle(root: Node3D, hands: bool) -> void:
	Firearm.fit(root,Firearm.Part.RECEIVER,hands)
	var mag := marker(root,"Mag",Vector3(0,-.108,.128))
	Firearm.fit(mag,Firearm.Part.RIFLE_MAG,hands)
	var bolt := marker(root,"Bolt",Vector3(.058,.028,-.10))
	Firearm.fit(bolt,Firearm.Part.BOLT,hands)
	marker(root,"Eject",Vector3(.075,.03,-.07))
	marker(root,"Muzzle",Vector3(0,.013,-.61))
	if hands: _instrument(root,Firearm.RIFLE_SCREEN)

static func _sniper(root: Node3D, hands: bool) -> void:
	Firearm.fit(root,Firearm.Part.SNIPER,hands)
	var mag := marker(root,"Mag",Vector3(0,-.10,-.06))
	Firearm.fit(mag,Firearm.Part.SNIPER_MAG,hands)
	var bolt := marker(root,"Bolt",Vector3(.040,.040,.045))
	Firearm.fit(bolt,Firearm.Part.SNIPER_BOLT,hands)
	marker(root,"Eject",Vector3(.06,.05,-.05))
	marker(root,"Muzzle",Vector3(0,.013,-.96))
	if hands: _instrument(root,Firearm.SNIPER_SCREEN)

static func _shotgun(root: Node3D, hands: bool) -> void:
	Firearm.fit(root,Firearm.Part.SHOTGUN,hands)
	_loose_round(root,Firearm.Part.SHELL_CASE,Moves.FEED.shotgun,hands)
	var pump := marker(root,"Pump",Vector3(0,-.046,-.40))
	Firearm.fit(pump,Firearm.Part.PUMP,hands)
	marker(root,"Eject",Vector3(.075,.02,-.04))
	marker(root,"Muzzle",Vector3(0,.032,-.69))
	if hands: _instrument(root,Firearm.SHOTGUN_SCREEN)

## Heavy sidearm: a squared magnum slide that kicks back over a compact frame.
static func _pistol(root: Node3D, hands: bool) -> void:
	Firearm.fit(root,Firearm.Part.FRAME,hands)
	var mag := marker(root,"Mag",Vector3(0,-.10,.014))
	Firearm.fit(mag,Firearm.Part.PISTOL_MAG,hands)
	var slide := marker(root,"Slide",Vector3.ZERO)
	Firearm.fit(slide,Firearm.Part.SLIDE,hands)
	marker(root,"Eject",Vector3(.045,.05,-.12))
	marker(root,"Muzzle",Vector3(0,.022,-.33))
	if hands: _instrument(slide,Firearm.PISTOL_SCREEN)

static func _instrument(parent: Node3D, screen: Dictionary) -> void:
	var mount := marker(parent,"Readout",screen.at*.001)
	mount.rotation.x = screen.tilt
	var height: float = screen.height*.001
	var counter := Label3D.new()
	counter.name = "Rounds"
	counter.text = "00"
	counter.font_size = 34
	counter.pixel_size = .00105*height/.06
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
