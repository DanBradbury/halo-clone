extends "res://vehicles/vehicle.gd"
## The Wisp: a hover craft for one, light and quick. It faces where its pilot looks, slides sideways as easily as it
## goes forward, and throws slow bolts of plasma from two guns. Boosting is faster still and carries it over gaps, but
## the guns are off until it ends.

## How high the middle of the hull floats over level ground.
const RIDE := .78
## The sideways keys slide it, so they leave the view alone.
const VIEW_TURN := 0.0
const TOP := 21.0
const REVERSE := 11.0
const SIDE := 13.0
const DASH := 29.0
const PULL := 15.0
const REACH := 2.3
const FEELERS := [Vector3(-.75,0,-1.15),Vector3(.75,0,-1.15),Vector3(-.75,0,1.0),Vector3(.75,0,1.0)]

# The guns.
const RATE := .16
const DAMAGE := 14.0
const BOLT_SPEED := 75.0
const BOLT_LIFE := 1.7
const SPREAD := .008
## They turn this far from straight ahead, as the cosine.
const CONE := .80
const MUZZLES := [Vector3(-.50,-.08,-1.66),Vector3(.50,-.08,-1.66)]

const SHELL := Color("#c3c6bd")
const SHELL_2 := Color("#8d938f")
const TRIM := Color("#d8792b")
const DARK := Color("#25282b")
const STEEL := Color("#565d62")
const GLOW := Color(.28,.86,1.0,.85)

var lifted := false
var barrel := 0
var recoil := [0.0,0.0]
var guns: Array[Node3D] = []
var fins: Array[Node3D] = []
var jets: Array[MeshInstance3D] = []
var boosting := false
var sway := 0.0
## Bolts on their way. The host's do the harm, and every screen flies its own to look at.
var bolts: Array[Dictionary] = []
var sparks: Array[Dictionary] = []

func _init() -> void:
	title = "WISP"
	full_hp = 260.0
	hull = AABB(Vector3(-.98,-.34,-1.75),Vector3(1.96,.78,3.15))
	seats = [{"name": "PILOT","verb": "FLY WISP","at": Transform3D(Basis.IDENTITY,Vector3(0,-.26,.34)),"pose": "astride","low": 1.0,"free": false,"pivot": Vector3(0,1.45,0),"back": 5.4,"pitch": -.15}]

func _engine_sound() -> AudioStream: return Sound.looped("wisp")

# ---- Flying ------------------------------------------------------------------------------

func _build() -> void:
	mass = 620
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0,-.1,0)
	linear_damp = .02
	angular_damp = .4
	box(Vector3(0,-.06,-.15),Vector3(.72,.50,3.0))
	box(Vector3(0,-.10,-.20),Vector3(1.9,.34,1.7))
	if DisplayServer.get_name() != "headless": _dress()

func drive(delta: float, manned: bool, throttle: float, slide: float, yaw: float, _pitch: float, buttons: int) -> void:
	# A wreck has nothing holding it up.
	if fate != 0: return
	boosting = manned and (buttons & BOOST) != 0
	if boosting:
		throttle = 1.0
		slide *= .35
	steer = move_toward(steer,slide,delta*5.0)
	var flat := Vector3(linear_velocity.x,0,linear_velocity.z)
	effort = clampf(flat.length()/TOP*.7+(.3 if boosting else absf(throttle)*.12),0,1)
	# The ground is felt a little way ahead, in time to climb.
	var space := get_world_3d().direct_space_state
	var mine: Array[RID] = [get_rid()]
	var turn := Basis(Vector3.UP,atan2(global_basis.z.x,global_basis.z.z))
	var normal := Vector3.ZERO
	var gap := 0.0
	var least := INF
	var found := 0
	for feeler: Vector3 in FEELERS:
		var from := global_position+turn*feeler+flat*.07+Vector3.UP*.6
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from,from+Vector3.DOWN*(REACH+.6),1|LAYER,mine))
		if hit.is_empty() or hit.normal.y < .55: continue
		found += 1
		normal += hit.normal
		var here: float = from.y-.6-hit.position.y
		gap += here
		least = minf(least,here)
	lifted = found > 0
	var up := Vector3.UP
	var push := Vector3.ZERO
	if lifted:
		normal = normal.normalized()
		up = normal
		var height := lerpf(gap/found,least,.5)
		# How fast the ground itself rises under it at this speed.
		var climb := -(normal.x*flat.x+normal.z*flat.z)/normal.y
		push.y = clampf(9.8+34.0*(RIDE-height)+8.5*(climb-linear_velocity.y),0.0,70.0)
	elif boosting: push.y = 4.6
	var ahead := Vector3(-turn.z.x,0,-turn.z.z)
	var goal := ahead*throttle*(DASH if boosting else (TOP if throttle > 0 else REVERSE))+turn.x*slide*SIDE if manned else Vector3.ZERO
	var change := goal-flat
	var pull := PULL*(1.45 if boosting else 1.0) if goal.length() > .5 else (11.0 if manned else 6.0)
	if not lifted: pull *= .3
	push += (change/delta).limit_length(pull) if change.length() > .001 else Vector3.ZERO
	apply_central_force(push*mass)
	# It leans into a slide and drops its nose to go, and comes level by itself.
	var off := angle_difference(atan2(global_basis.z.x,global_basis.z.z),yaw) if manned else 0.0
	var spin := clampf(off*8.0,-3.8,3.8)
	var want := (up+turn.x*(steer*.24-spin*.05)+ahead*(throttle*.05+(.07 if boosting else 0.0))).normalized()
	var axis := global_basis.y.cross(want)
	if axis.length() < .05 and global_basis.y.y < 0: axis = global_basis.z
	angular_velocity = angular_velocity.lerp(axis*(9.0 if lifted else 4.0)+Vector3.UP*spin,1.0-exp(-delta*11.0))

# ---- The guns ----------------------------------------------------------------------------

func grips(_seat: int) -> Array: return [Vector3(-.30,.74,-.50),Vector3(.30,.74,-.50)]

func arm(delta: float) -> void:
	cooldown = maxf(0.0,cooldown-delta)
	var who := rider(0)
	if not who:
		aim = aim.move_toward(Vector2.ZERO,delta)
		return
	var from := pivot(0,global_transform)
	var way := Basis.from_euler(Vector3(who.pitch,who.rotation.y,0))*Vector3.FORWARD
	var mine := crew()
	var seen := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from,from+way*150.0,1|2|LAYER,mine))
	var mark: Vector3 = seen.get("position",from+way*150.0)
	var local := global_basis.inverse()*(mark-global_position).normalized()
	aim = Vector2(clampf(atan2(-local.x,-local.z),-.5,.5),clampf(asin(clampf(local.y,-1,1)),-.5,.5))
	if (who.flags & 8) == 0 or (who.flags & BOOST) != 0 or cooldown > 0: return
	cooldown += RATE
	barrel = 1-barrel
	who.set_cloak(0)
	var start: Vector3 = global_transform*(MUZZLES[barrel] as Vector3)
	var to := (mark-start).normalized()
	# Something right in front of the nose, or a hull still coming round: as far as the guns turn and no further.
	var ahead := -global_basis.z
	if (mark-global_position).length() < 3.0: to = ahead
	elif to.dot(ahead) < CONE: to = ahead.slerp(to,acos(CONE)/acos(clampf(to.dot(ahead),-.999,.999)))
	to = (to+Vector3(randfn(0,SPREAD),randfn(0,SPREAD),randfn(0,SPREAD))).normalized()
	# From the hull out, so that a muzzle poked through a wall does not shoot past it.
	bolts.append({"at": global_position+global_basis*Vector3(MUZZLES[barrel].x,MUZZLES[barrel].y,-.6),"way": to,"first": start,"life": BOLT_LIFE,"by": who.peer_id,"skip": mine})
	fleet.tell(fleet.shot,[index,"plasma",barrel,PackedVector3Array([start]),PackedVector3Array([to]),PackedByteArray([0])])

func _physics_process(delta: float) -> void:
	if bolts.is_empty(): return
	var space := get_world_3d().direct_space_state
	for bolt in bolts.duplicate():
		var next: Vector3 = bolt.first if bolt.has("first") else bolt.at+bolt.way*BOLT_SPEED*delta
		bolt.erase("first")
		bolt.life -= delta
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(bolt.at,next,1|2|LAYER,bolt.skip))
		bolt.at = next
		if bolt.life <= 0: bolts.erase(bolt)
		if hit.is_empty(): continue
		bolts.erase(bolt)
		var by = fleet.pilot(bolt.by)
		var from: Vector3 = hit.position-bolt.way*4.0
		if hit.collider.is_in_group("arena_players"):
			if by and by.enemy(hit.collider):
				hit.collider.hurt(DAMAGE,bolt.by,"plasma",from)
				by.feedback(not hit.collider.alive)
		elif hit.collider.is_in_group("vehicles") and hit.collider.hurt(fleet.DENT.plasma,bolt.by,"plasma",from) and by: by.feedback()

static var _bolt: Mesh
static var _core: StandardMaterial3D
static var _haze: StandardMaterial3D

static func _shine(tint: Color, add: bool) -> StandardMaterial3D:
	var made := StandardMaterial3D.new()
	made.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	made.albedo_color = tint
	if add:
		made.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		made.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	return made

func show_shot(_id: String, which: int, ends: PackedVector3Array, normals: PackedVector3Array, _kinds: PackedByteArray) -> void:
	if not drawn: return
	var fx := GunFx.of(fleet.actors)
	var mine: bool = riders[0] == multiplayer.get_unique_id()
	Sound.play(fleet,ends[0],"plasma",mine)
	# From where the gun is on this screen.
	var at := guns[which].global_transform*Vector3(0,0,-.62)
	fx.glow(at,.24,.5,.06,GunFx.ION,1.5)
	fx.light(at,GunFx.ION,5.0,1.6,.07)
	recoil[which] = 1.0
	if mine: rider(0).feel.shake(.05)
	if not _bolt:
		_bolt = CapsuleMesh.new()
		_bolt.radius = .5
		_bolt.height = 2.0
		_bolt.radial_segments = 10
		_bolt.rings = 3
		_core = _shine(Color(1.3,2.0,2.4),false)
		_haze = _shine(Color(.12,.55,1.0,.55),true)
	var node := Node3D.new()
	for layer: Array in [[_core,Vector3(.085,.36,.085)],[_haze,Vector3(.24,.58,.24)]]:
		var mesh := MeshInstance3D.new()
		mesh.mesh = _bolt
		mesh.material_override = layer[0]
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mesh.transform = Transform3D(Basis(Vector3.RIGHT,PI*.5)*Basis.from_scale(layer[1]))
		node.add_child(mesh)
	node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	fleet.add_child(node)
	# It leaves the gun it is seen to leave, and joins the real line of flight a few metres out.
	var far := ends[0]+normals[0]*30.0
	node.look_at_from_position(at,far,Vector3.UP if absf(normals[0].y) < .99 else Vector3.RIGHT)
	sparks.append({"node": node,"at": at,"way": at.direction_to(far),"life": BOLT_LIFE,"skip": crew()})

func _fly(delta: float) -> void:
	var fx := GunFx.of(fleet.actors)
	var space := get_world_3d().direct_space_state
	for spark in sparks.duplicate():
		var next: Vector3 = spark.at+spark.way*BOLT_SPEED*delta
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(spark.at,next,1|2|LAYER,spark.skip))
		spark.life -= delta
		spark.at = next
		spark.node.global_position = next
		if hit.is_empty() and spark.life > 0: continue
		spark.node.queue_free()
		sparks.erase(spark)
		if hit.is_empty(): continue
		var kind: int = GunFx.WORLD
		for p in fleet.actors.get_children():
			if p.is_in_group("arena_players"):
				kind = p.surface_of(hit)
				break
		fx.impact("plasma",hit.position,hit.normal,spark.way,kind)
		fx.glow(hit.position+hit.normal*.1,.5,1.1,.14,GunFx.ION,1.3)
		fx.light(hit.position+hit.normal*.3,GunFx.ION,3.5,1.4,.12)

func _process(delta: float) -> void:
	if not sparks.is_empty(): _fly(delta)
	super(delta)

func _exit_tree() -> void:
	for spark in sparks:
		if is_instance_valid(spark.node): spark.node.queue_free()
	sparks.clear()

func draw_reticle(hud: Control, _seat: int, center: Vector2, color: Color, halo: Color) -> void:
	var off: float = .35 if boosting else 1.0
	for side: int in [-1,1]:
		for ink: Array in [[halo,4.0],[color,1.7]]:
			var line := PackedVector2Array([center+Vector2(side*13,-13),center+Vector2(side*22,0),center+Vector2(side*13,13)])
			hud.draw_polyline(line,Color(ink[0],ink[0].a*off),ink[1],true)
	hud.draw_circle(center,1.7,Color(color,color.a*off),true,-1,true)

# ---- On screen ------------------------------------------------------------------------------

func animate(delta: float) -> void:
	var speed := linear_velocity if not freeze or multiplayer.is_server() else net_speed
	var on := riders[0] != 0 and fate == 0
	if freeze and not multiplayer.is_server():
		var who := rider(0)
		boosting = who != null and speed.length() > TOP+2.0
		effort = lerpf(effort,clampf(speed.length()/TOP*.7+(.3 if boosting else .0),0,1),minf(1.0,delta*6))
	sway = lerpf(sway,steer,1.0-exp(-delta*8.0))
	for i in 2:
		recoil[i] = move_toward(recoil[i],0.0,delta*9.0)
		guns[i].position = Vector3(MUZZLES[i].x,MUZZLES[i].y,MUZZLES[i].z+.62+recoil[i]*.07)
		guns[i].rotation = Vector3(lerpf(guns[i].rotation.x,aim.y,minf(1.0,delta*20)),lerpf(guns[i].rotation.y,aim.x,minf(1.0,delta*20)),0)
		# The fins open to slide and fold back to boost.
		var side := i*2-1
		fins[i].rotation = fins[i].rotation.lerp(Vector3(0,-side*(.20 if boosting else 0.0),side*(.05 if on else -.06)+sway*.16),1.0-exp(-delta*7.0))
	for i in jets.size():
		var long := (.25+effort*.7+(1.1 if boosting else 0.0))*(1.0+randf_range(-.08,.08)) if on else .01
		jets[i].scale = Vector3(1,1,lerpf(jets[i].scale.z,long,1.0-exp(-delta*14.0)))
		jets[i].visible = jets[i].scale.z > .04

func _dust(fx: Node3D, speed: Vector3) -> void:
	if riders[0] == 0: return
	var ground := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(global_position,global_position+Vector3.DOWN*1.7,1))
	if ground.is_empty(): return
	var much := clampf(speed.length()/18.0,.12,1.0)
	var at: Vector3 = ground.position+global_basis.z*.7+GunFx.scatter(.6,0,.4)+Vector3.UP*.08
	fx.puff(at,-speed*.06+GunFx.scatter(1.6,.2,1.6)*(.5+much)+Vector3.UP*.5,.22+.2*much,1.5+much,.7+.4*much,DUST,.07+.15*much)

static var _meshes := {}

static func _piece(joint: Node3D, id: String, sculpt: Callable) -> void:
	if not _meshes.has(id):
		var piece := Armor.Piece.new()
		sculpt.call(piece)
		Armor.finish(piece,joint,false)
		_meshes[id] = joint.get_child(joint.get_child_count()-1).mesh
		return
	var mesh := MeshInstance3D.new()
	mesh.mesh = _meshes[id]
	mesh.material_override = Armor.material
	joint.add_child(mesh)

func _dress() -> void:
	_piece(body,"body",_body)
	for side: int in [-1,1]:
		var fin := part(body,"Fin%d" % side,Vector3(side*.34,-.06,.10))
		_piece(fin,"fin%d" % side,_fin.bind(side))
		fins.append(fin)
		var gun := part(body,"Gun%d" % side,Vector3(side*.50,-.08,-1.04))
		_piece(gun,"gun",_gun)
		guns.append(gun)
	var flame := CylinderMesh.new()
	flame.top_radius = .09
	flame.bottom_radius = .01
	flame.height = 1.0
	flame.radial_segments = 12
	for side: int in [-1,1]:
		# Turned on its end so that it grows backwards from the nozzle.
		var holder := part(body,"Jet%d" % side,Vector3(side*.19,.02,1.37))
		var jet := MeshInstance3D.new()
		var drawn_as := ArrayMesh.new()
		var arrays := flame.get_mesh_arrays()
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for i in points.size(): points[i] = Basis(Vector3.RIGHT,-PI*.5)*(points[i]-Vector3(0,.5,0))
		arrays[Mesh.ARRAY_VERTEX] = points
		drawn_as.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		jet.mesh = drawn_as
		jet.material_override = _shine(Color(.20,.72,1.0,.75),true)
		jet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(jet)
		jets.append(jet)
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(0,-.42,0)
	lamp.light_color = Color(.35,.85,1)
	lamp.light_energy = .8
	lamp.omni_range = 2.6
	body.add_child(lamp)

static func _body(p: Armor.Piece) -> void:
	# A keel with a long split beak.
	p.slab(Vector3(0,-.14,.05),Vector3(.46,.26,2.5),DARK,Vector3.ZERO,Vector2(.8,.96),Vector2.ZERO,.04)
	for s: int in [-1,1]:
		p.slab(Vector3(s*.135,-.02,-1.28),Vector3(.23,.20,1.05),SHELL,Vector3(.10,s*.07,0),Vector2(.55,.80),Vector2(-s*.02,.06),.03)
		p.slab(Vector3(s*.15,-.145,-1.30),Vector3(.18,.08,.90),SHELL_2,Vector3(.02,s*.07,0),Vector2(.8,.9),Vector2.ZERO,.02)
		p.slab(Vector3(s*.235,.005,-1.15),Vector3(.02,.035,.62),GLOW,Vector3(.10,s*.07,0),Vector2.ONE,Vector2.ZERO,.004)
		# Cowl beside the knees.
		p.slab(Vector3(s*.285,.12,-.46),Vector3(.16,.34,.86),SHELL,Vector3(.10,s*.10,-s*.10),Vector2(.6,.66),Vector2(-s*.02,-.05),.035)
		p.slab(Vector3(s*.362,.07,-.44),Vector3(.03,.11,.46),TRIM,Vector3(.10,s*.10,-s*.16),Vector2(1,.8),Vector2.ZERO,.01)
		# Foot rests.
		p.slab(Vector3(s*.30,-.25,.42),Vector3(.24,.045,.42),STEEL,Vector3(-.06,0,0),Vector2(.9,.9),Vector2.ZERO,.012)
		beam(p,Vector3(s*.16,-.18,.42),Vector3(s*.30,-.25,.42),.05,DARK)
		# Handles on a raked stem.
		beam(p,Vector3(s*.10,.30,-.50),Vector3(s*.24,.46,-.24),.042,STEEL)
		beam(p,Vector3(s*.22,.46,-.24),Vector3(s*.36,.48,-.16),.046,DARK)
	p.slab(Vector3(0,.24,-.58),Vector3(.34,.14,.56),SHELL_2,Vector3(.26,0,0),Vector2(.7,.7),Vector2(0,.05),.03)
	p.slab(Vector3(0,.345,-.44),Vector3(.22,.03,.20),GLOW,Vector3(.5,0,0),Vector2(.85,.85),Vector2.ZERO,.006)
	p.slab(Vector3(0,.36,-.72),Vector3(.30,.16,.03),Color(.16,.30,.36),Vector3(-.75,0,0),Vector2(.7,1),Vector2.ZERO,.008)
	# Saddle and the hump behind it.
	p.slab(Vector3(0,.06,.34),Vector3(.30,.20,.78),DARK,Vector3(.03,0,0),Vector2(.72,.94),Vector2.ZERO,.05)
	p.slab(Vector3(0,.17,.92),Vector3(.50,.36,.62),SHELL,Vector3(-.10,0,0),Vector2(.66,.62),Vector2(0,.06),.05)
	p.slab(Vector3(0,.30,1.02),Vector3(.07,.20,.60),TRIM,Vector3(-.16,0,0),Vector2(.7,.55),Vector2(0,.10),.015)
	var back := Basis(Vector3.UP,-PI*.5)
	for s: int in [-1,1]:
		p.slab(Vector3(s*.20,.01,1.00),Vector3(.26,.28,.60),SHELL_2,Vector3.ZERO,Vector2(.82,.92),Vector2.ZERO,.04)
		lathe(p,Vector3(s*.19,.02,1.22),[[0,.13,DARK],[.16,.145,STEEL],[.18,.125,STEEL],[.10,.10,GLOW],[.08,0,GLOW]],16,back)
	# Lift plates under the keel.
	for z: float in [-.95,0.0,.95]:
		p.slab(Vector3(0,-.295,z),Vector3(.40,.05,.62),STEEL,Vector3.ZERO,Vector2(.9,.9),Vector2.ZERO,.012)
		p.slab(Vector3(0,-.325,z),Vector3(.26,.025,.46),GLOW,Vector3.ZERO,Vector2.ONE,Vector2.ZERO,.005)

## A swept blade that reaches forward, with a lift pod under its tip.
static func _fin(p: Armor.Piece, side: int) -> void:
	var s := float(side)
	beam(p,Vector3(0,.02,.15),Vector3(s*.42,-.02,-.10),.12,DARK)
	p.slab(Vector3(s*.30,.03,-.02),Vector3(.52,.08,.80),SHELL,Vector3(0,s*.42,-s*.08),Vector2(.94,.72),Vector2.ZERO,.025)
	p.slab(Vector3(s*.53,.00,-.46),Vector3(.17,.13,1.45),SHELL,Vector3(.03,s*.10,-s*.12),Vector2(.6,.84),Vector2(0,-.10),.03)
	p.slab(Vector3(s*.60,-.01,-.40),Vector3(.03,.05,1.00),TRIM,Vector3(.03,s*.10,-s*.12),Vector2.ONE,Vector2.ZERO,.008)
	p.slab(Vector3(s*.50,.14,.24),Vector3(.045,.26,.42),SHELL_2,Vector3(-.35,0,-s*.30),Vector2(.7,.5),Vector2(0,.10),.012)
	p.slab(Vector3(s*.48,-.13,-.30),Vector3(.24,.13,.86),DARK,Vector3.ZERO,Vector2(1,1),Vector2.ZERO,.03)
	p.slab(Vector3(s*.48,-.205,-.30),Vector3(.15,.025,.66),GLOW,Vector3.ZERO,Vector2.ONE,Vector2.ZERO,.005)

static func _gun(p: Armor.Piece) -> void:
	var line := Basis(Vector3.UP,PI*.5)
	p.slab(Vector3(0,0,.02),Vector3(.13,.14,.42),DARK,Vector3.ZERO,Vector2(.85,.9),Vector2.ZERO,.02)
	lathe(p,Vector3(0,0,-.16),[[0,.055,STEEL],[.22,.055,STEEL],[.23,.035,GLOW],[.33,.035,GLOW],[.34,.055,STEEL],[.46,.045,STEEL],[.46,.026,DARK],[.42,0,GLOW]],12,line)
