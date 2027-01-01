extends Node3D

const Sound = preload("res://player/sound.gd")
const GunFx = preload("res://player/gun_fx.gd")
const HUM = preload("res://player/audio/repeater_hum.wav")
const REACH := 15.0
# Center of the twin electrode tips in the repeater model.
const MUZZLE := Vector3(0,.06,-.495)

var shooter
var active := false
var target_id := 0
var hit_offset := Vector3.ZERO
var victim
var ignored: Array[RID] = []
var geometry: MeshInstance3D
var lines := ImmediateMesh.new()
var core: StandardMaterial3D
var corona: StandardMaterial3D
var hum
var phase := 0.0
var lamp: OmniLight3D
var spit := 0.0
var last_burn := Vector3.INF

func _ready() -> void:
	shooter = get_parent()
	ignored = [shooter.get_rid()]
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	global_transform = Transform3D.IDENTITY
	set_process(false)

func contact() -> Dictionary:
	ignored = shooter.own_bodies()
	var eye: Vector3 = shooter.eye()
	var forward: Vector3 = -shooter.camera.global_basis.z
	var far_point := eye+forward*REACH
	var sight: Dictionary = shooter.ray(eye,far_point,ignored)
	var end: Vector3 = sight.get("position",far_point)
	var muzzle: Vector3 = shooter.world_mount.to_global(MUZZLE)
	# A protruding muzzle cannot bypass the cover between it and the shooter.
	var near: Dictionary = shooter.ray(eye,muzzle,ignored)
	if not near.is_empty(): return near
	var hit: Dictionary = shooter.ray(muzzle,end,ignored)
	if not hit.is_empty(): return hit
	if not sight.is_empty(): return sight
	return {"position":end}

func aim(hit: Dictionary):
	var body = hit.get("collider")
	if body and shooter.enemy(body) and body.cloak_left <= 0:
		set_link(body.peer_id,body.to_local(hit.position))
		return body
	set_link(0,hit.position)
	return null

func stop() -> void:
	if not active: return
	active = false
	target_id = 0
	hit_offset = Vector3.ZERO
	victim = null
	set_process(false)
	if geometry: geometry.hide()
	if lamp: lamp.hide()
	if hum:
		hum.stop()
		if is_inside_tree(): Sound.play(shooter.get_parent(),global_position,"repeater_off",shooter.local_player())

# A linked point is relative to the moving victim. Free fire uses a world point.
func set_link(id: int, offset: Vector3) -> void:
	hit_offset = offset
	if id != target_id or (id != 0 and not is_instance_valid(victim)):
		victim = shooter.get_parent().get_node_or_null(str(id)) if id != 0 else null
	target_id = id
	if active: return
	active = true
	if DisplayServer.get_name() == "headless": return
	if not geometry: _build_effect()
	geometry.show()
	set_process(true)
	lamp.show()
	last_burn = Vector3.INF
	hum.play()
	Sound.play(shooter.get_parent(),shooter.eye(),"repeater",shooter.local_player())
	if shooter.local_player(): shooter.feel.kick("crystal")
	_process(0)

func _build_effect() -> void:
	geometry = MeshInstance3D.new()
	geometry.mesh = lines
	geometry.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(geometry)
	core = StandardMaterial3D.new()
	core.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	core.cull_mode = BaseMaterial3D.CULL_DISABLED
	core.albedo_color = Color("#dcfffc")
	corona = core.duplicate()
	corona.albedo_color = Color(.05,.78,1,.44)
	corona.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	corona.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	Sound.setup_bus()
	if shooter.local_player():
		hum = AudioStreamPlayer.new()
	else:
		hum = AudioStreamPlayer3D.new()
		hum.unit_size = 6.0
		hum.max_distance = 42.0
		hum.max_db = -7.0
	hum.stream = HUM
	hum.bus = Sound.BUS
	hum.volume_db = -10.0
	add_child(hum)
	lamp = OmniLight3D.new()
	lamp.light_color = Color("#7fe4ff")
	lamp.omni_range = 6.0
	add_child(lamp)

func _process(delta: float) -> void:
	if not shooter.alive:
		stop()
		return
	var mount: Node3D = shooter.view_mount if shooter.local_player() else shooter.world_mount
	global_position = shooter.feel.world_point(mount.get_global_transform_interpolated()*MUZZLE)
	var end := hit_offset
	if target_id != 0:
		if not is_instance_valid(victim) or not victim.alive:
			lines.clear_surfaces()
			return
		end = victim.get_global_transform_interpolated()*hit_offset
	var span := (end-global_position).limit_length(REACH+1.0)
	var length := span.length()
	if length < .02:
		lines.clear_surfaces()
		return
	phase = fmod(phase + delta*29.0,TAU*100.0)
	lamp.light_energy = randf_range(1.2,3.2)
	if shooter.local_player():
		shooter.feel.rumble = 1.0
		shooter.kick = maxf(shooter.kick,.05+randf()*.03)
	var axis := span/length
	var camera := get_viewport().get_camera_3d()
	var toward_eye: Vector3 = camera.global_position-global_position if camera else Vector3.UP
	var side := axis.cross(toward_eye).normalized()
	if side.is_zero_approx(): side = axis.cross(Vector3.RIGHT).normalized()
	if side.is_zero_approx(): side = Vector3.UP
	var up := axis.cross(side)
	var points := PackedVector3Array()
	var fork := PackedVector3Array()
	var steps := clampi(ceili(length*3),8,30)
	for index in steps+1:
		var f := float(index)/steps
		var envelope := sin(PI*f)*minf(length*.09,.13)
		var wave := side*sin(index*2.19+phase)*cos(index*.83-phase*.6)
		wave += up*cos(index*1.66-phase*1.2)*sin(index*.94+phase*.7)
		points.append(span*f + wave*envelope)
		fork.append(span*f + (side*cos(index*1.92-phase*.9)+up*sin(index*2.3+phase))*envelope*.66)
	lines.clear_surfaces()
	# The bolt swells and starves from frame to frame instead of glowing like a steady tube.
	var surge := randf_range(.75,1.45)
	_ribbon(points,side,.052*surge,corona)
	_ribbon(fork,side,.014,corona)
	_ribbon(fork,side,.005,core)
	_ribbon(points,side,.013*surge,core)
	_burn(global_position+span,axis,length,delta)

## Sparks, a flickering contact glow and a trail of burns wherever the arc lands.
func _burn(point: Vector3, axis: Vector3, length: float, delta: float) -> void:
	var fx := GunFx.of(shooter.get_parent())
	fx.glow(global_position,randf_range(.16,.34),0.0,.02,GunFx.ION,1.1)
	if target_id == 0 and length > REACH-.4: return
	fx.glow(point,randf_range(.3,.65),0.0,.02,GunFx.ION,1.3)
	spit -= delta
	if spit > 0: return
	spit = .04
	fx.spray(point-axis*.03,-axis,axis,3,7.0,.014,GunFx.ION)
	if target_id != 0 or point.distance_to(last_burn) < .14: return
	var hit: Dictionary = shooter.ray(point-axis*.2,point+axis*.2,ignored)
	if hit.is_empty() or hit.collider.is_in_group("arena_players"): return
	last_burn = point
	fx.mark(hit.position,hit.normal,randf_range(.08,.13),.8,2,GunFx.ION)
	fx.puff(hit.position+hit.normal*.05,hit.normal*.7,.08,.45,.6,GunFx.DUST,.3)

func _ribbon(points: PackedVector3Array, side: Vector3, width: float, material: Material) -> void:
	lines.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP,material)
	for index in points.size():
		# Narrow at the prongs, which sit right in front of the shooter's eye.
		var spread := side*width*lerpf(.22,1.0,minf(1.0,points[index].length()*.45))
		lines.surface_add_vertex(points[index]-spread)
		lines.surface_add_vertex(points[index]+spread)
	lines.surface_end()
