extends Node3D
## The scene behind the main menu: a fireteam on the arena's Overlook, under a slowly drifting camera.

const Arena = preload("res://the_arena.gd")
const Soldier = preload("res://player/soldier.gd")
const Models = preload("res://player/models.gd")
# Colour, feet, heading, weapon, look, low ready.
const TEAM := [
	[Color("#56769a"), Vector3(-.7, 0, .1), 1.95, "br", -.115, .89],
	[Color("#a24a32"), Vector3(.6, 0, 1.0), 1.45, "sniper", -.045, .25],
	[Color("#56769a"), Vector3(2.4, 0, .24), 1.1, "shotgun", 0.0, 0.0],
]

## Where the team stands. It and the camera are placed around this point.
const PLACE := Vector3(-5.2, 6, -18.4)
const HEADING := -1.4

var stage := Node3D.new()
var camera := Camera3D.new()
var squad: Array[Node3D] = []
var clock := 0.0

func _ready() -> void:
	add_child(Arena.new())
	stage.position = PLACE
	stage.rotation.y = HEADING
	add_child(stage)
	for member: Array in TEAM:
		var unit := Soldier.new()
		unit.build(member[0], false)
		unit.position = member[1]
		unit.rotation.y = member[2]
		stage.add_child(unit)
		unit.weapon_mount.add_child(Models.gun(member[3], false))
		unit.breath = squad.size() * 1.9
		unit.low_ready = member[5]
		squad.append(unit)
	camera.fov = 46
	stage.add_child(camera)
	camera.make_current()
	_process(0.0)

func _process(delta: float) -> void:
	clock += delta
	camera.position = Vector3(-4.0 + sin(clock * .11) * .22, 1.25 + sin(clock * .17) * .07, .8 + cos(clock * .09) * .18)
	camera.look_at(stage.to_global(Vector3(-.35, 1.15, -.82)))
	for i in squad.size():
		var member: Array = TEAM[i]
		squad[i].pose(delta, Vector3.ZERO, true, 0.0, false, member[4] + sin(clock * .35 + i) * .035, member[3], 0.0)
