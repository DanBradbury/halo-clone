extends Node3D
## The scene behind the main menu: a fireteam on the arena's south gallery, under a slowly drifting camera.

const Arena = preload("res://arena.gd")
const Soldier = preload("res://player/soldier.gd")
const Models = preload("res://player/models.gd")
# Colour, feet, heading, weapon, look, low ready.
const TEAM := [
	[Color("#56769a"), Vector3(-9.9, 4.8, 13.5), 1.95, "br", -.115, .89],
	[Color("#a24a32"), Vector3(-8.6, 4.8, 14.4), 1.45, "sniper", -.045, .25],
	[Color("#56769a"), Vector3(-7.5, 4.8, 12.45), 1.1, "shotgun", 0.0, 0.0],
]

var camera := Camera3D.new()
var squad: Array[Node3D] = []
var clock := 0.0

func _ready() -> void:
	add_child(Arena.new())
	for member: Array in TEAM:
		var unit := Soldier.new()
		unit.build(member[0], false)
		unit.position = member[1]
		unit.rotation.y = member[2]
		add_child(unit)
		unit.weapon_mount.add_child(Models.gun(member[3], false))
		unit.breath = squad.size() * 1.9
		unit.low_ready = member[5]
		squad.append(unit)
	camera.fov = 46
	add_child(camera)
	camera.make_current()
	_process(0.0)

func _process(delta: float) -> void:
	clock += delta
	camera.position = Vector3(-13.2 + sin(clock * .11) * .22, 6.05 + sin(clock * .17) * .07, 14.2 + cos(clock * .09) * .18)
	camera.look_at(Vector3(-9.55, 5.95, 12.58))
	for i in squad.size():
		var member: Array = TEAM[i]
		squad[i].pose(delta, Vector3.ZERO, true, false, false, member[4] + sin(clock * .35 + i) * .035, member[3], 0.0)
