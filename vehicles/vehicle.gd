extends RigidBody3D
## What every vehicle shares: seats, damage, the wreck, and the view from outside. Each kind adds how it drives, what
## it fires and how it looks.
##
## The host runs every vehicle. Whoever is driving also runs their own, so it answers at once, and the fleet pulls the
## two together. Everyone else's copies are moved by hand between snapshots: see vehicles/fleet.gd.

const Armor = preload("res://player/soldier_mesh.gd")
const GunFx = preload("res://player/gun_fx.gd")
const Sound = preload("res://player/sound.gd")
const Look = preload("res://look/look.gd")
## The physics layer vehicles are on. Players, shots and grenades meet it; the bots' routes do not.
const LAYER := 8
## Vehicles go by numbers far below any bot's, so that a grenade can say what it is stuck to.
const FIRST_ID := -100000
const BOOST := 16
## Slower than this nobody gets hurt. Above it the harm climbs steeply.
const SAFE_SPEED := 5.5
const DUST := Color(.62,.44,.32)

# Set by each kind. A seat is where its feet go, its name, what the prompt says, how the rider sits, how far down they
# duck, whether their hands are free for their own guns, and how far back and up the outside view sits.
var title := "VEHICLE"
var seats: Array[Dictionary] = []
var full_hp := 500.0
## The hull as one box, for running people over and for blasts: middle and half its size.
var hull := AABB()

var index := 0
var fleet
var home := Transform3D.IDENTITY
var hp := 1.0
## Players by seat, 0 where it is empty.
var riders: Array[int] = []
## 0 in use, 1 burning, 2 gone until it comes back.
var fate := 0
var fate_time := 0.0
var steer := 0.0
## Where the weapon points, relative to the hull: turn and tilt.
var aim := Vector2.ZERO
## How hard the engine works, 0 to 1.
var effort := 0.0
var cooldown := 0.0
var righting := 0.0
var upset := 0.0
var unused := 0.0
var still := 0.0
var struck := {}
var last_attacker := 0
# What the host last said, on everyone else's machines.
var net_pose := Transform3D.IDENTITY
var net_speed := Vector3.ZERO
var net_spin := Vector3.ZERO
var net_aim := Vector2.ZERO
var net_age := 0.0
var heard := false
var body := Node3D.new()
var engine: AudioStreamPlayer3D
var last_speed := Vector3.ZERO
var crash_rest := 0.0
var puff_clock := 0.0
var drawn := false

var peer_id: int:
	get: return FIRST_ID-index
## Grenades ask this of whatever they are stuck to.
var alive: bool:
	get: return fate == 0

func _ready() -> void:
	add_to_group("vehicles")
	collision_layer = LAYER
	collision_mask = 1|4|LAYER
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
	continuous_cd = true
	can_sleep = false
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	var slick := PhysicsMaterial.new()
	slick.friction = .18
	slick.bounce = .08
	physics_material_override = slick
	riders.resize(seats.size())
	riders.fill(0)
	hp = full_hp
	transform = home
	net_pose = home
	freeze = true
	add_child(body)
	drawn = DisplayServer.get_name() != "headless"
	_build()
	if drawn:
		engine = AudioStreamPlayer3D.new()
		Sound.setup_bus()
		engine.bus = Sound.BUS
		engine.stream = _engine_sound()
		engine.unit_size = 9.0
		engine.max_distance = 120.0
		engine.volume_db = -60.0
		add_child(engine)

func box(at: Vector3, size: Vector3, turn := Vector3.ZERO) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.position = at
	collider.rotation = turn
	add_child(collider)

# ---- For each kind to fill in ---------------------------------------------------

func _build() -> void: pass
func _engine_sound() -> AudioStream: return null
## Pushes the hull for one tick. `throttle` and `slide` run from -1 to 1, `yaw` is where the driver looks.
func drive(_delta: float, _manned: bool, _throttle: float, _slide: float, _yaw: float, _pitch: float, _buttons: int) -> void: pass
## Turns and fires whatever is mounted. Only the host runs it.
func arm(_delta: float) -> void: pass
func animate(_delta: float) -> void: pass
## Where a rider's feet are and which way their seat faces, in the world.
func seat_pose(seat: int) -> Transform3D: return global_transform*(seats[seat].at as Transform3D)
## What the hands hold, relative to seat_pose(). Empty for a rider with a gun of their own.
func grips(_seat: int) -> Array: return []

# ---- Riders ----------------------------------------------------------------------

func rider(seat: int) -> Node3D:
	return fleet.pilot(riders[seat]) if seat < riders.size() and riders[seat] != 0 else null

func empty() -> bool:
	return riders.all(func(id): return id == 0)

func speed_at(point: Vector3) -> Vector3:
	return linear_velocity+angular_velocity.cross(point-global_position)

func overturned() -> bool:
	return global_basis.y.y < .35

## Where the line of sight of someone in an outside view starts. It runs the way they look.
func pivot(seat: int, pose: Transform3D) -> Vector3:
	return pose*(seats[seat].pivot as Vector3)

## The outside view. The camera sits on the line of fire, so the reticle stays true however close a wall pushes it.
func chase(actor: Node3D, basis_now: Basis) -> Transform3D:
	var from := pivot(actor.seat,get_global_transform_interpolated())
	var back: Vector3 = basis_now.z*float(seats[actor.seat].back)
	var query := PhysicsRayQueryParameters3D.create(from,from+back+back.normalized()*.4,1)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty(): back = back.normalized()*maxf(.3,from.distance_to(hit.position)-.4)
	return Transform3D(basis_now,from+back)

## Everything a rider's own shot must not hit.
func crew() -> Array[RID]:
	var out: Array[RID] = [get_rid()]
	for seat in riders.size():
		var who := rider(seat)
		if who: out.append(who.get_rid())
	return out

## Whether `actor` may not get in because of who is already there.
func hostile(actor: Node3D) -> bool:
	for seat in riders.size():
		var who := rider(seat)
		if who and who != actor and actor.enemy(who): return true
	return false

# ---- Harm ------------------------------------------------------------------------

func hurt(amount: float, attacker: int, cause := "damage", source := Vector3.INF) -> bool:
	if not multiplayer.is_server() or fate != 0 or amount <= 0: return false
	var by = fleet.pilot(attacker)
	if by and by.ride != self and not empty() and not hostile(by): return false
	last_attacker = attacker
	hp -= amount
	unused = 0.0
	if hp <= 0: fleet.wreck(self,attacker)
	return not empty()

## How far a point is from the hull. 0 is inside.
func distance_to(point: Vector3) -> float:
	var local := global_transform.affine_inverse()*point
	return local.distance_to(local.clamp(hull.position,hull.end))

func shove(push: Vector3, at: Vector3) -> void:
	wake()
	apply_impulse(push*mass,(at-global_position)*.35)

func wake() -> void:
	still = 0.0
	if multiplayer.is_server() or fleet.driving(self): freeze = false

# ---- On screen -------------------------------------------------------------------

func _process(delta: float) -> void:
	if not drawn or fate == 2: return
	animate(delta)
	var speed := linear_velocity if not freeze or multiplayer.is_server() else net_speed
	crash_rest -= delta
	var jolt := (speed-last_speed).length()
	last_speed = speed
	if jolt > 3.5 and crash_rest <= 0 and fate == 0:
		crash_rest = .35
		Sound.play(fleet,global_position,"crash",false,clampf(jolt-9.0,-8.0,0.0))
	_engine_tick(delta)
	puff_clock -= delta
	if puff_clock > 0: return
	puff_clock = .07
	var fx := GunFx.of(fleet.actors)
	if fate == 1:
		fx.puff(global_position+GunFx.scatter(.8,.3,1.2)+Vector3.UP*.4,Vector3.UP*randf_range(2,3.5),.5,2.0,1.6,Color(.05,.05,.05),.6)
		fx.glow(global_position+GunFx.scatter(.8,.2,1.2)+Vector3.UP*.3,.7,.5,.25,GunFx.FIRE,1.4,1)
	elif hp < full_hp*.5:
		var bad := 1.0-hp/(full_hp*.5)
		var at := global_transform*Vector3(randf_range(-.3,.3),hull.end.y+.1,hull.position.z*.6)
		if randf() < .35+bad*.65: fx.puff(at,speed*.3+Vector3.UP*randf_range(1.2,2.4),.20+.2*bad,1.1,1.1,Color(.10,.10,.10),.28+.35*bad)
		if bad > .55: fx.glow(at,.32,.3,.16,GunFx.FIRE,1.0*bad,1)
	_dust(fx,speed)

func _dust(_fx: Node3D, _speed: Vector3) -> void: pass

## Idles while someone drives, and climbs with speed.
func _engine_tick(delta: float) -> void:
	if not engine or not engine.stream: return
	var on := fate == 0 and riders[0] != 0
	var goal := (-15.0+effort*9.0) if on else -60.0
	engine.volume_db = move_toward(engine.volume_db,goal,delta*(60.0 if on else 45.0))
	engine.pitch_scale = lerpf(engine.pitch_scale,.72+effort*.95,1.0-exp(-delta*5.0))
	if on and not engine.playing: engine.play()
	elif engine.playing and engine.volume_db <= -59.0: engine.stop()

## The sight of whoever has no gun of their own in hand.
func draw_reticle(hud: Control, _seat: int, center: Vector2, color: Color, halo: Color) -> void:
	hud.draw_circle(center,3.0,halo,true,-1,true)
	hud.draw_circle(center,1.4,Color(color,.75),true,-1,true)

static var _char: StandardMaterial3D

## Turns the hull black, hides it, or puts it back.
func show_fate(next: int) -> void:
	fate = next
	fate_time = 0.0
	body.visible = next != 2
	for child in get_children():
		if child is CollisionShape3D: child.set_deferred("disabled",next == 2)
	if next == 0:
		hp = full_hp
		heard = false
	if not drawn: return
	if not _char:
		_char = StandardMaterial3D.new()
		_char.albedo_color = Color(.035,.032,.03)
		_char.roughness = .95
	for mesh: MeshInstance3D in body.find_children("*","MeshInstance3D",true,false):
		if not mesh.has_meta("paint"): mesh.set_meta("paint",mesh.material_override)
		mesh.material_override = _char if next == 1 else mesh.get_meta("paint")
	for lamp in body.find_children("*","Light3D",true,false): lamp.visible = next == 0

# ---- Building blocks ----------------------------------------------------------------

static func part(parent: Node3D, title_: String, at := Vector3.ZERO) -> Node3D:
	var node := Node3D.new()
	node.name = title_
	node.position = at
	parent.add_child(node)
	return node

## A square bar between two points.
static func beam(piece: Armor.Piece, a: Vector3, b: Vector3, wide: float, tint: Color) -> void:
	var y := (b-a).normalized()
	var x := y.cross(Vector3.FORWARD if absf(y.z) < .9 else Vector3.RIGHT).normalized()
	piece.slab((a+b)*.5,Vector3(wide,a.distance_to(b),wide),tint,Basis(x,y,x.cross(y)).get_euler(),Vector2.ONE,Vector2.ZERO,wide*.22)

## Something turned on a lathe along X. The profile is [along, radius, colour] from one end to the other.
static func lathe(piece: Armor.Piece, at: Vector3, profile: Array, sides := 20, along := Basis.IDENTITY) -> void:
	for r in profile.size()-1:
		var a: Array = profile[r]
		var b: Array = profile[r+1]
		var slope := Vector2(b[0]-a[0],b[1]-a[1])
		if slope.length() < .0001: continue
		var out := Vector2(-slope.y,slope.x).normalized()
		for i in sides:
			var corners := []
			for step: int in [0,1]:
				var turn := TAU*(i+step)/sides
				var spoke := Vector3(0,cos(turn),sin(turn))
				var normal := along*(Vector3.RIGHT*out.x+spoke*out.y)
				corners.append([at+along*(Vector3.RIGHT*float(a[0])+spoke*float(a[1])),normal])
				corners.append([at+along*(Vector3.RIGHT*float(b[0])+spoke*float(b[1])),normal])
			piece._patch([corners[0],corners[1],corners[3],corners[2]],b[2])
