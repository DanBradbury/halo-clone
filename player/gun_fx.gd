extends Node3D
## World-space weapon effects: tracers, sparks, smoke, bullet holes, stuck crystals and shell casings.
## Everything is drawn from a few pooled MultiMeshes, so a room full of gunfire costs a handful of draws.
## Purely visual. Damage is always decided by the server before any of this runs.

const Sound = preload("res://player/sound.gd")
const NODE := "GunFx"
const GRAVITY := 9.8
const MARK_LIFE := 14.0
const CRYSTAL_LIFE := 6.0
const LIMIT := {"streak": 480, "smoke": 280, "glow": 110, "mark": 320, "chip": 110, "crystal": 96}
# What a hit landed on.
enum {MISS, WORLD, SHIELD, ARMOR}

const FIRE := Color("#ffa040")
const EMBER := Color("#ff5a1c")
const DUST := Color(.36, .37, .33)
const SOOT := Color(.09, .09, .09)
const ION := Color("#62cbff")
const PINK := Color("#d873ff")
const PLASMA := Color("#2f86ff")

# Tracer: speed and streak length in metres, colour, width. `trail` leaves a lingering vapour line.
# Impact: hole radius, seconds it glows, sparks, dust size and puffs, chips knocked loose.
const ROUND := {
	"br": {"speed": 260.0, "length": 7.0, "width": .030, "tint": Color("#ffc46a"), "hole": .055, "heat": .45, "sparks": 5, "dust": .30, "puffs": 1, "chips": 1},
	"pistol": {"speed": 210.0, "length": 4.5, "width": .045, "tint": Color("#ffa24a"), "hole": .080, "heat": .6, "sparks": 8, "dust": .42, "puffs": 2, "chips": 2},
	"turret": {"speed": 300.0, "length": 8.0, "width": .050, "tint": Color("#ffb04a"), "hole": .095, "heat": .8, "sparks": 8, "dust": .55, "puffs": 2, "chips": 2},
	"plasma": {"speed": 75.0, "length": 1.0, "width": .050, "tint": ION, "hole": .100, "heat": 1.2, "sparks": 7, "dust": .30, "puffs": 1, "chips": 0, "energy": true},
	"smg": {"speed": 230.0, "length": 3.2, "width": .022, "tint": Color("#ffe09a"), "hole": .040, "heat": .3, "sparks": 3, "dust": .20, "puffs": 1, "chips": 0},
	"shotgun": {"speed": 135.0, "length": 2.4, "width": .042, "tint": Color("#ff8430"), "hole": .075, "heat": 2.2, "sparks": 4, "dust": .30, "puffs": 1, "chips": 1},
	"sniper": {"speed": 520.0, "length": 16.0, "width": .060, "tint": Color("#ffe6b8"), "hole": .150, "heat": 1.0, "sparks": 18, "dust": .80, "puffs": 4, "chips": 7, "trail": 1.1},
}

var pools := {}
var streaks: Array[Dictionary] = []
var smoke: Array[Dictionary] = []
var glows: Array[Dictionary] = []
var marks: Array[Dictionary] = []
var chips: Array[Dictionary] = []
var crystals: Array[Dictionary] = []
var delayed: Array[Dictionary] = []
var lamps: Array[OmniLight3D] = []
var lamp_index := 0
var clock := 0.0
static var _needle: ArrayMesh

## The effects layer shared by every player under `world`.
static func of(world: Node) -> Node3D:
	var fx = world.get_node_or_null(NODE)
	if not fx:
		fx = load("res://player/gun_fx.gd").new()
		fx.name = NODE
		world.add_child(fx)
	return fx

static func clear(world: Node) -> void:
	var fx = world.get_node_or_null(NODE)
	if fx:
		world.remove_child(fx)
		fx.queue_free()

func _ready() -> void:
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	global_transform = Transform3D.IDENTITY
	var ribbon := _quad(Vector3(-.5, 0, 0), Vector3(.5, 0, 0), Vector3(.5, 0, 1), Vector3(-.5, 0, 1))
	var card := _quad(Vector3(-.5, -.5, 0), Vector3(.5, -.5, 0), Vector3(.5, .5, 0), Vector3(-.5, .5, 0))
	_pool("mark", card, _material("res://player/fx_mark.gdshader", -2))
	_pool("smoke", card, _material("res://player/fx_smoke.gdshader", 1))
	_pool("glow", card, _material("res://player/fx_sprite.gdshader", 2))
	_pool("streak", ribbon, _material("res://player/fx_streak.gdshader", 3))
	_pool("crystal", needle(), _material("res://player/fx_crystal.gdshader", 0))
	var chip := BoxMesh.new()
	chip.size = Vector3.ONE
	var chip_mat := StandardMaterial3D.new()
	chip_mat.vertex_color_use_as_albedo = true
	chip_mat.roughness = .5
	chip_mat.metallic = .3
	_pool("chip", chip, chip_mat)
	for i in 6:
		var lamp := OmniLight3D.new()
		lamp.omni_attenuation = 1.5
		lamp.light_energy = 0.0
		lamp.hide()
		add_child(lamp)
		lamps.append(lamp)
	_warm_up.call_deferred()

## Draws one of everything out of sight, so shaders compile now rather than on the first shot of a fight.
func _warm_up() -> void:
	if DisplayServer.get_name() == "headless": return
	var hidden := Vector3(0, -400, 0)
	var flash: Node3D = load("res://player/muzzle_flash.gd").new()
	add_child(flash)
	flash.global_position = hidden
	flash.fire("br")
	streak(hidden, hidden + Vector3.FORWARD, 1.0, 1.0, .1, FIRE)
	vapour(hidden, hidden + Vector3.FORWARD, .1, FIRE, .3)
	puff(hidden, Vector3.ZERO, 1, 0, .3, DUST, .5)
	for mode in 3: glow(hidden, 1, 0, .3, FIRE, 1, mode)
	_push(marks, "mark", {"at": Transform3D(Basis(), hidden), "age": MARK_LIFE - .3, "heat": 1.0, "kind": 0, "tint": EMBER, "seed": 0.0})
	_push(chips, "chip", {"pos": hidden, "vel": Vector3.ZERO, "size": Vector3.ONE * .1, "tint": DUST, "life": .3, "age": 0.0, "cue": "", "floor": -1000.0, "axis": Vector3.UP, "turn": 0.0, "spin": 0.0})
	crystals.append({"pose": Transform3D(Basis(), hidden), "age": 0.0, "life": 99.0, "victim": null, "quiet": true})
	crystal(self, 1.0).global_position = hidden
	# Surfaces lit by extra lights use their own shader variants, so light the arena for a moment too.
	for lamp in lamps: light(Vector3(0, 2, 0), FIRE, 40.0, .001, .2)
	for i in 3: await get_tree().process_frame
	flash.queue_free()
	crystals = crystals.filter(func(c): return not c.has("quiet"))
	get_child(-1).queue_free()

static func _material(path: String, priority: int) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load(path)
	mat.render_priority = priority
	return mat

func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var corners := [[a, Vector2(0, 0)], [b, Vector2(1, 0)], [c, Vector2(1, 1)], [d, Vector2(0, 1)]]
	# Godot's front faces wind clockwise.
	for i: int in [0, 2, 1, 0, 3, 2]:
		st.set_uv(corners[i][1])
		st.set_normal(Vector3.BACK)
		st.add_vertex(corners[i][0])
	return st.commit()

func _pool(id: String, mesh: Mesh, mat: Material) -> void:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.use_custom_data = true
	multi.mesh = mesh
	multi.instance_count = LIMIT[id]
	multi.visible_instance_count = 0
	var view := MultiMeshInstance3D.new()
	view.multimesh = multi
	view.material_override = mat
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.custom_aabb = AABB(Vector3.ONE * -200, Vector3.ONE * 400)
	add_child(view)
	pools[id] = multi

## A long six-sided needle pointing down -Z, shared by flying and embedded crystals.
static func needle() -> ArrayMesh:
	if _needle: return _needle
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var tip := Vector3(0, 0, -.24)
	var butt := Vector3(0, 0, .13)
	for i in 6:
		var a := TAU * i / 6
		var b := TAU * (i + 1) / 6
		var p := Vector3(cos(a) * .030, sin(a) * .040, .045)
		var q := Vector3(cos(b) * .030, sin(b) * .040, .045)
		for v: Vector3 in [tip, p, q, butt, q, p]:
			st.add_vertex(v)
	st.generate_normals()
	_needle = st.commit()
	return _needle

## A crystal outside the pool, such as one in flight or racked on the gun.
static func crystal(parent: Node3D, brightness: float) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	item.mesh = needle()
	var mat := _material("res://player/fx_crystal.gdshader", 0)
	mat.set_shader_parameter("tint", Color(PINK, brightness))
	item.material_override = mat
	item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(item)
	return item

func _push(list: Array[Dictionary], limit: String, item: Dictionary) -> void:
	if list.size() >= LIMIT[limit]:
		list.pop_front()
	list.append(item)

func later(seconds: float, action: Callable) -> void:
	delayed.append({"at": clock + seconds, "do": action})

static func scatter(x := 1.0, y := 1.0, z := 1.0) -> Vector3:
	return Vector3(randf_range(-x, x), randf_range(-y, y), randf_range(-z, z))

# --- Primitives -------------------------------------------------------------

func streak(from: Vector3, to: Vector3, speed: float, length: float, width: float, tint: Color) -> void:
	var span := to - from
	var distance := span.length()
	if distance < .05: return
	# Start partway along so the first drawn frame already shows a full streak.
	_push(streaks, "streak", {"kind": 0, "from": from, "dir": span / distance, "dist": distance, "speed": speed,
		"length": length, "width": width, "tint": tint, "head": minf(length * .6, distance * .5)})

## A straight line that hangs in the air, thinning out where it was.
func vapour(from: Vector3, to: Vector3, width: float, tint: Color, life: float) -> void:
	_push(streaks, "streak", {"kind": 2, "from": from, "to": to, "width": width, "tint": tint, "life": life, "age": 0.0})

func spark(at: Vector3, velocity: Vector3, life: float, width: float, tint: Color, drag := 2.5, fall := 1.0) -> void:
	_push(streaks, "streak", {"kind": 1, "from": at, "vel": velocity, "life": life, "age": 0.0,
		"width": width, "tint": tint, "drag": drag, "fall": fall})

func puff(at: Vector3, velocity: Vector3, size: float, growth: float, life: float, tint: Color, alpha: float, delay := 0.0) -> void:
	_push(smoke, "smoke", {"pos": at, "vel": velocity, "size": size, "growth": growth, "life": life, "age": -delay,
		"tint": tint, "alpha": alpha, "seed": randf(), "roll": randf() * TAU, "spin": randf_range(-.7, .7)})

## mode 0 is a soft glow, 1 a boiling fireball, 2 an expanding ring.
func glow(at: Vector3, size: float, growth: float, life: float, tint: Color, power := 1.0, mode := 0, facing := Vector3.ZERO, delay := 0.0) -> void:
	_push(glows, "glow", {"pos": at, "size": size, "growth": growth, "life": life, "age": -delay, "tint": tint,
		"power": power, "mode": mode, "facing": facing, "seed": randf(), "roll": randf() * TAU})

func light(at: Vector3, tint: Color, reach: float, energy: float, life: float) -> void:
	var lamp := lamps[lamp_index]
	lamp_index = (lamp_index + 1) % lamps.size()
	lamp.global_position = at
	lamp.light_color = tint
	lamp.omni_range = reach
	lamp.set_meta("energy", energy)
	lamp.set_meta("life", life)
	lamp.set_meta("age", 0.0)
	lamp.light_energy = energy
	lamp.show()

func mark(at: Vector3, normal: Vector3, radius: float, heat: float, kind := 0, tint := EMBER) -> void:
	var side := normal.cross(Vector3.UP if absf(normal.y) < .9 else Vector3.RIGHT).normalized()
	var base := Basis(side, normal.cross(side), normal).rotated(normal, randf() * TAU)
	# Stagger the offset so overlapping holes don't flicker against each other.
	_push(marks, "mark", {"at": Transform3D(base.scaled_local(Vector3(radius * 2.0, radius * 2.0, 1)), at + normal * randf_range(.004, .010)),
		"age": 0.0, "heat": heat, "kind": kind, "tint": tint, "seed": randf()})

func chunk(at: Vector3, velocity: Vector3, size: Vector3, tint: Color, life: float, cue := "") -> void:
	# One ray at launch finds the floor, so thrown pieces bounce without needing physics bodies.
	var query := PhysicsRayQueryParameters3D.create(at, at + velocity * .25 + Vector3.DOWN * 6, 1)
	var ground := get_world_3d().direct_space_state.intersect_ray(query)
	_push(chips, "chip", {"pos": at, "vel": velocity, "size": size, "tint": tint, "life": life, "age": 0.0, "cue": cue,
		"floor": ground.position.y + size.y * .5 if not ground.is_empty() and ground.normal.y > .6 else -1000.0,
		"axis": (scatter() + Vector3.UP * .01).normalized(), "turn": randf() * TAU, "spin": randf_range(14, 30)})

func spray(at: Vector3, normal: Vector3, incoming: Vector3, count: int, speed: float, width: float, tint: Color) -> void:
	var away := incoming.bounce(normal).lerp(normal, .45).normalized()
	for i in count:
		var dir := (away + scatter() * .75).normalized()
		if dir.dot(normal) < 0: dir = dir.bounce(normal)
		spark(at + normal * .02, dir * speed * randf_range(.35, 1.0), randf_range(.16, .42), width, tint)

# --- Weapon effects ---------------------------------------------------------

## One trigger pull of a hitscan weapon. Every array holds one entry per projectile.
func shot(id: String, muzzle: Vector3, forward: Vector3, ends: PackedVector3Array, normals: PackedVector3Array, kinds: PackedByteArray) -> void:
	var r: Dictionary = ROUND.get(id, ROUND.br)
	for i in ends.size():
		var end := ends[i]
		var span := end - muzzle
		var distance := span.length()
		# Point blank the muzzle can poke past the surface that was hit.
		var flies := span.dot(forward) > 0.0
		if flies:
			streak(muzzle, end, r.speed * randf_range(.88, 1.12), r.length, r.width, r.tint)
			if r.has("trail"):
				vapour(muzzle, end, .035, Color(.62, .70, .74), r.trail)
		# Marks and sparks wait for the tracer to arrive.
		var wait: float = distance / r.speed if flies else 0.0
		if kinds[i] != MISS:
			later(wait, impact.bind(id, end, normals[i], forward, kinds[i]))
		elif id == "shotgun":
			later(wait, spray.bind(end, -forward, forward, 2, 5.0, .012, FIRE))
	if id == "shotgun":
		# Burning grit and wadding fill the cone between the pellets.
		for i in 22:
			var dir := (forward + scatter() * .13).normalized()
			spark(muzzle + dir * .1, dir * randf_range(16, 52), randf_range(.10, .30), .012, FIRE, 6.0, .4)

func impact(id: String, at: Vector3, normal: Vector3, incoming: Vector3, kind: int) -> void:
	var r: Dictionary = ROUND.get(id, ROUND.br)
	if kind == SHIELD or kind == ARMOR:
		body_hit(at, normal, incoming, kind, r.hole / .055)
		return
	var energy: bool = r.get("energy", false)
	var hot: Color = ION if energy else FIRE
	mark(at, normal, r.hole * randf_range(.85, 1.2), r.heat, 2 if energy else 0, ION if energy else EMBER)
	spray(at, normal, incoming, r.sparks, 7.0 + r.hole * 40, .010 + r.hole * .06, hot)
	glow(at + normal * .03, .25 + r.hole * 3.0, .2, .07, hot, 1.2)
	for i in r.puffs:
		puff(at + normal * .06, normal * randf_range(.5, 1.5) * (1.0 + r.dust) + scatter(.3, .2, .3),
			r.dust * .45, r.dust * 1.9, randf_range(.45, .8) + r.dust * .4, DUST, .42)
	for i in r.chips:
		chunk(at + normal * .05, normal * randf_range(1.5, 3.5) + scatter(1.3, 1.0, 1.3) + Vector3.UP, Vector3.ONE * randf_range(.012, .035), Color(.26, .27, .24), randf_range(.9, 1.6))
	if id == "sniper":
		light(at + normal * .3, hot, 4.0, 2.2, .12)

func body_hit(at: Vector3, normal: Vector3, incoming: Vector3, kind: int, scale_by := 1.0) -> void:
	var tint := ION if kind == SHIELD else FIRE
	var size := clampf(scale_by, .6, 2.2)
	spray(at, normal, incoming, roundi(4 + 4 * size), 6.0, .012 * size, tint)
	glow(at, .28 * size, .5, .11, tint, 1.3)
	if kind == SHIELD:
		glow(at, .16 * size, 1.5 * size, .18, tint, .8, 2)
	else:
		puff(at, normal * .8, .14 * size, .5, .4, SOOT, .5)

## A gun butt meeting armour at arm's length: one hard flash, a ring and a burst of chips along the blow.
func smack(at: Vector3, away: Vector3) -> void:
	light(at - away * .5 + Vector3.UP * .3, Color("#ffd9a0"), 4.0, 1.4, .08)
	glow(at, .26, .8, .06, Color("#fff2d8"), 1.0)
	glow(at, .22, 5.0, .16, Color("#ffd6a0"), .8, 2, -away)
	for i in 14:
		spark(at, (away * .5 + scatter(1, .8, 1)).normalized() * randf_range(4, 11), randf_range(.14, .34), .014, FIRE)
	for i in 4:
		puff(at, away * 1.2 + scatter(.9, .7, .9), .18, .9, randf_range(.30, .5), DUST, .40)
	for i in 5:
		chunk(at, away * randf_range(1.0, 3.0) + scatter(1.8, 1.2, 1.8) + Vector3.UP * 1.5, Vector3.ONE * randf_range(.014, .034), Color(.24, .25, .27), randf_range(.8, 1.4))

func muzzle_smoke(id: String, at: Vector3, forward: Vector3) -> void:
	match id:
		"shotgun":
			for i in 5:
				puff(at + forward * (.1 + i * .14), forward * (3.4 - i * .4) + Vector3.UP * .25, .16, 1.1, .75, Color(.30, .29, .27), .22)
		"sniper":
			# The brake throws its gas out to both sides.
			var side := forward.cross(Vector3.UP).normalized()
			for way: int in [-1, 1]:
				puff(at, side * way * 3.2 + forward * .8, .14, 1.2, .7, Color(.33, .33, .32), .24)
			puff(at + forward * .2, forward * 2.2, .14, 1.0, .9, Color(.33, .33, .32), .22)
		"pistol":
			puff(at, forward * 1.6 + Vector3.UP * .3, .08, .6, .5, Color(.33, .32, .30), .22)
		"br", "smg":
			puff(at, forward * 1.2 + Vector3.UP * .4, .05, .42, .36, Color(.33, .32, .30), .15)
		"crystal":
			for i in 4:
				spark(at, (forward * 2 + scatter()).normalized() * randf_range(2, 6), .22, .008, PINK, 4.0, .3)
		"rocket":
			for i in 6:
				puff(at + forward * .15, forward * randf_range(1, 5) + scatter(.8, .6, .8), .2, 1.3, randf_range(.6, 1.1), Color(.32, .31, .29), .26)

## Exhaust blown out of the back of the launcher.
func backblast(at: Vector3, forward: Vector3) -> void:
	glow(at, .7, 1.2, .10, FIRE, 1.2)
	for i in 7:
		var dir := (-forward + scatter() * .28).normalized()
		puff(at + dir * .3, dir * randf_range(4, 9), .2, 1.6, randf_range(.6, 1.1), Color(.36, .35, .33), .34)

func casing(id: String, port: Transform3D, carried: Vector3) -> void:
	var hull := id == "shotgun"
	var size := Vector3(.020, .020, .055) if hull else (Vector3(.013, .013, .060) if id == "sniper" else Vector3(.009, .009, .026))
	var out := port.basis.orthonormalized() * Vector3(randf_range(1.7, 2.5), randf_range(1.5, 2.3), randf_range(.1, .7))
	# Smaller guns would chatter constantly, so only the big ones are heard landing.
	var cue := "shell" if hull else ("casing" if id in ["sniper", "pistol"] else "")
	chunk(port.origin, out + carried, size, Color("#8a2d20") if hull else Color("#c8a050"), 3.0, cue)

## Leaves a crystal where it hit. On a player it rides along with the body.
func stick_crystal(at: Vector3, direction: Vector3, normal: Vector3, victim: Node3D, shielded: bool) -> void:
	if crystals.size() >= LIMIT.crystal:
		shatter(crystals.pop_front())
	# The point is buried, the rest of the shard stands proud of the surface.
	# A little disorder keeps a cluster bristling instead of stacking into one shape.
	var lean := (direction.lerp(-normal, .25) + scatter() * .24).normalized()
	var up := Vector3.UP if absf(lean.y) < .95 else Vector3.RIGHT
	var pose := Transform3D(Basis.looking_at(lean, up).rotated(lean, randf() * TAU).scaled_local(Vector3(1, 1, randf_range(.9, 1.2))), at - lean * .16)
	var item := {"pose": pose, "age": 0.0, "life": CRYSTAL_LIFE + randf_range(-.6, .9), "victim": null}
	if victim:
		item.victim = victim
		# The hit capsule stands proud of the armour, so drive the shard on until its butt is all that shows.
		pose.origin = at + lean * .10
		item.pose = victim.global_transform.affine_inverse() * pose
		item.life = randf_range(.75, 1.0)
		body_hit(at, normal, direction, SHIELD if shielded else ARMOR, .7)
	else:
		mark(at, normal, .075, .9, 0, PINK)
		spray(at, normal, direction, 5, 5.0, .010, PINK)
		puff(at + normal * .05, normal * .7, .10, .5, .45, DUST, .35)
	glow(at + normal * .05, .40, .5, .12, PINK, 1.2)
	crystals.append(item)
	Sound.play(self, at, "crystal_stick")

## The shard bursts into a small cloud of pink dust.
func shatter(item: Dictionary) -> void:
	var at := crystal_pose(item).origin
	glow(at, .55, 2.2, .14, PINK, 1.3)
	glow(at, .30, 1.4, .26, PINK, .7, 1)
	for i in 6:
		var drift := (scatter(1, .6, 1) + Vector3.UP * .35).normalized()
		puff(at + drift * .05, drift * randf_range(.8, 2.2), .12, randf_range(.45, .75), randf_range(.55, .95), Color(.92, .55, 1.0), .55)
	for i in 10:
		spark(at, (scatter(1, .7, 1) + Vector3.UP * .4).normalized() * randf_range(.8, 3.0), randf_range(.3, .6), .010, PINK, 3.5, .25)
	Sound.play(self, at, "crystal_break")

func crystal_pose(item: Dictionary) -> Transform3D:
	if item.victim != null and is_instance_valid(item.victim):
		return item.victim.get_global_transform_interpolated() * item.pose
	return item.pose

## A sticky goes off as a clean burst of blue plasma, with little smoke and no metal.
func plasma_burst(at: Vector3, normal: Vector3) -> void:
	var up := normal if normal != Vector3.ZERO else Vector3.UP
	light(at + up * .5, PLASMA, 14.0, 10.0, .36)
	glow(at, 2.6, 3.0, .10, Color("#a8d4ff"), 1.0)
	glow(at + up * .05, .9, 20.0, .26, PLASMA, .8, 2, up)
	for i in 9:
		var dir := (normal * .6 + scatter(1, .8, 1) + Vector3.UP * .2).normalized()
		glow(at + dir * randf_range(.2, .9), randf_range(1.0, 1.8), 2.2, randf_range(.26, .50), PLASMA.lerp(ION, randf() * .5), .55, 1, Vector3.ZERO, randf() * .05)
	for i in 5:
		var dir := (normal * .5 + scatter(1, .55, 1) + Vector3.UP * .4).normalized()
		puff(at + dir * .4, dir * randf_range(1.0, 2.8), .7, 1.2, randf_range(.7, 1.3), Color(.40, .58, .80), .34, randf_range(.02, .10))
	for i in 38:
		var dir := (normal * .4 + scatter(1, .8, 1) + Vector3.UP * .2).normalized()
		spark(at, dir * randf_range(5, 19), randf_range(.25, .65), .024, PLASMA.lerp(Color.WHITE, randf() * .5), 2.6, .5)
	if normal == Vector3.ZERO: return
	var fit := _clear_radius(at, normal, 1.2)
	if fit > 0: mark(at, normal, fit, 1.1, 1, PLASMA)

## Rockets are broader and dirtier than frags; frags throw more metal.
func explosion(at: Vector3, normal: Vector3, rocket: bool) -> void:
	var size := 1.0 if rocket else .78
	light(at + normal * .5 + Vector3.UP * .2, Color("#ffb060"), 15.0 * size, 9.0, .30)
	glow(at, 4.6 * size, 3.0, .11, Color("#fff0c8"), 1.5)
	glow(at + normal * .05, 1.0, 22.0 * size, .22, Color("#ffcf90"), .55, 2, normal if normal != Vector3.ZERO else Vector3.UP)
	for i in (9 if rocket else 6):
		var dir := (normal * .7 + scatter(1, .65, 1) + Vector3.UP * .35).normalized()
		glow(at + dir * randf_range(.2, 1.0) * size, randf_range(1.0, 1.9) * size, 2.4, randf_range(.22, .44), Color("#ff8a30").lerp(EMBER, randf()), 1.15, 1, Vector3.ZERO, randf() * .05)
	for i in (12 if rocket else 7):
		var dir := (normal * .6 + scatter(1, .55, 1) + Vector3.UP * .45).normalized()
		puff(at + dir * .5 * size, dir * randf_range(1.2, 3.8) * size + Vector3.UP * .5, .9 * size, 1.5, randf_range(1.1, 2.1), SOOT.lerp(DUST, randf() * .7), .48, randf_range(.03, .12))
	for i in (30 if rocket else 44):
		var dir := (normal * .5 + scatter(1, .65, 1) + Vector3.UP * .35).normalized()
		spark(at, dir * randf_range(6, 24), randf_range(.25, .75), .022, FIRE, 2.0, 1.4)
	if normal == Vector3.ZERO: return
	for i in (12 if rocket else 6):
		var dir := (normal * 1.2 + scatter(1, .5, 1) + Vector3.UP * .5).normalized()
		chunk(at + normal * .15, dir * randf_range(3, 8), Vector3(randf_range(.03, .09), randf_range(.03, .06), randf_range(.03, .09)), Color(.22, .23, .21), randf_range(1.4, 2.4))
	var fit := _clear_radius(at, normal, 1.5 * size)
	if fit > 0: mark(at, normal, fit, .8, 1, EMBER)

## The largest scorch that still lies entirely on the surface, so burns never hang over a ledge.
func _clear_radius(at: Vector3, normal: Vector3, wanted: float) -> float:
	var space := get_world_3d().direct_space_state
	var side := normal.cross(Vector3.UP if absf(normal.y) < .9 else Vector3.RIGHT).normalized()
	for fraction: float in [1.0, .65, .4, .22]:
		var whole := true
		for i in 8:
			var rim := at + side.rotated(normal, TAU * i / 8) * wanted * fraction
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(rim + normal * .1, rim - normal * .06, 1))
			if hit.is_empty() or hit.normal.dot(normal) < .95:
				whole = false
				break
		if whole: return wanted * fraction
	return 0.0

# --- Simulation -------------------------------------------------------------

func _process(delta: float) -> void:
	clock += delta
	for i in range(delayed.size() - 1, -1, -1):
		if delayed[i].at <= clock:
			var action: Callable = delayed[i].do
			delayed.remove_at(i)
			action.call()
	var camera := get_viewport().get_camera_3d()
	if not camera: return
	_draw_streaks(delta, camera.global_position)
	_draw_smoke(delta, camera.global_basis.orthonormalized())
	_draw_glows(delta, camera.global_basis.orthonormalized())
	_draw_marks(delta)
	_draw_chips(delta)
	_draw_crystals(delta)
	for lamp in lamps:
		if not lamp.visible: continue
		var age: float = lamp.get_meta("age") + delta
		lamp.set_meta("age", age)
		lamp.light_energy = lamp.get_meta("energy") * maxf(0, 1.0 - age / lamp.get_meta("life"))
		lamp.visible = lamp.light_energy > 0

func _draw_streaks(delta: float, eye: Vector3) -> void:
	var multi: MultiMesh = pools.streak
	var kept: Array[Dictionary] = []
	for s in streaks:
		var tail: Vector3
		var head: Vector3
		var tint: Color = s.tint
		var width: float = s.width
		match s.kind:
			0:
				var back: float = maxf(0, s.head - s.length)
				if back >= s.dist: continue
				tail = s.from + s.dir * back
				head = s.from + s.dir * minf(s.head, s.dist)
				s.head += s.speed * delta
				tint.a = 1.0
			1:
				if s.age >= s.life: continue
				head = s.from
				tail = head - s.vel * .022
				tint.a = 1.0 - s.age / s.life
				s.vel = s.vel * maxf(0, 1.0 - s.drag * delta) + Vector3.DOWN * GRAVITY * s.fall * delta
				s.from += s.vel * delta
				s.age += delta
			2:
				if s.age >= s.life: continue
				tail = s.from
				head = s.to
				var gone: float = s.age / s.life
				width *= 1.0 + gone * 3.0
				tint.a = 2.0 + .55 * (1.0 - gone) * (1.0 - gone)
				s.age += delta
		var span := head - tail
		if span.length_squared() < .000001: span = Vector3.FORWARD * .001
		var near := Geometry3D.get_closest_point_to_segment(eye, tail, head)
		var side := span.cross(eye - (tail + head) * .5).normalized()
		if side.is_zero_approx(): side = span.cross(Vector3.UP).normalized()
		# Thin lines would shimmer away at range, so hold a minimum width on screen.
		width = maxf(width, near.distance_to(eye) * .0011)
		var index := kept.size()
		multi.set_instance_transform(index, Transform3D(Basis(side * width, side.cross(span).normalized(), span), tail))
		multi.set_instance_color(index, tint)
		kept.append(s)
	streaks = kept
	multi.visible_instance_count = kept.size()

func _draw_smoke(delta: float, view: Basis) -> void:
	var multi: MultiMesh = pools.smoke
	var kept: Array[Dictionary] = []
	var shown := 0
	for s in smoke:
		s.age += delta
		if s.age >= s.life: continue
		kept.append(s)
		if s.age < 0: continue
		var t: float = s.age / s.life
		s.vel = s.vel * maxf(0, 1.0 - 3.2 * delta) + Vector3.UP * .25 * delta
		s.pos += s.vel * delta
		var size: float = s.size + s.growth * (1.0 - pow(1.0 - t, 2.2)) * .8
		multi.set_instance_transform(shown, Transform3D((view * Basis(Vector3.BACK, s.roll + s.spin * s.age)).scaled_local(Vector3.ONE * size), s.pos))
		multi.set_instance_color(shown, Color(s.tint, s.alpha * smoothstep(0, .08, t) * pow(1.0 - t, 1.5)))
		multi.set_instance_custom_data(shown, Color(s.seed, t, 0, 0))
		shown += 1
	smoke = kept
	multi.visible_instance_count = shown

func _draw_glows(delta: float, view: Basis) -> void:
	var multi: MultiMesh = pools.glow
	var kept: Array[Dictionary] = []
	var shown := 0
	for g in glows:
		# Drawn before ageing, so even the shortest flash gets its first frame.
		if g.age >= g.life: continue
		kept.append(g)
		if g.age >= 0:
			var t: float = g.age / g.life
			var face := view
			if g.facing != Vector3.ZERO:
				face = Basis.looking_at(g.facing, Vector3.UP if absf(g.facing.y) < .95 else Vector3.RIGHT)
			multi.set_instance_transform(shown, Transform3D((face * Basis(Vector3.BACK, g.roll)).scaled_local(Vector3.ONE * (g.size + g.growth * g.age)), g.pos))
			multi.set_instance_color(shown, Color(g.tint, g.power * (1.0 - t * t) if g.mode == 1 else g.power * (1.0 - t)))
			multi.set_instance_custom_data(shown, Color(g.mode, g.seed, t, 0))
			shown += 1
		g.age += delta
	glows = kept
	multi.visible_instance_count = shown

func _draw_marks(delta: float) -> void:
	var multi: MultiMesh = pools.mark
	while not marks.is_empty() and marks[0].age >= MARK_LIFE:
		marks.pop_front()
	for index in marks.size():
		var m := marks[index]
		var heat: float = pow(maxf(0, 1.0 - m.age / m.heat), 1.6)
		multi.set_instance_transform(index, m.at)
		multi.set_instance_color(index, m.tint)
		multi.set_instance_custom_data(index, Color(m.kind, heat, m.seed, clampf((MARK_LIFE - m.age) / 2.0, 0, 1)))
		m.age += delta
	multi.visible_instance_count = marks.size()

func _draw_chips(delta: float) -> void:
	var multi: MultiMesh = pools.chip
	var kept: Array[Dictionary] = []
	for c in chips:
		c.age += delta
		if c.age >= c.life: continue
		c.vel.y -= GRAVITY * delta
		c.pos += c.vel * delta
		c.turn += c.spin * delta
		if c.pos.y <= c.floor and c.vel.y < 0:
			c.pos.y = c.floor
			if c.vel.y < -1.2 and not c.cue.is_empty():
				Sound.play(self, c.pos, c.cue)
			c.cue = ""
			c.vel = Vector3(c.vel.x * .5, -c.vel.y * .36, c.vel.z * .5) if c.vel.y < -.7 else Vector3.ZERO
			c.spin *= .45 if c.vel != Vector3.ZERO else 0.0
		var shrink := clampf((c.life - c.age) * 4.0, .01, 1)
		multi.set_instance_transform(kept.size(), Transform3D(Basis(c.axis, c.turn).scaled_local(c.size * shrink), c.pos))
		multi.set_instance_color(kept.size(), c.tint)
		kept.append(c)
	chips = kept
	multi.visible_instance_count = kept.size()

func _draw_crystals(delta: float) -> void:
	var multi: MultiMesh = pools.crystal
	var kept: Array[Dictionary] = []
	var shown := 0
	for c in crystals:
		c.age += delta
		# `victim` turns invalid rather than null when its player leaves the match.
		if c.victim != null and not is_instance_valid(c.victim): continue
		if c.age >= c.life or (c.victim != null and not c.victim.alive):
			shatter(c)
			continue
		kept.append(c)
		# Nobody needs to see needles growing out of their own face.
		if c.victim != null and c.victim.local_player(): continue
		var pose := crystal_pose(c)
		# It quivers as it lands, then flares just before it goes.
		var shiver: float = sin(c.age * 95.0) * .16 * exp(-c.age * 13.0)
		pose.basis = pose.basis * Basis(Vector3.RIGHT, shiver)
		var ending: float = smoothstep(c.life - .45, c.life, c.age)
		var pulse: float = .85 + .12 * sin(c.age * 5.0 + c.life * 9.0) + 1.1 * exp(-c.age * 7.0) + ending * 1.3
		multi.set_instance_transform(shown, pose)
		multi.set_instance_color(shown, Color(PINK, pulse))
		shown += 1
	crystals = kept
	multi.visible_instance_count = shown
