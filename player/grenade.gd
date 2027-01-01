extends CharacterBody3D

const Models = preload("res://player/models.gd")
const Sound = preload("res://player/sound.gd")
const GunFx = preload("res://player/gun_fx.gd")
const FUSE := 1.7
## A sticky's fuse only starts once it has stuck. Until then this is the longest it can fly.
const FLIGHT := 5.0
const STICKY_FUSE := 1.6
const RADIUS := 0.115
const GRAVITY := 16.0

var fuse := FUSE
var bounces := 0
var resting := false
var sticky := false
## Whether a sticky has ever stuck. If its victim dies first it drops, but the fuse keeps burning.
var armed := false
## The player a sticky is on, and where it sits relative to their feet and facing.
var host: Node3D
var riding := false
var grip := Vector3.ZERO
## Whether a man cannon has thrown it. Each grenade only gets one ride.
var ferried := false
## The surface a sticky is on.
var facing := Vector3.ZERO
var shell: Node3D

func _init(is_sticky := false) -> void:
	sticky = is_sticky
	if sticky: fuse = FLIGHT

func _ready() -> void:
	top_level = true
	collision_layer = 0
	collision_mask = 11
	var collider := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = RADIUS
	collider.shape = sphere
	add_child(collider)
	add_collision_exception_with(get_parent())
	# A throw from a seat clears the vehicle it is made from.
	if get_parent().ride: add_collision_exception_with(get_parent().ride)
	if DisplayServer.get_name() != "headless":
		shell = Models.sticky(self) if sticky else Models.frag(self)
		if sticky:
			var lamp := OmniLight3D.new()
			lamp.light_color = GunFx.PLASMA
			lamp.light_energy = 1.6
			lamp.omni_range = 3.2
			add_child(lamp)

## Between physics ticks a stuck grenade keeps up with whoever is wearing it.
func _process(_delta: float) -> void:
	if not shell: return
	if _worn(): _ride()
	# Whoever is wearing it would only see the inside of it. Their HUD tells them instead.
	shell.visible = not (_worn() and not _on_hull() and host.local_player())

func advance(delta: float) -> void:
	fuse -= delta
	if riding:
		if _worn():
			_ride()
			return
		# Its victim died or left.
		riding = false
		host = null
		velocity = Vector3.ZERO
	if resting:
		return
	velocity.y -= GRAVITY*delta
	var from := global_position
	var impact := move_and_collide(velocity*delta)
	if shell:
		shell.rotate_x(delta * minf(velocity.length(), 18))
		if sticky: GunFx.of(get_parent().get_parent()).vapour(from,global_position,.05,GunFx.PLASMA,.30)
	if not impact:
		return
	if sticky:
		_stick(impact)
		return
	var normal := impact.get_normal()
	var normal_speed := -velocity.dot(normal)
	if normal_speed > 0:
		# Reduce tangential speed and reflect part of the normal speed.
		velocity = velocity.slide(normal)*.60 + normal*normal_speed*.49
	if normal_speed > 1.7:
		bounces += 1
		Sound.play(self,global_position,"frag_bounce")
	if normal.y > .65 and velocity.length_squared() < 1.0:
		resting = true
		velocity = Vector3.ZERO

## Thrown on by a man cannon. The fuse waits for the landing.
func ferry(from: Vector3, speed: Vector3, seconds: float) -> void:
	ferried = true
	global_position = from
	velocity = speed
	fuse = FLIGHT if sticky else maxf(fuse,.5)+seconds

func _worn() -> bool:
	return is_instance_valid(host) and host.alive

func _on_hull() -> bool:
	return host.is_in_group("vehicles")

func _ride() -> void:
	if _on_hull():
		global_position = host.global_transform*grip
		return
	# Ducking brings it down along with the helmet.
	var at := Vector3(grip.x,minf(grip.y,host.capsule.height-.08),grip.z)
	global_position = host.global_position+Basis(Vector3.UP,host.global_rotation.y)*at

func _stick(impact: KinematicCollision3D) -> void:
	velocity = Vector3.ZERO
	var body := impact.get_collider() as Node3D
	if body and body.is_in_group("vehicles"):
		if not multiplayer.is_server(): return
		host = body
		riding = true
		grip = body.global_transform.affine_inverse()*global_position
	elif body and body.is_in_group("arena_players"):
		# Only the server decides who is stuck. Everyone else hears of it in the next snapshot.
		if not multiplayer.is_server(): return
		host = body
		riding = true
		# The capsule stands proud of the armour, so sink it in a little.
		var at := global_position-impact.get_normal()*.10
		grip = Basis(Vector3.UP,-body.global_rotation.y)*(at-body.global_position)
		_ride()
	else:
		facing = impact.get_normal()
		resting = true
	_arm()

func _arm() -> void:
	if armed: return
	armed = true
	fuse = STICKY_FUSE
	Sound.play(self,global_position,"sticky_stick")

func state() -> Array:
	return [global_position,velocity,fuse,resting,sticky,host.peer_id if is_instance_valid(host) else 0,grip,facing]

func synchronize(pos: Vector3, speed: Vector3, time_left: float, grounded: bool, wearer: Node3D = null, at := Vector3.ZERO, normal := Vector3.ZERO) -> void:
	global_position = pos
	velocity = speed
	resting = grounded
	host = wearer
	riding = wearer != null
	grip = at
	facing = normal
	if sticky and (host != null or resting): _arm()
	fuse = time_left
