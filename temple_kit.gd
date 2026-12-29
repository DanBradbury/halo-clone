extends "res://arena.gd"
## Shared by the large maps: building blocks, lifts, gates, bot links, spawn choice and objective homes.
## Everything is placed in local coordinates; `_quarter` turns them, so a map can build one side and repeat it.

const Lift = preload("res://look/lift.gd")
const ManCannon = preload("res://look/man_cannon.gd")
const Pilot = preload("res://player.gd")
const Sound = preload("res://player/sound.gd")
const T := .8
## Height of the first upper floor, and the lift speed that carries a player up to it.
const L1 := 6.0
const CLIMB := 15.0

var spawns: Array[Transform3D] = []
var gates: Array[Vector3] = []
var lifts: Array[Vector3] = []
var jets: Array[Dictionary] = []
## Man cannons: where each stands, where it lands people, how long that takes and the launch velocity.
var cannons: Array[Dictionary] = []
var patrol_points: Array[Vector3] = []
var travel_links: Array[Dictionary] = []
var link_nodes: Array[NavigationLink3D] = []
var gate_sound: AudioStreamWAV
var transit_locks := {}
## Where the flags stand (red, blue) and where the skull waits.
var flag_homes: Array[Vector3] = []
var skull_home := Vector3.ZERO
var skull_place := "Back at the center"
## Set for Capture the Flag: each team then always returns on its own side.
var bases_held := false
var nav_map: RID
var old_nav_merge_scale := 1.0
var old_nav_cell := Vector2.ZERO
# These maps are large; a slightly coarser grid keeps hosting them quick.
var nav_cell := .1875
var _quarter := 0
var _unboxed := {}

func _ready() -> void:
	_tune_navigation()
	_build()

func _build() -> void:
	pass

func _tune_navigation() -> void:
	nav_map = get_world_3d().navigation_map
	old_nav_merge_scale = NavigationServer3D.map_get_merge_rasterizer_cell_scale(nav_map)
	# Keep close edges distinct when stitching the enlarged navigation mesh.
	NavigationServer3D.map_set_merge_rasterizer_cell_scale(nav_map,.1)
	old_nav_cell = Vector2(NavigationServer3D.map_get_cell_size(nav_map),NavigationServer3D.map_get_cell_height(nav_map))
	NavigationServer3D.map_set_cell_size(nav_map,nav_cell)
	NavigationServer3D.map_set_cell_height(nav_map,.125)

func turn(p: Vector3, q: int) -> Vector3:
	return p.rotated(Vector3.UP,q*PI/2)

func _turned(rotation_rads: Vector3) -> Vector3:
	return (Basis(Vector3.UP,_quarter*PI/2)*Basis.from_euler(rotation_rads)).get_euler() if _quarter else rotation_rads

func _box(center: Vector3, size: Vector3, surface: String, solid := false, rotation_rads := Vector3.ZERO) -> void:
	super(turn(center,_quarter),size,surface,solid,_turned(rotation_rads))

func _label(caption: String, pos: Vector3, yaw: float, scale_per_pixel: float, tint: Color) -> void:
	super(caption,turn(pos,_quarter),yaw+_quarter*PI/2,scale_per_pixel,tint)

## Batched boxes get the face-aware surface shader; free-standing meshes need the unboxed variant.
func _solid_material(surface: String) -> Material:
	var mat: Material = _materials[surface]
	if mat is ShaderMaterial and mat.shader == Look.SURFACE:
		if not _unboxed.has(surface):
			_unboxed[surface] = Look.unboxed(mat)
		return _unboxed[surface]
	return mat

## Round forms become chamfered prisms; flat sides sit on the original radius so footing is unchanged.
func _cylinder(pos: Vector3, radius: float, h: float, surface: String, solid: bool) -> void:
	pos = turn(pos,_quarter)
	var sides := 12 if radius >= 4.0 else 8
	var key := [snappedf(radius,.001),snappedf(h,.001),surface]
	if not _rounds.has(key): _rounds[key] = []
	_rounds[key].append(Transform3D(Basis(Vector3.UP,_quarter*PI/2),pos))
	if solid:
		var col := CollisionShape3D.new()
		col.shape = Look.prism_shape(radius,h,sides)
		col.position = pos
		col.rotation.y = _quarter*PI/2
		_static_body.add_child(col)

## Pieces of the same shape and surface are drawn together: far cheaper than one by one.
var _rounds := {}

func _flush_geometry() -> void:
	super()
	for key: Array in _rounds:
		var sides := 12 if key[0] >= 4.0 else 8
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.mesh = Look.prism_mesh(key[0],key[1],sides,.08 if key[0] >= 1.0 else .02)
		many.instance_count = _rounds[key].size()
		for i in many.instance_count: many.set_instance_transform(i,_rounds[key][i])
		var node := MultiMeshInstance3D.new()
		node.multimesh = many
		node.material_override = _solid_material(key[2])
		# Inlays and thin discs have no shadow worth drawing.
		if key[1] < .15: node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
	_rounds.clear()

func _light(at: Vector3, tint: Color, reach: float, energy: float) -> void:
	var lamp := OmniLight3D.new()
	lamp.position = turn(at,_quarter)
	lamp.light_color = tint
	lamp.light_energy = energy
	lamp.omni_attenuation = 1.3
	lamp.omni_range = reach
	add_child(lamp)

# ---- Building blocks -------------------------------------------------------

## A floor slab given by its edges and walking height, with a bronze lip.
func _slab(x0: float, x1: float, z0: float, z1: float, top: float, surface: String, thick := .5) -> void:
	_box(Vector3((x0+x1)*.5,top-thick*.5,(z0+z1)*.5),Vector3(x1-x0,thick,z1-z0),surface,true)

## A wall along X ("x") or Z ("z") centred on `at`. Holes are [from, to, bottom, top, theme]; each gets a frame.
func _wall(axis: String, at: float, from: float, to: float, y0: float, y1: float, surface: String, holes := []) -> void:
	var cursor := from
	for hole: Array in holes:
		_panel(axis,at,cursor,hole[0],y0,y1,surface)
		_panel(axis,at,hole[0],hole[1],y0,hole[2],surface)
		_panel(axis,at,hole[0],hole[1],hole[3],y1,surface)
		_frame(axis,at,hole)
		cursor = hole[1]
	_panel(axis,at,cursor,to,y0,y1,surface)

func _panel(axis: String, at: float, a: float, b: float, y0: float, y1: float, surface: String, thick := T) -> void:
	if b-a < .02 or y1-y0 < .02: return
	_place(axis,at,(a+b)*.5,(y0+y1)*.5,Vector3(b-a,y1-y0,thick),surface,true)

## `size` is given as length along the wall, height, thickness through it.
func _place(axis: String, at: float, along: float, y: float, size: Vector3, surface: String, solid := false, roll := 0.0) -> void:
	if axis == "x": _box(Vector3(along,y,at),size,surface,solid,Vector3(0,0,roll))
	else: _box(Vector3(at,y,along),size,surface,solid,Vector3(0,-PI/2,roll))

## Jambs, a lintel, angled shoulders and a light line. Trim only: the clear opening is exactly the hole.
func _frame(axis: String, at: float, hole: Array) -> void:
	var a: float = hole[0]
	var b: float = hole[1]
	var low: float = hole[2]
	var high: float = hole[3]
	var glow: String = hole[4] if hole.size() > 4 else "gate"
	var door: bool = high-low > 2.6
	# Trim grows with the opening, so a great door reads as one.
	var bulk := clampf((high-low)/4.4,.8,1.25)*.5
	for s: int in [-1,1]:
		var edge := a if s < 0 else b
		# Set the jamb just inside the wall. The thin lining below covers the reveal.
		_place(axis,at,edge+s*(bulk*.5+.02),(low+high)*.5,Vector3(bulk,high-low+.3,T+.30),"monolith")
		_place(axis,at,edge+s*.01,(low+high)*.5,Vector3(.05,high-low,T+.02),"monolith")
		for f: int in [-1,1]: _place(axis,at+f*(T*.5+.13),edge+s*.07,(low+high)*.5,Vector3(.07,high-low,.07),"bronze")
		_place(axis,at,edge-s*bulk*.5,high-bulk*.38,Vector3(bulk*1.7,bulk*.44,T+.16),"monolith",false,s*PI/4)
	_place(axis,at,(a+b)*.5,high+bulk*.46,Vector3(b-a+bulk*2,bulk,T+.34),"monolith")
	for f: int in [-1,1]: _place(axis,at+f*(T*.5+.18),(a+b)*.5,high+bulk*.40,Vector3((b-a)*.62,.06,.03),glow)
	_place(axis,at,(a+b)*.5,high-.02,Vector3((b-a)*.40,.03,.12),glow)
	if not door or low > .5: _place(axis,at,(a+b)*.5,low-.045,Vector3(b-a+.7,.12,T+.30),"monolith")

func _pier(x: float, z: float, y0: float, y1: float, width: float, surface: String, depth := 0.0) -> void:
	var d := depth if depth > 0 else width
	_box(Vector3(x,(y0+y1)*.5,z),Vector3(width,y1-y0,d),surface,true)
	for end: Array in [[y0+.16,.32],[y1-.16,.32]]: _box(Vector3(x,end[0],z),Vector3(width+.16,end[1],d+.16),"monolith")
	_box(Vector3(x,y1-.42,z),Vector3(width+.07,.09,d+.07),"bronze")

## Low cover: chest-high, with a dark plinth and cap.
func _cover(x: float, z: float, y: float, size: Vector3, surface: String, yaw := 0.0) -> void:
	_box(Vector3(x,y+size.y*.5,z),size,surface,true,Vector3(0,yaw,0))
	_box(Vector3(x,y+.10,z),Vector3(size.x+.08,.2,size.z+.08),"monolith",false,Vector3(0,yaw,0))
	_box(Vector3(x,y+size.y-.05,z),Vector3(size.x+.05,.11,size.z+.05),"monolith",false,Vector3(0,yaw,0))
	_box(Vector3(x,y+size.y-.17,z),Vector3(size.x+.02,.05,size.z+.02),"bronze",false,Vector3(0,yaw,0))

func _rail(axis: String, at: float, a: float, b: float, y: float) -> void:
	_panel(axis,at,a,b,y,y+.90,"stone",.26)
	_place(axis,at,(a+b)*.5,y+.92,Vector3(b-a+.08,.09,.36),"monolith")
	_place(axis,at,(a+b)*.5,y+.80,Vector3(b-a+.02,.05,.29),"bronze")

## A straight incline whose surface meets both floors exactly.
func _incline(foot: Vector3, lip: Vector3, width: float, surface: String, thick := .3) -> void:
	var rise := lip-foot
	var side := rise.cross(Vector3.UP).normalized()
	var along := rise.normalized()
	var frame := Basis(side,side.cross(along),-along)
	var mid := (foot+lip)*.5-frame.y*thick*.5
	_box(mid,Vector3(width,thick,rise.length()),surface,true,frame.get_euler())
	for s: int in [-1,1]:
		_box(mid+side*s*(width*.5-.09)+frame.y*(thick*.5+.004),Vector3(.13,.016,rise.length()),"bronze",false,frame.get_euler())
	for i in int(rise.length()/1.1):
		var at := foot.lerp(lip,(i+.6)*1.1/rise.length())
		_box(at+frame.y*.004,Vector3(width-.5,.014,.07),"monolith",false,frame.get_euler())

## Pilasters, a skirting course and a cornice along one face of a long wall. `face` is which side they stand on.
func _dress(axis: String, at: float, a: float, b: float, y0: float, y1: float, face: int, gaps := []) -> void:
	var plane := at+face*(T*.5)
	_place(axis,plane,(a+b)*.5,y1-.22,Vector3(b-a,.42,.34),"monolith")
	_place(axis,plane,(a+b)*.5,y1-.52,Vector3(b-a,.09,.24),"bronze")
	var steps := maxi(1,roundi((b-a)/4.8))
	for i in steps+1:
		var along := lerpf(a+.2,b-.2,float(i)/steps)
		var blocked := false
		for gap: Array in gaps:
			if along > gap[0]-.7 and along < gap[1]+.7: blocked = true
		if blocked: continue
		_place(axis,plane,along,(y0+y1)*.5,Vector3(.72,y1-y0,.24),"monolith")
		_place(axis,plane,along,y0+.35,Vector3(.92,.7,.34),"monolith")
		_place(axis,plane+face*.13,along,(y0+y1)*.5+.2,Vector3(.14,(y1-y0)*.55,.04),"bronze")

## Creeper hanging from an edge. Kept above head height so it never hides a player.

## Creeper hanging from an edge. Kept above head height so it never hides a player.
var _creepers := [[],[]]

func _creep(axis: String, at: float, a: float, b: float, y: float, face: int, drop := .9, density := .7) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([axis,at,a,b,y,face])
	var along := a+.3
	while along < b:
		if rng.randf() < density:
			var length := drop*rng.randf_range(.55,1.15)
			var width := rng.randf_range(1.0,2.0)
			var yaw := (0.0 if face > 0 else PI) if axis == "x" else (PI/2 if face > 0 else -PI/2)
			var pos := Vector3(along,y,at+face*.04) if axis == "x" else Vector3(at+face*.04,y,along)
			_creepers[rng.randi()%2].append(Transform3D(Basis(Vector3.UP,yaw+_quarter*PI/2)*Basis.from_scale(Vector3(width,length,1)),turn(pos,_quarter)))
		along += rng.randf_range(.7,1.3)

## A free-standing pillar with a walkable top at the height of the upper floor.
func _stone(x: float, z: float, width: float, surface: String) -> void:
	_pier(x,z,0,L1,width,"monolith")
	_box(Vector3(x,L1-.05,z),Vector3(width-.5,.12,width-.5),surface)

var _fences: StaticBody3D

func _fence(center: Vector3, size: Vector3) -> void:
	if not _fences:
		_fences = StaticBody3D.new()
		_fences.name = "Bounds"
		_fences.collision_layer = 4
		_fences.collision_mask = 0
		add_child(_fences)
	var shape := BoxShape3D.new()
	shape.size = size
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.position = turn(center,_quarter)
	collider.rotation.y = _quarter*PI/2
	_fences.add_child(collider)

## A lift: it throws whoever steps on it one floor up and toward `heading`.
func _jet(at: Vector3, heading: Vector3, glow: Color) -> void:
	var pad := turn(at,_quarter)
	var direction := turn(heading,_quarter)
	var turbine: Lift
	if DisplayServer.get_name() != "headless":
		turbine = Lift.new(pad,direction,glow)
		add_child(turbine)
	jets.append({"at": pad, "heading": direction, "turbine": turbine})
	lifts.append(pad)

## A man cannon: it throws whoever steps on it along a fixed arc that comes down on `landing` after `seconds`.
## The housing is up to the map. The path between the two has to be clear.
func _cannon(at: Vector3, landing: Vector3, seconds: float, tint: Color) -> void:
	var pad := turn(at,_quarter)
	var goal := turn(landing,_quarter)
	var launch := lob(goal-pad,seconds,Pilot.GRAVITY)
	var light: ManCannon
	if DisplayServer.get_name() != "headless":
		light = ManCannon.new(pad,launch,Pilot.GRAVITY,tint)
		add_child(light)
		Look.glow_pool(self,goal+Vector3.UP*.06,1.5,tint,.4,1.0)
	cannons.append({"at": pad, "to": goal, "seconds": seconds, "launch": launch, "light": light})
	_link("cannon",at,landing,false)
	# Bots compare routes by length, so the flight counts as the distance they would run in that time.
	travel_links[-1].seconds = seconds
	link_nodes[-1].travel_cost = Pilot.RUN*seconds/pad.distance_to(goal)

## The velocity that covers `way` in `seconds`. Speeds change before each step, which adds half a step of gravity.
static func lob(way: Vector3, seconds: float, gravity: float) -> Vector3:
	return way/seconds+Vector3.UP*gravity*(seconds+1.0/Engine.physics_ticks_per_second)*.5

# ---- Items and bot links ---------------------------------------------------

## How long an item takes to return where it stands in for a weapon.
const PAD_SECONDS := 20

## Items of one kind are numbered in the order they are placed.
func _arms(items: Array) -> void:
	for item: Array in items:
		var kind: String = item[0]
		var seconds: int = item[2]
		if not pads.is_empty() and kind not in ["camo","frags","stickies"]:
			kind = pads
			seconds = PAD_SECONDS
		var at: Vector3 = item[1]
		var number := 0
		while pickup_nodes.has("%s_%d" % [kind,number]): number += 1
		_stock("%s_%d" % [kind,number],kind,at+Vector3.UP*(.68 if kind != "sword" else .95),at.y,seconds)

func _stock(key: String, kind: String, at: Vector3, floor_y: float, seconds: int) -> void:
	if bare and kind != "camo": return
	var anchor := Node3D.new()
	anchor.name = key
	anchor.position = turn(at,_quarter)
	anchor.set_meta("weapon",kind)
	anchor.set_meta("respawn",seconds)
	add_child(anchor)
	pickup_nodes[key] = anchor
	var display := Node3D.new()
	display.name = "Display"
	anchor.add_child(display)
	if kind == "camo":
		for axis in [0,1]:
			var ring := TorusMesh.new()
			ring.inner_radius = .24
			ring.outer_radius = .29
			Models.part(display,ring,Vector3.ZERO,Look.ENERGY,true).rotation.x = axis*PI/2
	elif kind in ["frags","stickies"]:
		_grenade_pair(display,kind == "stickies")
	else:
		var gun := Models.gun(kind,false)
		gun.rotation.z = -.14
		gun.scale *= 1.45
		display.add_child(gun)
	# A gun is many small parts. Skip their shadows, and skip them entirely once they are a few pixels tall.
	for part: MeshInstance3D in display.find_children("*","MeshInstance3D",true,false):
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.visibility_range_end = 55.0
	_cylinder(Vector3(at.x,floor_y+.025,at.z),.42,.045,"bronze",false)

func _glow_items() -> void:
	for key: String in pickup_nodes:
		var anchor: Node3D = pickup_nodes[key]
		var kind: String = anchor.get_meta("weapon")
		var heavy := kind in ["sniper","rocket","sword","camo"]
		var ground := anchor.position-Vector3.UP*(.95 if kind == "sword" else .68)
		Look.glow_pool(self,ground+Vector3.UP*.06,1.15 if heavy else .85,Look.ENERGY,.34 if heavy else .18,1.0)
		if heavy: Look.beam(anchor,Vector3.DOWN*.60,.50,2.4,Look.ENERGY,.14)

func _link(kind: String, a: Vector3, b: Vector3, both: bool) -> void:
	var link := NavigationLink3D.new()
	link.start_position = turn(a,_quarter)
	link.end_position = turn(b,_quarter)
	link.bidirectional = both
	link.navigation_layers = 2 if kind == "gate" else 1
	link.travel_cost = .08 if kind == "gate" else 1
	add_child(link)
	link_nodes.append(link)
	travel_links.append({"from":link.start_position,"to":link.end_position,"kind":kind})
	if both:
		travel_links.append({"from":link.end_position,"to":link.start_position,"kind":kind})

# ---- Lifts and gates -------------------------------------------------------

const GATE_REACH := 1.25
const CANNON_REACH := .95

func transit_tick(players: Array, now: int) -> void:
	for p in players:
		if not cannons.is_empty(): _cannon_grenades(p)
		if not p.alive or now < transit_locks.get(p.peer_id,0): continue
		for index in jets.size():
			var jet := jets[index]
			var pad: Vector3 = jet.at
			if Vector2(p.position.x-pad.x,p.position.z-pad.z).length() > .70 or absf(p.position.y-pad.y) > .26 or p.velocity.y > .1: continue
			transit_locks[p.peer_id] = now+1500
			p.launch_jet.rpc(pad+Vector3.UP*.04,jet.heading,p.travel_revision+1,CLIMB)
			lift_cue.rpc(index,p.peer_id)
			break
		for index in cannons.size():
			var cannon := cannons[index]
			var off: Vector3 = p.position-cannon.at
			if Vector2(off.x,off.z).length() > CANNON_REACH or off.y < -.3 or off.y > .9: continue
			transit_locks[p.peer_id] = now+1500
			p.launch_cannon.rpc(cannon.at+Vector3.UP*.04,cannon.launch,p.travel_revision+1)
			cannon_cue.rpc(index,p.peer_id)
			break
		for q in gates.size():
			var gate := gates[q]
			if absf(p.position.y-gate.y) > .58 or Vector2(p.position.x-gate.x,p.position.z-gate.z).length() > GATE_REACH: continue
			# Each gate leads to the one straight across the map.
			var dest := gates[(q+gates.size()/2)%gates.size()]
			var facing := -(dest*Vector3(1,0,1)).normalized()
			var exit_pos := dest+facing*1.9+Vector3.UP*.05
			for other in players:
				if other == p or not other.alive: continue
				var offset: Vector3 = other.position-exit_pos
				if Vector2(offset.x,offset.z).length() < .75 and offset.y < p.capsule.height and offset.y > -other.capsule.height:
					other.hurt(1000,p.peer_id,"gate",gate)
			p.gate_warp.rpc(exit_pos,atan2(-facing.x,-facing.z),p.travel_revision+1)
			gate_cue.rpc(gate,dest)
			transit_locks[p.peer_id] = now+1000
			break

## A grenade thrown into a cannon goes the way a player would, and lands with some of its fuse left.
func _cannon_grenades(p) -> void:
	for frag in p.active_grenades.values():
		if frag.riding or frag.resting or frag.ferried: continue
		for index in cannons.size():
			var cannon := cannons[index]
			var off: Vector3 = frag.global_position-cannon.at
			if Vector2(off.x,off.z).length() > CANNON_REACH or off.y < -.3 or off.y > 1.4: continue
			# Grenades are heavier than players. Going faster by this much, they follow the same arc.
			var seconds: float = cannon.seconds*sqrt(Pilot.GRAVITY/frag.GRAVITY)
			frag.ferry(cannon.at+Vector3.UP*.5,lob(cannon.to-cannon.at,seconds,frag.GRAVITY),seconds)
			cannon_cue.rpc(index,0)
			break

@rpc("authority","call_local","reliable")
func cannon_cue(index: int, rider: int) -> void:
	if DisplayServer.get_name() == "headless" or index < 0 or index >= cannons.size(): return
	var light: ManCannon = cannons[index].light
	light.fire()
	Sound.play(self,light.global_position,"man_cannon",rider == multiplayer.get_unique_id())

@rpc("authority","call_local","reliable")
func lift_cue(index: int, rider: int) -> void:
	if DisplayServer.get_name() == "headless" or index < 0 or index >= jets.size(): return
	var turbine: Lift = jets[index].turbine
	turbine.fire()
	# Keep the ascent audible to the rider. Other players hear it at the pad.
	Sound.play(self,turbine.global_position,"lift",rider == multiplayer.get_unique_id())

func _chime() -> AudioStreamWAV:
	var sound := AudioStreamWAV.new()
	sound.mix_rate = 22050
	sound.format = AudioStreamWAV.FORMAT_16_BITS
	var samples := PackedByteArray()
	var count := int(sound.mix_rate*.46)
	samples.resize(count*2)
	for i in count:
		var t := float(i)/sound.mix_rate
		var envelope := sin(PI*i/count)*exp(-3*t)
		var wave := sin(TAU*(270*t+520*t*t))+.35*sin(TAU*640*t)
		samples.encode_s16(2*i,int(10500*wave*envelope))
	sound.data = samples
	return sound

@rpc("authority","call_local","reliable")
func gate_cue(a: Vector3,b: Vector3) -> void:
	if DisplayServer.get_name() == "headless":
		return
	for pos: Vector3 in [a,b]:
		var player := AudioStreamPlayer3D.new()
		player.stream = gate_sound
		player.unit_size = 5
		add_child(player)
		player.position = pos+Vector3.UP
		player.finished.connect(player.queue_free)
		player.play()

func _exit_tree() -> void:
	if nav_map.is_valid():
		NavigationServer3D.map_set_merge_rasterizer_cell_scale(nav_map,old_nav_merge_scale)
		NavigationServer3D.map_set_cell_size(nav_map,old_nav_cell.x)
		NavigationServer3D.map_set_cell_height(nav_map,old_nav_cell.y)

# ---- Spawns ----------------------------------------------------------------

func _start(at: Vector3, toward: Vector3) -> void:
	var facing := toward-at
	facing.y = 0
	spawns.append(Transform3D(Basis.looking_at(turn(facing,_quarter),Vector3.UP),turn(at,_quarter)+Vector3.UP*.06))

## At the opening whistle teams form up on opposite sides.
func _opening_side(team: int, at: Vector3) -> bool:
	return at.distance_to(flag_homes[team]) < at.distance_to(flag_homes[1-team])

## Spawns follow the fight rather than a fixed base, except when there are flags to hold:
## away from enemies, out of their sight, and near teammates.
func spawn_transform(team: int, slot: int) -> Transform3D:
	var best := -INF
	var chosen := spawns[posmod(slot,spawns.size())]
	var friends := []
	var enemies := []
	for actor in get_tree().get_nodes_in_group("arena_players"):
		if not actor.alive: continue
		if team >= 0 and team == actor.team: friends.append(actor)
		else: enemies.append(actor)
	var space := get_world_3d().direct_space_state
	for n in spawns.size():
		# Eleven shares no factor with the number of spawns, so this visits them all in a scattered order.
		var spot := spawns[posmod((n+slot)*11,spawns.size())]
		var score := -n*.02
		for enemy in enemies:
			var away: float = spot.origin.distance_to(enemy.global_position)
			score -= 26.0*pow(maxf(0.0,1.0-away/32.0),1.5)
			if space.intersect_ray(PhysicsRayQueryParameters3D.create(enemy.global_position+Vector3.UP*1.6,spot.origin+Vector3.UP*1.3,1)).is_empty(): score -= 24.0
			if away < 1.2: score -= 1000.0
		for friend in friends:
			var near: float = spot.origin.distance_to(friend.global_position)
			score += 5.0*maxf(0.0,1.0-near/34.0)
			if near < 1.2: score -= 1000.0
		if team >= 0:
			if bases_held:
				if not _opening_side(team,spot.origin): score -= 400.0
			elif friends.size()+enemies.size() < 16 and _opening_side(team,spot.origin): score += 9.0
		if score > best:
			best = score
			chosen = spot
	return chosen
