extends SceneTree
## godot --headless --fixed-fps 60 --path . --script res://tests/vehicles.gd
## Driving, riding, shooting and wrecking the vehicles on Copperhead, and a guest at the wheel over the network.

const Game = preload("res://main.gd")
const Vehicle = preload("res://vehicles/vehicle.gd")
const Ground = preload("res://canyon/terrain.gd")
const BotBrain = preload("res://bots.gd")
const TEAMS := "Team Death Match"
var failures: Array[String] = []
var game: Game
var me
var truck

func _initialize() -> void:
	run.call_deferred()

func expect(condition: bool, message: String) -> void:
	if not condition: failures.append(message)

func ticks(count: int) -> void:
	for i in count: await physics_frame

func bot(number: int):
	var p = game.actors.get_node(str(-number))
	for child in p.get_children():
		if child is BotBrain: child.set_physics_process(false)
	return p

## Puts someone down somewhere, on their feet and healthy.
func place(p, at: Vector3, yaw := 0.0) -> void:
	if p.ride: game.fleet.leave(p)
	p._spawn(at,yaw,p.travel_revision+1)
	game.respawns.erase(p.peer_id)

func put(v, at: Vector3, yaw: float) -> void:
	v.global_transform = Transform3D(Basis(Vector3.UP,yaw),at)
	v.linear_velocity = Vector3.ZERO
	v.angular_velocity = Vector3.ZERO
	v.wake()

## Back on its pad, whole and empty.
func fresh() -> void:
	for v in game.fleet.list:
		for seat in v.riders.size():
			if v.rider(seat): game.fleet.leave(v.rider(seat))
		v.struck.clear()
		game.fleet._bring_home(v)
	await ticks(2)

func open_match(map: String, rules: String, bots: int) -> void:
	game = Game.new()
	root.add_child(game)
	game._open_match(OfflineMultiplayerPeer.new(),8,map,rules,bots,"Normal",{})
	await ticks(10)
	me = game.actors.get_node("1")
	for i in bots: bot(i+1)

## Everything stays put until someone drives it, and both teams have the same.
func check_pads() -> void:
	var fleet = game.fleet
	expect(fleet.list.size() >= 2 and fleet.list.size()%2 == 0,"The teams do not have the same vehicles")
	for i in fleet.list.size()/2:
		var a = fleet.list[i]
		var b = fleet.list[i+fleet.list.size()/2]
		expect(a.get_script() == b.get_script() and Vector2(a.home.origin.x+b.home.origin.x,a.home.origin.z+b.home.origin.z).length() < .01,"Pad %d has no twin" % i)
	for v in fleet.list:
		expect(v.freeze and v.global_position.distance_to(v.home.origin) < .05,"%s %d moved by itself" % [v.title,v.index])
		var query := PhysicsShapeQueryParameters3D.new()
		var room := BoxShape3D.new()
		room.size = v.hull.size+Vector3(1.5,1.0,1.5)
		query.shape = room
		query.transform = v.home.translated_local(Vector3.UP*.9)
		query.collision_mask = 1
		expect(v.get_world_3d().direct_space_state.intersect_shape(query).is_empty(),"%s %d is parked against something" % [v.title,v.index])
		for other in fleet.list: expect(other == v or other.home.origin.distance_to(v.home.origin) > 3.0,"Two pads are too close")

func check_boarding() -> void:
	var fleet = game.fleet
	for seat in truck.seats.size():
		place(me,truck.global_transform*Vector3([-1.9,1.9,0][seat],0,[-.2,-.2,3.2][seat])+Vector3.UP*.3)
		await ticks(8)
		var offer: Array = fleet.offer(me)
		expect(not offer.is_empty() and offer[1] == seat,"Seat %d is not offered beside it: %s" % [seat,offer])
		game._take(1)
		await ticks(3)
		expect(me.ride == truck and me.seat == seat and truck.riders[seat] == 1,"Seat %d cannot be taken" % seat)
		expect(me.global_position.distance_to(truck.seat_pose(seat).origin) < .05,"Not in the seat")
		expect(me.hands_free() == (seat == 1),"Wrong hands in seat %d" % seat)
		game._take(1)
		await ticks(3)
		expect(me.ride == null and truck.riders[seat] == 0,"Cannot get out of seat %d" % seat)
		expect(truck.distance_to(me.global_position+Vector3.UP*.9) > .3 and me.global_position.distance_to(truck.global_position) < 4.0,"Let out in a bad place: %s" % me.global_position)
		expect(not me.test_move(me.global_transform.translated(Vector3.UP*.08),Vector3.UP*.01),"Let out inside something")
	# Round the seats with one key, past whoever is there.
	fleet.sit(me,truck,0)
	fleet.sit(bot(2),truck,1)
	me.perform_action("crouch")
	expect(me.seat == 2,"Did not move on to the free seat")
	me.perform_action("crouch")
	expect(me.seat == 0,"Did not come round to the wheel")
	var foe = bot(1)
	place(foe,truck.global_transform*Vector3(0,0,3.3)+Vector3.UP*.3)
	await ticks(4)
	expect(foe.team != me.team and fleet.offer(foe).is_empty(),"The other side may climb in")
	game._take(-2)
	expect(bot(2).ride == truck,"A bot's habit of taking things threw it out")
	await fresh()

## Level ground, hills and corners, flat out.
func check_driving() -> void:
	game.fleet.sit(me,truck,0)
	var yaw := [-PI*.5]
	var push := [1.0]
	var held := [0]
	me.autopilot = func() -> void:
		me.wish = Vector2(0,-push[0])
		me.flags = held[0]
		me.rotation.y = yaw[0]
	var from: Vector3 = truck.global_position
	await ticks(100)
	expect(truck.linear_velocity.length() > 10.0,"Slow to get going: %.1f m/s" % truck.linear_velocity.length())
	expect(truck.global_position.x-from.x > 8.0 and absf(truck.global_position.z-from.z) < 2.0,"Does not go where the driver looks")
	# Stops from speed.
	push[0] = 0.0
	held[0] = Vehicle.BOOST
	await ticks(150)
	expect(truck.linear_velocity.length() < 1.0,"The brake does not hold: %.1f m/s" % truck.linear_velocity.length())
	put(truck,Ground.on(-30,-6)+Vector3.UP*.8,-PI*.5)
	# A lap around the middle, steering at one mark after another. It never ends up on its roof.
	held[0] = 0
	push[0] = 1.0
	var top := 0.0
	var worst := 1.0
	for mark: Vector3 in [Ground.on(-22,-4),Ground.on(-6,-8),Ground.on(4,8),Ground.on(-7,9),Ground.on(-4,-7),Ground.on(-22,-4),Ground.on(-32,-7)]:
		var arrived := false
		for i in 900:
			var to: Vector3 = mark-truck.global_position
			if Vector2(to.x,to.z).length() < 6.0:
				arrived = true
				break
			yaw[0] = atan2(-to.x,-to.z)
			# Like anyone would, slower the sharper the turn.
			var bend := absf(angle_difference(truck.global_rotation.y,yaw[0]))
			push[0] = 1.0 if truck.linear_velocity.length() < lerpf(13.0,5.0,minf(bend,1.0)) else 0.0
			await physics_frame
			top = maxf(top,truck.linear_velocity.length())
			worst = minf(worst,truck.global_basis.y.y)
		expect(arrived,"Never reached %s: stuck at %s" % [mark,truck.global_position])
		if not arrived: break
	expect(worst > .55,"Tipped over on an ordinary drive: %.2f" % worst)
	expect(me.alive and me.ride == truck,"The driver fell out")
	# Backing up turns the nose the same way round.
	put(truck,Ground.on(-76,3.5)+Vector3.UP*.8,-PI*.5)
	await ticks(20)
	yaw[0] = -PI*.5+.5
	push[0] = -1.0
	await ticks(90)
	expect(truck.linear_velocity.dot(-truck.global_basis.z) < -2.0 and truck.global_rotation.y > -PI*.5+.1,"Backs up the wrong way")
	me.autopilot = Callable()
	await fresh()

func check_gun() -> void:
	var foe = bot(1)
	game.fleet.sit(me,truck,2)
	place(foe,Ground.on(-50,3)+Vector3.UP*.1)
	await ticks(5)
	var fire := [true]
	me.autopilot = func() -> void:
		var to: Vector3 = foe.chest()-truck.pivot(2,truck.global_transform)
		me.rotation.y = atan2(-to.x,-to.z)
		me.pitch = asin(to.normalized().y)
		me.flags = me.S_SHOOT if fire[0] else 0
	var took := 0
	while foe.alive and took < 600:
		await physics_frame
		took += 1
	expect(not foe.alive and foe.death_cause == "turret","The guns did not kill at 28 m")
	expect(took > 60 and took < 260,"Time to kill with the guns: %.1f s" % (took/60.0))
	expect(game.scores[1] >= 1,"The gunner got nothing for it")
	# Not through a friend, nor the gunner's own truck.
	var friend = bot(2)
	game.fleet.sit(friend,truck,0)
	place(foe,Ground.on(-60,truck.global_position.z)+Vector3.UP*.1)
	await ticks(90)
	expect(friend.shield == 80 and truck.hp == truck.full_hp,"The guns hit their own truck")
	me.autopilot = Callable()
	# The passenger can use a rifle, past the hull they sit in.
	place(foe,Ground.on(-60,truck.global_position.z)+Vector3.UP*.1)
	game.fleet.sit(me,truck,1)
	await ticks(30)
	me.autopilot = func() -> void:
		var to: Vector3 = foe.chest()-me.eye()
		me.rotation.y = atan2(-to.x,-to.z)
		me.pitch = asin(to.normalized().y)
		me.flags = me.S_SHOOT
	await ticks(150)
	expect(foe.shield < 40 or not foe.alive,"The passenger's rifle does nothing")
	# And everyone in it can be shot, the driver only from the chest up.
	me.autopilot = Callable()
	place(foe,truck.global_transform*Vector3(-8,0,-.2)+Vector3.UP*.3)
	await ticks(5)
	for victim in [friend,me]:
		var clear: Dictionary = foe.ray(foe.eye(),victim.chest(),foe.own_bodies())
		expect(clear.get("collider") in [friend,me],"Nothing of a rider shows")
	await fresh()

func check_run_over() -> void:
	var foe = bot(1)
	var friend = bot(2)
	game.fleet.sit(me,truck,0)
	var go := func(victim, speed: float) -> void:
		put(truck,Ground.on(-72,2)+Vector3.UP*.8,-PI*.5)
		place(victim,Ground.on(-64,2)+Vector3.UP*.1)
		await ticks(3)
		truck.linear_velocity = Vector3(speed,0,0)
		await ticks(70)
	me.autopilot = func() -> void:
		me.rotation.y = -PI*.5
		me.wish = Vector2(0,-.4)
	await go.call(foe,15.0)
	expect(not foe.alive and foe.death_cause == "splatter","Full speed does not kill")
	await go.call(friend,15.0)
	expect(friend.alive and friend.shield == 80,"Ran over a teammate")
	me.autopilot = Callable()
	await go.call(foe,3.0)
	expect(foe.alive,"A nudge kills")
	await fresh()

func check_wreck() -> void:
	var foe = bot(1)
	var friend = bot(2)
	game.fleet.sit(friend,truck,1)
	# A teammate's shots do nothing to an occupied truck.
	truck.hurt(100,1,"rocket")
	expect(truck.hp == truck.full_hp,"A teammate damaged it")
	var kills: int = game.stats[foe.peer_id].x
	var rockets := 0
	while truck.fate == 0 and rockets < 6:
		foe.explode(truck.global_transform*Vector3(0,.4,-2.7))
		rockets += 1
		await ticks(20)
	expect(rockets == 2,"Took %d rockets" % rockets)
	expect(not friend.alive and friend.death_cause in ["wreck","rocket"] and friend.ride == null and truck.empty(),"The passenger survived the wreck")
	expect(game.stats[foe.peer_id].x == kills+1,"Nobody got the kill")
	expect(game.fleet.offer(me).is_empty(),"A wreck can be boarded")
	await ticks(int(60*(game.fleet.WRECK_TIME+1)))
	expect(truck.fate == 2 and not truck.body.visible,"The wreck stays")
	await ticks(int(60*(game.fleet.RESPAWN-game.fleet.WRECK_TIME+1)))
	expect(truck.fate == 0 and truck.hp == truck.full_hp and truck.global_position.distance_to(truck.home.origin) < .2,"It never came back")
	# A sticky grenade rides on the hull and does real harm.
	place(me,truck.global_transform*Vector3(-5,0,0)+Vector3.UP*.3)
	await ticks(5)
	var to: Vector3 = truck.global_position-me.eye()
	me.rotation.y = atan2(-to.x,-to.z)
	me.pitch = -.42
	me.grenades = 0
	me.stickies = 2
	me.grenade_cooldown = 0
	me.controls_enabled = true
	me.throw_frag()
	await ticks(40)
	var stuck = me.active_grenades.values()
	expect(stuck.size() == 1 and stuck[0].host == truck,"The sticky did not stick: %s" % [stuck.map(func(s): return [s.host,s.global_position,s.resting,truck.global_transform])])
	await ticks(90)
	expect(truck.hp < truck.full_hp-200,"The sticky did nothing: %.0f" % truck.hp)
	await fresh()

func check_upset() -> void:
	game.fleet.sit(me,truck,0)
	put(truck,Ground.on(-70,2)+Vector3.UP*1.6,0)
	truck.global_basis = Basis(Vector3.BACK,PI*.97)
	await ticks(260)
	expect(me.ride == null and me.alive,"Still in it upside down")
	place(me,truck.global_transform.origin+Vector3(0,0,3.3))
	await ticks(10)
	var offer: Array = game.fleet.offer(me)
	expect(not offer.is_empty() and offer[1] == -1,"No way to turn it over")
	game._take(1)
	await ticks(200)
	expect(truck.global_basis.y.y > .9,"Still on its back: %.2f" % truck.global_basis.y.y)
	# Left alone, it goes home.
	place(me,Ground.on(0,20)+Vector3.UP*.1)
	for n in [1,2,3]: place(bot(n),Ground.on(4*n,24)+Vector3.UP*.1)
	put(truck,Ground.on(-50,2)+Vector3.UP*.8,0)
	await ticks(int(60*(game.fleet.ABANDONED+3)))
	expect(truck.global_position.distance_to(truck.home.origin) < .2,"Nobody fetched it")

## The hover craft: floats, turns to the pilot's eye, slides, boosts, glides and shoots.
func check_wisp() -> void:
	var wisp = game.fleet.list.filter(func(v): return v.title == "WISP")[0]
	var foe = bot(1)
	place(me,wisp.global_transform*Vector3(1.9,0,.3)+Vector3.UP*.1)
	await ticks(8)
	var offer: Array = game.fleet.offer(me)
	expect(not offer.is_empty() and offer[0] == wisp and offer[2] == "FLY WISP","The Wisp is not offered beside it: %s" % [offer])
	game.fleet.sit(me,wisp,0)
	var yaw := [-PI*.5]
	var push := [Vector2.ZERO]
	var held := [0]
	me.autopilot = func() -> void:
		me.wish = push[0]
		me.flags = held[0]
		me.rotation.y = yaw[0]
		me.pitch = 0.0
	var high := func() -> float: return wisp.global_position.y-Ground.ground(wisp.global_position.x,wisp.global_position.z)
	put(wisp,Ground.on(-64,-2)+Vector3.UP*1.6,-PI*.5)
	await ticks(120)
	expect(absf(high.call()-wisp.RIDE) < .15 and wisp.linear_velocity.length() < .3,"Does not hang still: %.2f m up at %.2f m/s" % [high.call(),wisp.linear_velocity.length()])
	# Sideways without turning.
	var from: Vector3 = wisp.global_position
	push[0] = Vector2(1,0)
	await ticks(45)
	expect(wisp.global_position.z-from.z > 3.0 and absf(wisp.global_position.x-from.x) < 1.0 and absf(angle_difference(wisp.global_rotation.y,yaw[0])) < .15,"Does not slide: %s" % (wisp.global_position-from))
	push[0] = Vector2(0,-1)
	put(wisp,Ground.on(-71.5,2)+Vector3.UP*.8,-PI*.5)
	await ticks(90)
	var cruise: float = wisp.linear_velocity.length()
	expect(cruise > 17.0 and cruise < 22.0,"Flies at %.1f m/s" % cruise)
	put(wisp,Ground.on(-71.5,2)+Vector3.UP*.8,-PI*.5)
	held[0] = Vehicle.BOOST|me.S_SHOOT
	await ticks(75)
	expect(wisp.linear_velocity.length() > cruise+3.0,"Boosting is no faster: %.1f m/s" % wisp.linear_velocity.length())
	# At speed its own pilot once held it back.
	var at: Vector3 = wisp.global_position
	await ticks(10)
	expect(wisp.global_position.distance_to(at) > wisp.linear_velocity.length()*.13,"Held back: %.1f m in ten ticks at %.1f m/s" % [wisp.global_position.distance_to(at),wisp.linear_velocity.length()])
	expect(wisp.bolts.is_empty(),"The guns work while boosting")
	# Round the middle, at a good pace, over the mounds. It never lands on its back or digs in.
	held[0] = 0
	var worst := 1.0
	var lowest := INF
	put(wisp,Ground.on(-30,-6)+Vector3.UP*.8,-PI*.5)
	for mark: Vector3 in [Ground.on(-22,-4),Ground.on(-6,-8),Ground.on(4,8),Ground.on(-7,9),Ground.on(-4,-7),Ground.on(-22,-4),Ground.on(-32,-7)]:
		var arrived := false
		for i in 600:
			var to: Vector3 = mark-wisp.global_position
			if Vector2(to.x,to.z).length() < 6.0:
				arrived = true
				break
			yaw[0] = atan2(-to.x,-to.z)
			# It drifts wide of a turn taken too fast, like any pilot would learn.
			push[0] = Vector2(0,-1 if wisp.linear_velocity.length() < 9.0 or wisp.linear_velocity.normalized().dot(Vector3(to.x,0,to.z).normalized()) > .9 else 0)
			await physics_frame
			worst = minf(worst,wisp.global_basis.y.y)
			lowest = minf(lowest,high.call())
		expect(arrived,"The Wisp never reached %s: stuck at %s" % [mark,wisp.global_position])
		if not arrived: break
	expect(worst > .5 and lowest > .2,"A rough ride: leaned to %.2f, %.2f m off the ground" % [worst,lowest])
	# Bolts take time to arrive, and then they hurt.
	push[0] = Vector2.ZERO
	put(wisp,Ground.on(-76,3)+Vector3.UP*.8,-PI*.5)
	place(foe,Ground.on(-50,3)+Vector3.UP*.1)
	await ticks(20)
	me.autopilot = func() -> void:
		me.wish = Vector2.ZERO
		var to: Vector3 = foe.chest()-wisp.pivot(0,wisp.global_transform)
		me.rotation.y = atan2(-to.x,-to.z)
		me.pitch = asin(to.normalized().y)
		me.flags = me.S_SHOOT
	await ticks(12)
	expect(foe.shield == 80,"The bolts got there at once")
	var took := 12
	while foe.alive and took < 600:
		await physics_frame
		took += 1
	expect(not foe.alive and foe.death_cause == "plasma" and took > 60 and took < 260,"Time to kill with the Wisp: %.1f s" % (took/60.0))
	# Shot down, it falls.
	me.autopilot = Callable()
	put(wisp,Ground.on(-70,3)+Vector3.UP*.8,0)
	var shots := 0
	while wisp.fate == 0 and shots < 60:
		wisp.hurt(game.fleet.DENT.turret,foe.peer_id,"turret")
		shots += 1
	expect(shots > 20 and shots < 40 and not me.alive,"Took %d rounds" % shots)
	await ticks(200)
	wisp.global_position.y += 3.0
	wisp.linear_velocity = Vector3.ZERO
	await ticks(60)
	expect(high.call() < 1.6,"The wreck still floats: %.2f m up" % high.call())
	await fresh()

## Bots take the wheel, get where they are going, and man the guns for a human driver.
func check_bots() -> void:
	var fleet = game.fleet
	var hand = bot(2)
	var foe = bot(1)
	var brain = hand.get_children().filter(func(c): return c is BotBrain)[0]
	var away := Ground.on(4,44)+Vector3.UP*.1
	place(me,away)
	place(foe,away+Vector3(3,0,0))
	place(hand,Ground.on(-70,3.5)+Vector3.UP*.1)
	expect(brain.rider != null and brain.rider.roads != null,"Bots have no map to drive by")
	brain.waiting_for_spawn = true
	brain.set_physics_process(true)
	expect(await within(15,func(): return hand.ride != null and hand.seat == 0),"No bot takes the wheel")
	var v = hand.ride
	if v:
		var gone := 0.0
		var last: Vector3 = v.global_position
		for i in 60*25:
			await physics_frame
			gone += v.global_position.distance_to(last)
			last = v.global_position
		expect(gone > 120.0,"A bot only drove %.0f m" % gone)
	# The guns, behind someone else at the wheel.
	brain.set_physics_process(false)
	await fresh()
	place(hand,truck.global_transform*Vector3(2.5,0,5.5)+Vector3.UP*.3)
	place(foe,away)
	brain.rider.rest = 0.0
	# The wheel of an empty one is left to a person who is standing there.
	place(me,truck.global_transform*Vector3(-2.2,0,0)+Vector3.UP*.3)
	brain.waiting_for_spawn = true
	brain.set_physics_process(true)
	await ticks(150)
	expect(hand.ride != truck,"A bot took the truck from under a teammate's nose")
	await fresh()
	place(hand,truck.global_transform*Vector3(2.5,0,5.5)+Vector3.UP*.3)
	brain.waiting_for_spawn = true
	fleet.sit(me,truck,0)
	expect(await within(12,func(): return hand.ride == truck and hand.seat == 2),"No bot mans the gun for a human driver: %s" % [truck.riders])
	place(foe,Ground.on(-52,2)+Vector3.UP*.1)
	expect(await within(12,func(): return not foe.alive),"The bot at the guns hit nothing")
	brain.set_physics_process(false)
	hand.wish = Vector2.ZERO
	hand.flags = 0
	await fresh()

func within(seconds: float, done: Callable) -> bool:
	for i in int(seconds*60):
		if done.call(): return true
		await physics_frame
	return false

func check_flag() -> void:
	game._leave()
	game.free()
	await open_match("Copperhead","Capture the Flag",3)
	truck = game.fleet.list[0]
	game.objectives._pick_up(me,1-me.team)
	game.fleet.sit(me,truck,1)
	await ticks(5)
	me.perform_action("crouch")
	expect(me.seat == 1,"A flag carrier took the wheel")
	expect(game.objectives.carries_flag(1),"Dropped the flag getting in")
	me.hurt(500,-1,"br")
	await ticks(3)
	expect(me.ride == null and truck.empty() and game.objectives.holders[1-me.team] == 0,"The dead keep their seat or the flag")
	# A new round clears every seat.
	game.fleet.sit(bot(1),game.fleet.list[1],0)
	game.round_end = 1
	await ticks(10)
	expect(game.fleet.list.all(func(v): return v.empty()) and bot(1).ride == null and bot(1).alive,"Still seated in a new round")
	game._leave()
	game.free()
	await process_frame
	game = null

# ---- Two machines ------------------------------------------------------------------

func until(done: Callable, seconds := 8.0) -> bool:
	# By the clock on the wall, since that is what the network goes by.
	var end := Time.get_ticks_msec()+int(seconds*1000)
	while Time.get_ticks_msec() < end:
		if done.call(): return true
		await physics_frame
		OS.delay_msec(PACE)
	return false

func open(title: String) -> Game:
	# Each in a world of its own, or they would run into each other.
	var world := SubViewport.new()
	world.name = title+"World"
	world.own_world_3d = true
	root.add_child(world)
	var made := Game.new()
	made.name = title
	set_multiplayer(SceneMultiplayer.new(),NodePath("/root/%sWorld/%s" % [title,title]))
	world.add_child(made)
	return made

## ENet goes by the clock on the wall, and drops packets when a game runs many times faster than that.
const PACE := 10

func steps(count: int) -> void:
	for i in count:
		await physics_frame
		OS.delay_msec(PACE)

func check_network() -> void:
	var host := open("Host")
	var guest := open("Guest")
	host._host("Vehicles",4,"Copperhead",TEAMS,1)
	game = host
	bot(1)
	var v = host.fleet.list[0]
	host.fleet.sit(host.actors.get_node("1"),v,2)
	guest._join("127.0.0.1",Game.PORT)
	if not await until(func(): return guest.connected and guest.teams.size() == 3 and not host.fleet.peers.is_empty()):
		expect(false,"The guest never got in")
		return
	await until(func(): return guest.fleet.list[0].riders[2] == 1,3)
	expect(guest.fleet.list[0].riders[2] == 1 and guest.actors.get_node("1").ride == guest.fleet.list[0],"The guest does not see who was already seated")
	var id := guest.multiplayer.get_unique_id()
	var there = host.actors.get_node(str(id))
	var here = guest.actors.get_node(str(id))
	# Over to the truck on foot, then in with the key.
	there.team = host.actors.get_node("1").team
	here.team = there.team
	there.gate_warp(v.global_transform*Vector3(-1.9,0,-.2),0,there.travel_revision+1)
	for other in host.actors.get_node(str(id)).snapshot_peers: there.gate_warp.rpc_id(other,there.global_position,0,there.travel_revision)
	await steps(20)
	guest._request_pickup.rpc_id(1)
	expect(await until(func(): return here.ride != null and there.ride != null,3),"The guest cannot get in")
	if here.ride == null: return
	var mine = guest.fleet.list[0]
	expect(here.seat == 0 and not mine.freeze and guest.fleet.list[1].freeze,"The guest does not run the truck it drives")
	var aim := [-PI*.5]
	here.autopilot = func() -> void:
		here.wish = Vector2(0,-1)
		here.rotation.y = aim[0]
	var worst := 0.0
	var sudden := 0.0
	var last: Vector3 = mine.global_position
	for i in 420:
		if i == 90: aim[0] = -PI*.5+.5
		if i == 220: aim[0] = -PI*.5-.6
		await physics_frame
		OS.delay_msec(PACE)
		worst = maxf(worst,mine.global_position.distance_to(v.global_position)-mine.linear_velocity.length()*.10)
		sudden = maxf(sudden,(mine.global_position-last).length()-mine.linear_velocity.length()/60.0)
		last = mine.global_position
	expect(v.global_position.distance_to(v.home.origin) > 15.0,"The guest's truck went nowhere: %s" % v.global_position)
	expect(worst < 1.5,"The two machines disagree by %.2f m" % worst)
	expect(sudden < .25,"The guest's view jumps by %.2f m" % sudden)
	expect(there.ride == v and here.ride == mine,"The guest fell out")
	guest._request_pickup.rpc_id(1)
	expect(await until(func(): return here.ride == null and there.ride == null,3),"The guest cannot get out")
	here.autopilot = Callable()
	await steps(90)
	expect(here.global_position.distance_to(there.global_position) < .5,"The guest ends up somewhere else: %s and %s" % [here.global_position,there.global_position])
	expect(mine.freeze and mine.global_position.distance_to(v.global_position) < .8,"The truck the guest left is out of step")
	host.fleet.wreck(v,1)
	await steps(30)
	expect(mine.fate == 1 and mine.empty(),"The guest does not see the wreck")
	guest._leave()
	await steps(10)
	expect(not host.teams.has(id),"The guest is still there")
	host._leave()

func run() -> void:
	# `-- network` runs only the part with two machines.
	if "network" in OS.get_cmdline_user_args():
		await check_network()
		report()
		return
	# `-- bots` only the bots, and `-- wisp` only the hover craft.
	if "bots" in OS.get_cmdline_user_args():
		await open_match("Copperhead",TEAMS,3)
		truck = game.fleet.list[0]
		await check_bots()
		report()
		return
	if "wisp" in OS.get_cmdline_user_args():
		await open_match("Copperhead",TEAMS,3)
		await check_pads()
		await check_wisp()
		report()
		return
	await open_match("Copperhead",TEAMS,3)
	truck = game.fleet.list[0]
	await check_pads()
	await check_boarding()
	await check_driving()
	await check_gun()
	await check_run_over()
	await check_wreck()
	await check_upset()
	await check_wisp()
	await check_bots()
	await check_flag()
	await check_network()
	report()

func report() -> void:
	for message in failures: printerr("FAIL: ",message)
	print("Vehicles: %d failures" % failures.size())
	quit(1 if failures else 0)
