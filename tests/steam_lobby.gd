extends SceneTree
## godot --headless --path . --script res://tests/steam_lobby.gd
## Lobbies, names and the version check, with a stand-in for Steam and ENet in place of its relay.

const Game = preload("res://main.gd")
const SteamLobby = preload("res://steam.gd")
const PORT := 27670

class FakeSteam extends RefCounted:
	signal lobby_created(result: int, id: int)
	signal lobby_joined(id: int, permissions: int, locked: bool, response: int)
	signal lobby_match_list(found: Array)
	signal join_requested(id: int, friend: int)
	signal overlay_toggled(active: bool, by_user: bool, app: int)
	static var data := {}
	var persona := ""
	var left := []
	var made := []
	var joined := []
	func run_callbacks() -> void: pass
	func steamShutdown() -> void: pass
	func getPersonaName() -> String: return persona
	func getFriendPersonaName(_id: int) -> String: return persona
	func createLobby(type: int, size: int) -> void: made.append([type,size])
	func joinLobby(id: int) -> void: joined.append(id)
	func leaveLobby(id: int) -> void: left.append(id)
	func setLobbyData(id: int, key: String, value: String) -> bool:
		data.get_or_add(id,{})[key] = value
		return true
	func getLobbyData(id: int, key: String) -> String: return data.get(id,{}).get(key,"")

class FakeLobby extends "res://steam.gd":
	func make_peer() -> MultiplayerPeer:
		var peer := ENetMultiplayerPeer.new()
		var result := peer.create_server(PORT,3) if hosting else peer.create_client("127.0.0.1",PORT)
		return peer if result == OK else null

var failures: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func expect(ok: bool, message: String) -> void:
	if not ok: failures.append(message)

func open(title: String, persona: String) -> Game:
	var game := Game.new()
	game.name = title
	set_multiplayer(SceneMultiplayer.new(),NodePath("/root/"+title))
	game.steam.free()
	game.steam = FakeLobby.new()
	root.add_child(game)
	var api := FakeSteam.new()
	api.persona = persona
	game.steam.attach(api)
	return game

func until(done: Callable, seconds := 6.0) -> bool:
	var end := Time.get_ticks_msec() + int(seconds*1000)
	while Time.get_ticks_msec() < end:
		if done.call(): return true
		await process_frame
	return false

func run() -> void:
	expect(SteamLobby.launch_lobby(["+connect_lobby","123"]) == 123,"Invite in launch arguments")
	expect(SteamLobby.launch_lobby(["+connect_lobby"]) == 0 and SteamLobby.launch_lobby(["+connect_lobby","x"]) == 0,"Broken launch arguments")
	expect(SteamLobby.clean("  A\nB\tC  ",24) == "ABC" and SteamLobby.clean("x".repeat(90),24).length() == 24,"Name cleaning")

	var host := open("Host","Ann\nHost")
	var api: FakeSteam = host.steam.api
	host._host("Friday",4,"The Arena","Death Match",1,"Normal","Friends only")
	expect(api.made == [[1,4]] and not host.connected,"Asked Steam for a friends lobby")
	# Giving up before Steam answers must not leave a lobby or start a match.
	host._leave()
	api.lobby_created.emit(1,50)
	expect(api.left == [50] and not host.connected,"Late lobby was abandoned")
	host._host("Friday",4,"The Arena","Death Match",1,"Normal","Public")
	api.lobby_created.emit(2,0)
	expect(not host.connected and host.joining == 0,"Refused lobby")
	host._host("Friday",4,"The Arena","Death Match",1,"Normal","Public")
	api.lobby_created.emit(1,51)
	api.lobby_joined.emit(51,0,false,1)
	expect(host.connected and host.menu.in_lobby and host.steam.lobby == 51,"Match opened in its lobby")
	var info: Dictionary = FakeSteam.data[51]
	expect(info.name == "Friday" and info.players == "2" and info.bots == "1" and info.capacity == "4","Lobby listing")

	var guest := open("Guest","Bea")
	var theirs: FakeSteam = guest.steam.api
	guest.steam.lobbies_changed.emit([])
	theirs.lobby_match_list.emit([51])
	expect(guest.online_servers.size() == 1 and guest.online_servers[0].lobby == 51 and guest.online_servers[0].map == "The Arena","Server browser entry")
	FakeSteam.data[60] = {"game": "vectorfall", "version": "9.9.9"}
	guest._join_lobby(60)
	theirs.lobby_joined.emit(60,0,false,1)
	expect(theirs.left == [60] and guest.joining == 0 and "9.9.9" in guest.menu.notice.text,"Other version turned away at the lobby")
	theirs.join_requested.emit(51,0)
	expect(theirs.joined == [60,51],"Invite joins")
	theirs.lobby_joined.emit(51,0,false,1)
	expect(await until(func(): return guest.connected and host.teams.size() == 3 and guest.teams.size() == 3),"Guest entered")
	var id: int = guest.multiplayer.get_unique_id()
	expect(host._player_name(id) == "Bea" and guest._player_name(1) == "AnnHost","Names reach both sides")
	expect(host._player_name(1) == "YOU" and guest._player_name(-1) == "Bot 1","Own and bot names")
	expect(info.players == "3","Listing follows the roster")
	host._leave()
	expect(api.left.back() == 51,"Host left the lobby")
	expect(await until(func(): return not guest.connected),"Guest noticed the host leaving")
	expect(theirs.left.back() == 51 and guest.names.is_empty(),"Guest left the lobby")

	# A host on another version, met by address rather than through a lobby.
	var old := SceneMultiplayer.new()
	old.auth_callback = func(_id: int, _data: PackedByteArray): pass
	old.peer_authenticating.connect(func(peer_id: int): old.send_auth(peer_id,"0.0.1".to_utf8_buffer()))
	var server := ENetMultiplayerPeer.new()
	expect(server.create_server(PORT+1) == OK,"Old server")
	old.multiplayer_peer = server
	guest._join("127.0.0.1",PORT+1)
	expect(await until(func():
		old.poll()
		return guest.joining == 0),"Old host was refused")
	expect("0.0.1" in guest.menu.notice.text,"Reason names the version: "+guest.menu.notice.text)
	old.multiplayer_peer = null
	old.auth_callback = Callable()
	for link in old.peer_authenticating.get_connections(): old.peer_authenticating.disconnect(link.callable)
	server.close()
	host.queue_free()
	guest.queue_free()
	await process_frame
	for failure in failures: push_error(failure)
	print("Steam lobby: %d failures" % failures.size())
	quit(1 if failures else 0)
