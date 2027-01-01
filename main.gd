extends Node

const Player = preload("res://player.gd")
const Matches = preload("res://match_options.gd")
const Objectives = preload("res://shrines/objectives.gd")
const Hill = preload("res://hill/hill.gd")
const HillStyle = preload("res://hill/hill_style.gd")
const Markers = preload("res://shrines/objective_markers.gd")
const OddballHUD = preload("res://shrines/oddball_hud.gd")
const Shrines = preload("res://four_shrines.gd")
const Arena = preload("res://the_arena.gd")
const Jungle = preload("res://overgrowth/overgrowth.gd")
const Slipstream = preload("res://slipstream.gd")
const Canyon = preload("res://canyon/canyon.gd")
const Menu = preload("res://menu.gd")
const Gamepad = preload("res://player/gamepad.gd")
const Discovery = preload("res://discovery.gd")
const SteamLobby = preload("res://steam.gd")
const BotBrain = preload("res://bots.gd")
const UI = preload("res://look/ui.gd")
const Backdrop = preload("res://look/backdrop.gd")
const Fleet = preload("res://vehicles/fleet.gd")
const Sound = preload("res://player/sound.gd")
const GunFx = preload("res://player/gun_fx.gd")
const PORT := 27660
var menu = Menu.new()
var discovery = Discovery.new()
var steam := SteamLobby.new()
var local_servers: Array = []
var online_servers: Array = []
## The match waiting for Steam to open its lobby.
var pending := {}
## Names by peer, for pilots who have one.
var names := {}
var arena
var backdrop: Node3D
## Flags and the skull, or the hill. Null in modes that only count kills.
var objectives
## The vehicles, on maps that have any.
var fleet: Fleet
var oddball_hud := OddballHUD.new()
var markers := Markers.new()
var announcer := AudioStreamPlayer.new()
var pending_call: AudioStream
var round_announced := false
var actors := Node3D.new()
var teams := {}
var scores := {}
var team_scores := [0, 0]
var respawns := {}
var cooldowns := {}
## Guns lying on the ground, by key: what they are, where, the rounds left and the pad they came from.
var dropped := {}
var drop_serial := 0
const DROP_LIMIT := 40
var slot := 0
var map_name := Matches.ORIGINAL
var mode := ""
## The host's own weapon setup, or empty when the mode decides.
var custom := {}
## The weapons in play, from either of those: see Matches.preset().
var setup := {}
var capacity := 0
var next_bot_id := -1
var bot_difficulty := "Normal"
var connected := false
var round_end := 0
var prompt_in := 0.0
const Scoreboard = preload("res://look/scoreboard.gd")
var board := Scoreboard.new()
const PerfBar = preload("res://look/perf_bar.gd")
var stats := {}
var joining := 0

func _ready() -> void:
	actors.name = "Players"
	add_child(actors)
	add_child(discovery)
	add_child(steam)
	menu.host_requested.connect(_host)
	menu.add_bot_requested.connect(_add_bot)
	menu.remove_bot_requested.connect(_remove_bot)
	menu.bot_difficulty_changed.connect(_set_bot_difficulty)
	menu.join_requested.connect(_join)
	menu.refresh_requested.connect(_refresh_servers)
	menu.lobby_requested.connect(_join_lobby)
	menu.invite_requested.connect(steam.invite)
	menu.leave_requested.connect(_leave)
	discovery.servers_changed.connect(func(found: Array):
		local_servers = found
		menu.set_servers(online_servers + local_servers))
	steam.lobbies_changed.connect(func(found: Array):
		online_servers = found
		menu.set_servers(online_servers + local_servers))
	steam.lobby_hosted.connect(_lobby_hosted)
	steam.lobby_entered.connect(_lobby_entered)
	steam.lobby_failed.connect(_failed)
	steam.invited.connect(_invited)
	steam.overlay_opened.connect(func(): if menu.in_match and not menu.visible: menu.show_pause())
	steam.start()
	menu.online = steam.ready_to_use
	add_child(menu)
	var overlay := CanvasLayer.new()
	overlay.layer = 3
	add_child(overlay)
	# Only players and what they throw move on physics ticks. Everything else already moves every frame.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	markers.game = self
	overlay.add_child(markers)
	overlay.add_child(oddball_hud)
	announcer.volume_db = -3.0
	announcer.finished.connect(_play_pending_call)
	add_child(announcer)
	overlay.add_child(board)
	board.game = self
	board.hide()
	# Above the menus as well, so a video setting's cost shows while it is being changed.
	var readouts := CanvasLayer.new()
	readouts.layer = 60
	add_child(readouts)
	var perf := PerfBar.new()
	perf.steam = steam
	readouts.add_child(perf)
	multiplayer.connected_to_server.connect(_client_connected)
	multiplayer.connection_failed.connect(_failed)
	multiplayer.server_disconnected.connect(_failed)
	multiplayer.peer_disconnected.connect(_peer_left)
	# Both sides compare versions before any game traffic, since builds that differ cannot read each other's.
	multiplayer.auth_callback = _check_version
	multiplayer.auth_timeout = 8.0
	multiplayer.peer_authenticating.connect(func(id: int): multiplayer.send_auth(id,SteamLobby.version().to_utf8_buffer()))
	var args := OS.get_cmdline_user_args()
	if "--host" in args:
		var level := Matches.ORIGINAL
		var rules := ""
		var skill := "Normal"
		for argument in args:
			if argument.begins_with("--bot-difficulty="): skill = argument.trim_prefix("--bot-difficulty=")
			if argument.begins_with("--map="): level = argument.trim_prefix("--map=")
			if argument.begins_with("--mode="): rules = argument.trim_prefix("--mode=")
		if rules.is_empty():
			var modes := Matches.modes(level)
			rules = "Team Death Match" if "--teams" in args and "Team Death Match" in modes else modes[0]
		_host("Test lobby",4,level,rules,3 if "--bots" in args else 0,skill)
	elif "--loopback" in args:
		_join("127.0.0.1", PORT)
	elif steam.ready_to_use:
		var invite := SteamLobby.launch_lobby(OS.get_cmdline_args() + args)
		if invite: _join_lobby(invite)
	if not connected: _show_backdrop()

## The live scene behind the menu exists only while there is no match to show instead.
func _show_backdrop() -> void:
	if backdrop or DisplayServer.get_name() == "headless": return
	backdrop = Backdrop.new()
	add_child(backdrop)

func _hide_backdrop() -> void:
	if not backdrop: return
	remove_child(backdrop)
	backdrop.queue_free()
	backdrop = null

func _world() -> void:
	_hide_backdrop()
	var level: GDScript = {Matches.TEMPLE: Shrines, Matches.JUNGLE: Jungle, Matches.SLIPSTREAM: Slipstream, Matches.CANYON: Canyon}.get(map_name,Arena)
	setup = Matches.preset(mode,level.armory()) if custom.is_empty() else Matches.clean(custom,mode,level.armory())
	arena = level.new()
	arena.name = "Arena"
	arena.layout = setup.pads
	add_child(arena)
	fleet = null
	if not arena.vehicle_spots.is_empty():
		fleet = Fleet.new()
		fleet.name = "Vehicles"
		fleet.setup(arena.vehicle_spots,actors)
		arena.add_child(fleet)
	if mode in ["Capture the Flag","Oddball"]:
		objectives = Objectives.new()
		objectives.name = "Objectives"
		arena.add_child(objectives)
		objectives.configure(mode,actors)
		objectives.point_scored.connect(_objective_point)
		objectives.objective_event.connect(_objective_event)
	elif mode == Matches.HILL:
		objectives = Hill.new()
		objectives.name = "Objectives"
		arena.add_child(objectives)
		objectives.configure(mode,actors)
		objectives.hill_scored.connect(_hill_point)
		objectives.objective_event.connect(_hill_event)

func _host(title: String, size: int, map: String, rules: String, bot_count: int = 0, difficulty: String = "Normal", access: String = "LAN", weapons := {}) -> void:
	if connected or joining:
		return
	if not Matches.valid(map,rules,size):
		menu.set_status("Choose a supported map, mode and lobby size.")
		return
	var listed := rules if weapons.is_empty() else rules+" (custom)"
	if access != "LAN":
		if not steam.ready_to_use:
			menu.set_status("Steam is not running. Start it, or host on the local network.")
			return
		pending = {"title": title, "size": size, "map": map, "rules": rules, "bots": bot_count, "difficulty": difficulty, "weapons": weapons}
		joining = Time.get_ticks_msec() + 15000
		menu.set_status("Opening a Steam lobby…")
		steam.host({"name": title, "map": map, "mode": listed, "players": 1, "bots": 0, "capacity": size},access)
		return
	var peer := ENetMultiplayerPeer.new()
	if peer.create_server(PORT, size - 1) != OK:
		menu.set_status("Could not open UDP port %d." % PORT)
		return
	discovery.advertise({"name": title, "map": map, "mode": listed, "players": 1, "capacity": size, "port": PORT})
	_open_match(peer,size,map,rules,bot_count,difficulty,weapons)

func _lobby_hosted() -> void:
	var plan := pending
	pending = {}
	var peer := steam.make_peer()
	if not peer:
		_failed("Steam could not open the match.")
		return
	joining = 0
	_open_match(peer,plan.size,plan.map,plan.rules,plan.bots,plan.difficulty,plan.weapons)

func _open_match(peer: MultiplayerPeer, size: int, map: String, rules: String, bot_count: int, difficulty: String, weapons: Dictionary) -> void:
	multiplayer.multiplayer_peer = peer
	connected = true
	mode = rules
	custom = weapons
	map_name = map
	capacity = size
	bot_difficulty = difficulty if difficulty in BotBrain.DIFFICULTIES else "Normal"
	menu.host_difficulty = bot_difficulty
	_world()
	_add_peer(1,steam.my_name())
	for i in clampi(bot_count, 0, capacity - 1):
		_add_bot()
	menu.in_lobby = steam.lobby != 0
	menu.enter_match()
	print("Hosted ", mode)

func _join(address: String, port: int) -> void:
	if connected or joining:
		return
	var peer := ENetMultiplayerPeer.new()
	if peer.create_client(address, port) != OK:
		menu.set_status("Check the server address and port.")
		return
	multiplayer.multiplayer_peer = peer
	joining = Time.get_ticks_msec() + 9000
	menu.set_status("Connecting to %s…" % address)

func _refresh_servers() -> void:
	online_servers = []
	discovery.refresh()
	steam.refresh()

func _join_lobby(lobby: int) -> void:
	if connected or joining: return
	joining = Time.get_ticks_msec() + 25000
	menu.set_status("Joining the lobby…")
	steam.join(lobby)

func _lobby_entered() -> void:
	var peer := steam.make_peer()
	if peer: multiplayer.multiplayer_peer = peer
	else: _failed("Steam could not reach the host.")

## An accepted invite replaces whatever the player was doing.
func _invited(lobby: int) -> void:
	if lobby == steam.lobby: return
	if connected or joining: _leave()
	_join_lobby(lobby)

func _check_version(id: int, data: PackedByteArray) -> void:
	var theirs := data.slice(0,64).get_string_from_utf8()
	if theirs == SteamLobby.version(): multiplayer.complete_auth(id)
	# The host lets a mismatch time out, which leaves the other side time to read why.
	elif id == 1: _failed.call_deferred(SteamLobby.mismatch(theirs))

func _client_connected() -> void:
	_request_entry.rpc_id(1,steam.my_name())

@rpc("any_peer", "call_remote", "reliable")
func _request_entry(title := "") -> void:
	if not multiplayer.is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	if teams.has(id):
		return
	if teams.size() >= capacity:
		_remove_bot()
	if teams.size() >= capacity:
		multiplayer.multiplayer_peer.disconnect_peer(id)
		return
	_match_info.rpc_id(id, mode, map_name, custom)
	for existing in teams:
		var p = actors.get_node(str(existing))
		_spawn.rpc_id(id,existing,teams[existing],p.transform,names.get(existing,""))
	for key in arena.random_spots():
		_pickup_kind.rpc_id(id,key,arena.pickup_nodes[key].get_meta("weapon"))
	for key in cooldowns:
		_pickup_visible.rpc_id(id,key,false)
	for key in dropped:
		var gun: Dictionary = dropped[key]
		_show_dropped.rpc_id(id,key,gun.kind,gun.at,gun.normal,gun.yaw,0.0)
	var known := steam.name_of(multiplayer.multiplayer_peer,id)
	_add_peer(id,SteamLobby.clean(title,24) if known.is_empty() else known)
	if objectives: objectives.sync_peer(id)
	_score_update.rpc_id(id,scores,team_scores,round_end > 0,stats)

@rpc("authority", "call_remote", "reliable")
func _match_info(rules: String, level_name: String, weapons := {}) -> void:
	mode = rules
	custom = weapons
	map_name = level_name
	_world()
	print("Loaded ",map_name," / ",mode)
	connected = true
	joining = 0
	menu.in_lobby = steam.lobby != 0
	menu.enter_match()

func _add_peer(id: int, title := "") -> void:
	var team := -1
	if mode in Matches.TEAMS:
		team = 0 if teams.values().count(0) <= teams.values().count(1) else 1
	var start: Transform3D = arena.spawn_transform(team,slot)
	slot += 1
	_spawn.rpc(id,team,start,title)
	scores[id] = 0
	stats[id] = Vector2i.ZERO
	_roster_changed()
	_score_update.rpc(scores,team_scores,round_end > 0,stats)

func _roster_changed() -> void:
	var bots := 0
	for id in teams:
		if id < 0:
			bots += 1
	discovery.info.players = teams.size()
	discovery.info.bots = bots
	steam.publish({"players": teams.size(), "bots": bots})
	menu.set_bot_slots(bots, capacity - teams.size())

# Applies to every bot already in the match and to any added later.
func _set_bot_difficulty(level: String) -> void:
	bot_difficulty = level
	for actor in actors.get_children():
		for brain in actor.get_children():
			if brain is BotBrain:
				brain.set_difficulty(level)

func _add_bot() -> void:
	if not connected or not multiplayer.is_server() or teams.size() >= capacity:
		return
	_add_peer(next_bot_id)
	next_bot_id -= 1

func _remove_bot() -> void:
	if not connected or not multiplayer.is_server():
		return
	for id in teams.keys():
		if id < 0:
			_let_go(id)
			_remove.rpc(id)
			_roster_changed()
			_score_update.rpc(scores,team_scores,round_end > 0,stats)
			return

@rpc("authority", "call_local", "reliable")
func _spawn(id: int, team: int, start: Transform3D, title := "") -> void:
	if teams.has(id):
		return
	if not title.is_empty(): names[id] = title
	teams[id] = team
	var p = Player.new()
	p.name = str(id)
	p.peer_id = id
	p.team = team
	p.transform = start
	p.loadout = setup
	actors.add_child(p)
	if p.hud: p.hud.game = self
	if multiplayer.is_server():
		if id < 0:
			var brain := BotBrain.new()
			brain.arena = arena
			brain.difficulty = bot_difficulty
			p.add_child(brain)
		p.died.connect(_died)
		p.respawn_at(start.origin,start.basis.get_euler().y)
	print("Joined peer ",id)

## Takes a player who is leaving out of whatever they had.
func _let_go(id: int) -> void:
	_leave_guns(id)
	var p = actors.get_node_or_null(str(id))
	if p and p.ride: fleet.leave(p)

func _peer_left(id: int) -> void:
	if connected and multiplayer.is_server() and teams.has(id):
		_let_go(id)
		_remove.rpc(id)
		_roster_changed()
		_score_update.rpc(scores,team_scores,round_end > 0,stats)

@rpc("authority","call_local","reliable")
func _remove(id: int) -> void:
	if connected and multiplayer.is_server() and objectives: objectives.release(id)
	if arena: arena.transit_locks.erase(id)
	var p = actors.get_node_or_null(str(id))
	if p:
		actors.remove_child(p)
		p.queue_free()
	teams.erase(id)
	names.erase(id)
	respawns.erase(id)
	scores.erase(id)
	stats.erase(id)

func _died(id: int,killer: int) -> void:
	if not teams.has(id):
		return
	if objectives: objectives.release(id)
	_leave_guns(id,true)
	respawns[id] = Time.get_ticks_msec() + 2500
	if round_end:
		return
	# Kills and deaths for the scoreboard. Self-inflicted and environmental deaths count only as deaths.
	stats[id] = stats.get(id,Vector2i.ZERO) + Vector2i(0,1)
	if killer != id and stats.has(killer):
		stats[killer] += Vector2i(1,0)
	var cause: String = actors.get_node(str(id)).death_cause
	var shooter = actors.get_node_or_null(str(killer))
	var perfect: bool = shooter != null and shooter.perfect_kill(id,cause)
	if not scores.has(killer) or objectives:
		if scores.has(killer):
			_show_kill.rpc(killer,id,cause,perfect)
		_score_update.rpc(scores,team_scores,false,stats)
		return
	_show_kill.rpc(killer,id,cause,perfect)
	var point := -1 if id == killer else 1
	scores[killer] += point
	if teams[killer] >= 0:
		team_scores[teams[killer]] += point
	if (mode in Matches.FREE_FOR_ALL and scores[killer] >= 25) or team_scores.max() >= 50:
		round_end = Time.get_ticks_msec() + 6000
	_score_update.rpc(scores,team_scores,round_end > 0,stats)

func _objective_point(id: int) -> void:
	if round_end or not scores.has(id): return
	scores[id] += 1
	if mode == "Oddball" and scores[id] == 50:
		_oddball_final_ten.rpc(id)
	if mode == "Capture the Flag":
		team_scores[teams[id]] += 1
	if (mode == "Oddball" and scores[id] >= 60) or (mode == "Capture the Flag" and team_scores[teams[id]] >= 3):
		round_end = Time.get_ticks_msec()+6000
	_score_update.rpc(scores,team_scores,round_end > 0,stats)

## A second alone on the hill is a point for the team, and for everyone who stood there.
func _hill_point(team: int, holders: Array) -> void:
	if round_end: return
	team_scores[team] += 1
	for id: int in holders:
		if scores.has(id): scores[id] += 1
	var goal := Scoreboard.goal(mode)
	if team_scores[team] == goal-10: _hill_final_ten.rpc(team)
	if team_scores[team] >= goal: round_end = Time.get_ticks_msec()+6000
	_score_update.rpc(scores,team_scores,round_end > 0,stats)

## `which` is a team for news about who holds the hill, and a hill for news about where it is.
func _hill_event(kind: String, _actor_id: int, which: int) -> void:
	var ours: bool = teams.get(multiplayer.get_unique_id(),0) == which
	var cue := kind
	match kind:
		"hill_first": oddball_hud.show_event("HILL OPENS IN %d SECONDS" % int(Hill.OPENING),objectives.title(which),HillStyle.COMING)
		"hill_next": oddball_hud.show_event("NEXT HILL MARKED",objectives.title(which),HillStyle.COMING)
		"hill_live": oddball_hud.show_event("HILL OPEN",objectives.title(which),HillStyle.NEUTRAL)
		"hill_taken":
			if ours: oddball_hud.show_event("HILL CONTROLLED","Your team is scoring",OddballHUD.HUD.MINT)
			else:
				oddball_hud.show_event("HILL TAKEN","%s is scoring" % ["Red","Blue"][which],OddballHUD.OPPONENT)
				cue = "hill_lost"
	Sound.play(self,Vector3.ZERO,"hill_next" if kind == "hill_first" else cue,true)

@rpc("authority","call_local","reliable")
func _hill_final_ten(team: int) -> void:
	var ours: bool = teams.get(multiplayer.get_unique_id(),0) == team
	oddball_hud.show_event("10 POINTS TO WIN","Your team is almost there" if ours else "%s is almost there" % ["Red","Blue"][team],
		OddballHUD.HUD.MINT if ours else OddballHUD.OPPONENT)

func _player_name(id: int) -> String:
	if id == multiplayer.get_unique_id():
		return "YOU"
	if id < 0:
		return "Bot %d" % absi(id)
	return names.get(id,"Pilot %d" % id)

@rpc("authority","call_local","reliable")
func _show_kill(killer: int, victim: int, cause: String, perfect := false) -> void:
	var local = actors.get_node_or_null(str(multiplayer.get_unique_id()))
	if not local or not local.hud:
		return
	var voice: AudioStream = local.hud.note_kill(multiplayer.get_unique_id(), killer, victim, _player_name(killer), _player_name(victim), cause, perfect)
	if voice:
		# A rapid chain can advance several tiers while a call is playing. Keep only the latest.
		pending_call = voice
		if not announcer.playing: _play_pending_call()
	local.hud.add_kill(_player_name(killer), _player_name(victim), cause,
			teams.get(killer,-1), teams.get(victim,-1))

func _objective_event(kind: String, actor_id: int, team: int) -> void:
	var local := actor_id == multiplayer.get_unique_id()
	var who := _player_name(actor_id) if actor_id != 0 else ""
	match kind:
		"ball_taken":
			var message := "You are scoring" if local else "%s is scoring" % who
			oddball_hud.show_event("SKULL TAKEN",message,OddballHUD.HUD.MINT if local else OddballHUD.OPPONENT)
		"ball_dropped":
			var message := "You lost possession" if local else "%s lost possession" % who
			oddball_hud.show_event("SKULL DROPPED",message,OddballHUD.BONE)
		"ball_returned":
			oddball_hud.show_event("SKULL RETURNED",arena.skull_place,OddballHUD.BONE)

		_:
			# Blue news is good, amber is bad: judged from the side of whoever is watching.
			var ours: bool = teams.get(multiplayer.get_unique_id(),0) == team
			var good: bool = ours == (kind == "flag_returned")
			var flag := "Your flag" if ours else "Enemy flag"
			var title: String = {"flag_taken": "FLAG TAKEN","flag_dropped": "FLAG DROPPED","flag_returned": "FLAG RETURNED","flag_captured": "FLAG CAPTURED"}[kind]
			if kind == "flag_dropped": good = ours
			oddball_hud.show_event(title,flag if who.is_empty() else "%s  /  %s" % [flag,who],OddballHUD.HUD.MINT if good else OddballHUD.OPPONENT)

@rpc("authority","call_local","reliable")
func _oddball_final_ten(id: int) -> void:
	var local := id == multiplayer.get_unique_id()
	var message := "You have 50 seconds" if local else "%s has 50 seconds" % _player_name(id)
	oddball_hud.show_event("10 SECONDS TO WIN",message,OddballHUD.HUD.MINT if local else OddballHUD.OPPONENT)

func _play_pending_call() -> void:
	if not pending_call: return
	announcer.stream = pending_call
	pending_call = null
	announcer.play()

func _announce_round() -> void:
	pending_call = null
	round_announced = true
	announcer.stream = load(Matches.announcement(mode))
	announcer.play()

var summary := ""

@rpc("authority","call_local","reliable")
func _score_update(values: Dictionary, totals: Array, finished: bool, tallies := {}) -> void:
	if finished:
		round_announced = false
	elif not round_announced and teams.has(multiplayer.get_unique_id()):
		oddball_hud.clear_events()
		_announce_round()
	if round_end and not finished:
		var local = actors.get_node_or_null(str(multiplayer.get_unique_id()))
		if local and local.hud:
			local.hud.clear_kills()
	scores = values.duplicate()
	team_scores = totals.duplicate()
	stats = tallies.duplicate()
	summary = ("ROUND COMPLETE" if finished else mode.to_upper()+("" if custom.is_empty() else " (CUSTOM)")) + "\n"
	if mode in Matches.TEAMS:
		summary += "RED   %d     /     BLUE   %d\n" % totals
	var ranking := values.keys()
	ranking.sort_custom(func(a, b): return values[a] > values[b])
	if finished and mode == "Oddball" and not ranking.is_empty() and values[ranking[0]] >= 60:
		summary = "%s WON ODDBALL\n" % _player_name(ranking[0]).to_upper()
	for id in ranking:
		var who := _player_name(id)
		if teams.get(id,-1) >= 0:
			who = ("RED   " if teams[id] == 0 else "BLUE   ") + who
		summary += "\n%s     %d" % [who,values[id]]
	if not multiplayer.is_server():
		round_end = 1 if finished else 0

func _physics_process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	if joining and now > joining:
		_failed()
	if not connected or not arena:
		return
	var local = actors.get_node_or_null(str(multiplayer.get_unique_id()))
	var active := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if local:
		local.controls_enabled = active and round_end == 0
	if local and local.hud:
		prompt_in -= _delta
		if prompt_in <= 0:
			prompt_in = .12
			var verb := ""
			var carrying: bool = objectives != null and objectives.carries_flag(local.peer_id)
			var key := "" if carrying else _nearby_item(local)
			var board: Array = fleet.offer(local) if fleet and local.alive else []
			if not board.is_empty(): verb = board[2]
			elif local.ride: pass
			elif not carrying and objectives and objectives.flag_near(local) >= 0:
				verb = "TAKE FLAG"
			elif not key.is_empty():
				var kind: String = arena.pickup_nodes[key].get_meta("weapon")
				var title := str(local.hud.NAMES.get(kind,kind.to_upper()))
				if not local.CAPACITY.has(kind): verb = "TAKE "+title
				elif local.inventory.has(kind): verb = "TAKE %s AMMO" % title
				else: verb = "SWAP %s FOR %s" % [local.hud.NAMES[local.weapon],title]
			var press := Gamepad.interact_hint()
			local.hud.weapon_hint = "%s   THROW FLAG" % press if carrying and verb.is_empty() and not local.ride and not press.is_empty() else ""
			local.hud.interaction = ("%s   %s" % [press,verb]) if not verb.is_empty() and not press.is_empty() else ""
	board.visible = active and (round_end > 0 or Input.is_action_pressed("scoreboard"))
	oddball_hud.visible = active and objectives != null and not board.visible
	markers.visible = oddball_hud.visible
	if local and local.hud:
		local.hud.board_open = board.visible
	if oddball_hud.visible: oddball_hud.update_status(self)
	# Not the press that closed a menu, nor one made while it was open.
	var playing: bool = active and local != null and local.had_controls
	var held := Gamepad.held_interact(playing,_delta)
	if playing and (held or Input.is_action_just_pressed("interact")):
		if multiplayer.is_server():
			_take(1)
		else:
			_request_pickup.rpc_id(1)
	if not multiplayer.is_server():
		return
	for id in teams:
		if id < 0:
			actors.get_node(str(id)).controls_enabled = round_end == 0
	if not round_end:
		arena.transit_tick(get_tree().get_nodes_in_group("arena_players"),now)
		if objectives: objectives.tick(_delta)
		_gather_supplies()
	if round_end and now >= round_end:
		if objectives:
			objectives.reset_state()
			objectives.broadcast()
		arena.transit_locks.clear()
		team_scores = [0,0]
		for key in cooldowns:
			_pickup_visible.rpc(key,true)
		cooldowns.clear()
		for key in arena.random_spots(): _redraw(key)
		for key in dropped.keys(): _forget_dropped(key)
		if fleet: fleet.reset()
		for id in teams:
			scores[id] = 0
			stats[id] = Vector2i.ZERO
			respawns[id] = now
		_score_update.rpc(scores,team_scores,false,stats)
		round_end = 0
	for id in respawns.keys():
		if now >= respawns[id] and not round_end:
			var start: Transform3D = arena.spawn_transform(teams[id],slot)
			slot += 1
			actors.get_node(str(id)).respawn_at(start.origin,start.basis.get_euler().y)
			respawns.erase(id)
	for key in cooldowns.keys():
		if now >= cooldowns[key]:
			# A sword never runs out, so its pad waits until the last one is gone. In a custom match the host's timer rules.
			if custom.is_empty() and arena.pickup_nodes[key].get_meta("weapon") == "sword" and _sword_about(): continue
			cooldowns.erase(key)
			if arena.pickup_nodes[key].has_meta("random"): _redraw(key)
			_pickup_visible.rpc(key,true)

@rpc("any_peer","call_remote","reliable")
func _request_pickup() -> void:
	if multiplayer.is_server():
		_take(multiplayer.get_remote_sender_id())

func _take(id: int) -> void:
	if round_end or not teams.has(id) or respawns.has(id):
		return
	var p = actors.get_node(str(id))
	if not p.alive: return
	if p.ride:
		if id > 0: fleet.leave(p)
		return
	if fleet and id > 0 and fleet.board(p): return
	# With a flag in hand the key puts it down, and otherwise a flag comes before any gun.
	if objectives:
		if objectives.carries_flag(id):
			if id > 0: objectives.release(id,true)
			return
		if objectives.grab(p): return
	var nearest := _nearby_item(p)
	if nearest.is_empty(): return
	var kind: String = arena.pickup_nodes[nearest].get_meta("weapon")
	var swapping: bool = p.CAPACITY.has(kind) and not p.inventory.has(kind)
	# Bots hang on to their rifle and give up the sidearm.
	if swapping and id < 0 and p.weapon == "br": p.equip(p.inventory[1] if p.inventory[0] == "br" else p.inventory[0])
	var held: String = p.weapon
	if not _collect_item(p,nearest,kind): return
	# The gun that was in hand is left in its place.
	if swapping: _drop_gun(id,held)

func _collect_item(p, key: String, kind: String) -> bool:
	if dropped.has(key):
		var left: int = p.take_dropped(kind,dropped[key].rounds)
		if left < 0: return false
		if left > 0: dropped[key].rounds = left
		else: _forget_dropped(key)
	elif p.take_item(kind): _use_pad(key)
	else: return false
	return true

func _use_pad(key: String) -> void:
	cooldowns[key] = Time.get_ticks_msec()+int(arena.pickup_nodes[key].get_meta("respawn",18))*1000
	_pickup_visible.rpc(key,false)

## Running over supplies can refill either slot, but never changes the gun in hand.
func _gather_supplies() -> void:
	for p in actors.get_children():
		if not p.is_in_group("arena_players") or not p.alive or p.ride: continue
		# Collecting the last round removes the drop from pickup_nodes.
		for key: String in arena.pickup_nodes.keys():
			var item: Node3D = arena.pickup_nodes[key]
			if not item.visible: continue
			var gap: Vector3 = item.position-p.position
			if gap.y < -.3 or gap.y > 1.9 or Vector2(gap.x,gap.z).length() > 1.15: continue
			var kind: String = item.get_meta("weapon")
			if kind in ["frags","stickies"]:
				if p.grenades_full(kind): continue
			elif not Player.special(kind) or not p.inventory.has(kind) or p.reserve[kind] >= p.CAPACITY[kind]*3:
				continue
			if _can_reach(p,item): _collect_item(p,key,kind)

## Everything special a player had stays where they died or left. Someone already dead has dropped it before.
func _leave_guns(id: int, died := false) -> void:
	var p = actors.get_node_or_null(str(id))
	if not p or not (p.alive or died): return
	var side := 0.0
	for kind: String in p.droppable():
		_drop_gun(id,kind,side)
		side += .7

## Leaves one gun on the ground under a player, with the rounds it has left. An empty one is gone.
func _drop_gun(id: int, kind: String, side := 0.0) -> void:
	var p = actors.get_node_or_null(str(id))
	if not p or not arena or (kind != "sword" and p.rounds_left(kind) <= 0): return
	var space: PhysicsDirectSpaceState3D = arena.get_world_3d().direct_space_state
	var from: Vector3 = p.global_position+Vector3.UP*.9
	var beside: Vector3 = from+p.global_basis.x*side
	if side > 0 and space.intersect_ray(PhysicsRayQueryParameters3D.create(from,beside,1)).is_empty() \
			and not space.intersect_ray(PhysicsRayQueryParameters3D.create(beside,beside+Vector3.DOWN*2,1)).is_empty(): from = beside
	var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(from,from+Vector3.DOWN*40,1))
	# Someone who fell off the map takes the gun with them.
	if hit.is_empty(): return
	# Far more than a match needs. It only stops an endless pile from slowing everyone down. Starting weapons go first.
	while dropped.size() >= DROP_LIMIT:
		var plain := dropped.keys().filter(func(gun): return not Player.special(dropped[gun].kind))
		_forget_dropped((plain if not plain.is_empty() else dropped.keys())[0])
	drop_serial += 1
	var key := "dropped_%d" % drop_serial
	var yaw: float = p.rotation.y+drop_serial*1.9
	dropped[key] = {"kind": kind,"at": hit.position,"normal": hit.normal,"yaw": yaw,"rounds": p.rounds_left(kind)}
	_show_dropped.rpc(key,kind,hit.position,hit.normal,yaw,from.distance_to(hit.position))

func _forget_dropped(key: String) -> void:
	dropped.erase(key)
	_hide_dropped.rpc(key)

func _sword_about() -> bool:
	for gun: Dictionary in dropped.values():
		if gun.kind == "sword": return true
	return actors.get_children().any(func(p): return p.is_in_group("arena_players") and p.alive and p.inventory.has("sword"))

@rpc("authority","call_local","reliable")
func _show_dropped(key: String, kind: String, at: Vector3, normal: Vector3, yaw: float, fall: float) -> void:
	if arena: arena.add_dropped(key,kind,at,normal,yaw,fall)

@rpc("authority","call_local","reliable")
func _hide_dropped(key: String) -> void:
	if arena: arena.remove_dropped(key)

func _can_reach(p, item: Node3D) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(p.body_shape.global_position,item.global_position,1)
	return arena.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

func _nearby_item(p) -> String:
	var nearest := ""
	var best := 2.6
	var center: Vector3 = p.position + Vector3.UP*p.body_shape.position.y
	for key in arena.pickup_nodes:
		var item: Node3D = arena.pickup_nodes[key]
		var distance := center.distance_to(item.position)
		if not item.visible or distance >= best: continue
		if not _can_reach(p,item): continue
		var kind: String = item.get_meta("weapon")
		if p.grenades_full(kind): continue
		if p.inventory.has(kind) and p.reserve[kind] >= p.CAPACITY[kind]*3: continue
		# Bots keep a special gun until it is spent, or two of them on the ground would be swapped forever.
		if p.peer_id < 0 and p.CAPACITY.has(kind) and (not Player.special(kind) or not p.droppable().is_empty()): continue
		nearest = key
		best = distance
	return nearest

@rpc("authority","call_local","reliable")
func _pickup_visible(key: String, available: bool) -> void:
	if arena:
		arena.set_pickup_available(key,available)

## Puts another gun on a random spot.
func _redraw(key: String) -> void:
	_pickup_kind.rpc(key,Matches.GUNS.pick_random())

@rpc("authority","call_local","reliable")
func _pickup_kind(key: String, kind: String) -> void:
	if arena: arena.set_pickup_kind(key,kind)

func _failed(reason := "Connection lost or server unavailable.") -> void:
	_leave()
	menu.show_browser()
	menu.set_status(reason)

func _leave() -> void:
	connected = false
	joining = 0
	pending = {}
	custom = {}
	discovery.stop()
	if multiplayer.multiplayer_peer:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	steam.leave()
	menu.in_lobby = false
	for id in teams.keys():
		_remove(id)
	GunFx.clear(actors)
	if arena:
		remove_child(arena)
		arena.queue_free()
		arena = null
	fleet = null
	objectives = null
	oddball_hud.clear_events()
	oddball_hud.hide()
	markers.hide()
	pending_call = null
	announcer.stop()
	round_announced = false
	scores.clear()
	stats.clear()
	cooldowns.clear()
	dropped.clear()
	respawns.clear()
	team_scores = [0,0]
	round_end = 0
	slot = 0
	next_bot_id = -1
	board.hide()
	_show_backdrop()
	menu.show_home()
