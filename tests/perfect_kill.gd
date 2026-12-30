extends SceneTree
## godot --headless --fixed-fps 60 --path . --script res://tests/perfect_kill.gd
## The Perfect medal: the fewest headshots that kill from full shield and health, with nothing else in between.

const Game = preload("res://main.gd")
const Pilot = preload("res://player.gd")
const Matches = preload("res://match_options.gd")
var failures: Array[String] = []
var game: Game
var me: Pilot
var foe: Pilot

func _initialize() -> void:
	run.call_deferred()

func expect(ok: bool, message: String) -> void:
	if not ok: failures.append(message)

func ready_up(gun: String) -> void:
	await physics_frame
	if foe.ragdoll:
		foe.ragdoll.free()
		foe.ragdoll = null
	# High above the map, so nothing is in the way.
	me._spawn(Vector3(0,200,10),0)
	foe._spawn(Vector3(0,200,0),PI)
	me.team = -1
	foe.team = -1
	game.round_end = 0
	me.hud.clear_kills()
	me.equip(gun)
	me.ammo[gun] = Pilot.CAPACITY[gun]
	await physics_frame
	await physics_frame

## Fires one round at the "head", the "body" or a "miss".
func fire(at: String) -> void:
	var height: float = {"head": foe.capsule.height*.9, "body": foe.body_shape.position.y, "miss": 6.0}[at]
	var line := foe.global_position+Vector3.UP*height-me.eye()
	me.pitch = atan2(line.y,Vector2(line.x,line.z).length())
	me.camera.rotation.x = me.pitch
	me.camera.force_update_transform()
	me.fire_round()

func fire_all(at: String, count: int) -> void:
	for i in count: fire(at)

func medal() -> bool:
	return me.hud.medal_queue.any(func(won): return won.title == "PERFECT")

func run() -> void:
	game = Game.new()
	root.add_child(game)
	game._host("Perfect test",2,Matches.ORIGINAL,"Death Match",1)
	me = game.actors.get_node("1")
	for actor in game.actors.get_children():
		actor.set_physics_process(false)
		if actor != me: foe = actor
	game.set_physics_process(false)
	game.set_process(false)

	for test in [["br",11],["pistol",7]]:
		var gun: String = test[0]
		var fewest: int = test[1]
		await ready_up(gun)
		fire_all("head",fewest-1)
		expect(foe.alive,"%s killed in under %d headshots" % [gun,fewest])
		fire("head")
		expect(not foe.alive and medal(),"%s: no medal for %d headshots" % [gun,fewest])

		await ready_up(gun)
		fire("miss")
		fire_all("head",fewest)
		expect(not foe.alive and medal(),"%s: a miss before the first hit cost the medal" % gun)

		await ready_up(gun)
		fire_all("head",2)
		fire("miss")
		fire_all("head",fewest-2)
		expect(not foe.alive and not medal(),"%s: medal in spite of a miss" % gun)

		await ready_up(gun)
		fire("body")
		fire_all("head",fewest)
		expect(not foe.alive and not medal(),"%s: medal in spite of a body shot" % gun)

		await ready_up(gun)
		foe.hurt(30,foe.peer_id,"frag_grenade")
		fire_all("head",fewest)
		expect(not foe.alive and not medal(),"%s: medal for a weakened enemy" % gun)

		await ready_up(gun)
		fire_all("head",2)
		foe.hurt(30,foe.peer_id,"frag_grenade")
		fire_all("head",fewest-2)
		expect(not foe.alive and not medal(),"%s: medal with help" % gun)

		# The last blow has to come from the same gun.
		await ready_up(gun)
		fire_all("head",fewest-1)
		foe.hurt(70,me.peer_id,"melee")
		expect(not foe.alive and not medal(),"%s: medal for a beatdown" % gun)

	await ready_up("pistol")
	fire_all("head",3)
	me.equip("br")
	me.ammo.br = 36
	fire_all("head",10)
	expect(not foe.alive and not medal(),"medal for two guns")

	await ready_up("smg")
	fire_all("head",12)
	expect(not foe.alive and not medal(),"medal for the SMG")

	game._leave()
	game.queue_free()
	await process_frame
	for failure in failures: printerr(failure)
	print("Perfect kill ","passed" if failures.is_empty() else "failed")
	quit(int(not failures.is_empty()))
