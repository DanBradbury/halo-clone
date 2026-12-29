extends Node
## Steam lobbies, invites and the relay. Everything goes through `api`, looked up by name, so the
## game still runs where Steam or its library is missing: `ready_to_use` just stays false.

signal lobbies_changed(entries: Array)
signal lobby_hosted
signal lobby_entered
signal lobby_failed(reason: String)
## The player accepted an invite or chose Join Game in the friends list.
signal invited(lobby: int)
signal overlay_opened

## Valve's public sample app, for trying lobbies before the game has an ID of its own.
const SAMPLE_APP := 480
const GAME_KEY := "vectorfall"
const ACCESS := {"Public": 2, "Friends only": 1}
const WORLDWIDE := 3
const EQUAL := 0
const OK_RESULT := 1

var api: Object
var ready_to_use := false
var lobby := 0
var hosting := false
var details := {}
# What the pending Steam call is for. A reply that arrives after the player gave up is not wanted.
var creating := false
var entering := 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

func start() -> void:
	if ready_to_use or DisplayServer.get_name() == "headless" or not Engine.has_singleton("Steam"): return
	var args := OS.get_cmdline_user_args()
	if "--no-steam" in args: return
	# Steam names the app itself when it launches the game. The sample app is only ever used on request
	# or from the editor, so a shipped build can never end up in its lobbies.
	var app := int(ProjectSettings.get_setting("steam/app_id",0))
	if OS.has_environment("SteamAppId"): app = 0
	elif "--steam-sample" in args or (app == 0 and OS.has_feature("editor")): app = SAMPLE_APP
	elif app == 0: return
	var steam := Engine.get_singleton("Steam")
	var result: Dictionary = steam.steamInitEx(app,false)
	if int(result.get("status",1)) != 0:
		print("Steam unavailable: ",result.get("verbal","unknown"))
		return
	attach(steam)
	api.initRelayNetworkAccess()

func attach(steam: Object) -> void:
	api = steam
	ready_to_use = true
	api.lobby_created.connect(_created)
	api.lobby_joined.connect(_joined)
	api.lobby_match_list.connect(_listed)
	api.join_requested.connect(func(id: int, _friend: int): invited.emit(id))
	api.overlay_toggled.connect(func(active: bool, _by_user: bool, _app: int): if active: overlay_opened.emit())

func _process(_delta: float) -> void:
	if ready_to_use: api.run_callbacks()

func _exit_tree() -> void:
	if not ready_to_use: return
	leave()
	ready_to_use = false
	api.steamShutdown()

static func version() -> String:
	return str(ProjectSettings.get_setting("application/config/version","0"))

func my_name() -> String:
	return clean(str(api.getPersonaName()),24) if ready_to_use else ""

## The lobby in Steam's launch arguments, when an invite is what started the game.
static func launch_lobby(args: PackedStringArray) -> int:
	var at := args.find("+connect_lobby")
	return int(args[at+1]) if at >= 0 and at+1 < args.size() and args[at+1].is_valid_int() else 0

func host(info: Dictionary, access: String) -> void:
	leave()
	details = info.duplicate()
	creating = true
	api.createLobby(ACCESS.get(access,ACCESS["Friends only"]),int(info.capacity))

func _created(result: int, id: int) -> void:
	if not creating:
		if result == OK_RESULT: api.leaveLobby(id)
		return
	creating = false
	if result != OK_RESULT:
		lobby_failed.emit("Steam could not create a lobby. Check your connection and try again.")
		return
	lobby = id
	hosting = true
	api.setLobbyData(lobby,"game",GAME_KEY)
	api.setLobbyData(lobby,"version",version())
	publish(details)
	lobby_hosted.emit()

## Keeps the entry other players see in their server browser current.
func publish(info: Dictionary) -> void:
	details.merge(info,true)
	if not hosting: return
	for key in ["name","map","mode","players","bots","capacity"]:
		api.setLobbyData(lobby,key,str(details.get(key,0)))

func join(id: int) -> void:
	leave()
	entering = id
	api.joinLobby(id)

func _joined(id: int, _permissions: int, _locked: bool, response: int) -> void:
	# Steam also reports the host entering the lobby it just made.
	if hosting and id == lobby or creating: return
	if id != entering:
		if response == OK_RESULT and id != lobby: api.leaveLobby(id)
		return
	entering = 0
	if response != OK_RESULT:
		lobby_failed.emit("That lobby is full or no longer open.")
		return
	lobby = id
	if str(api.getLobbyData(id,"game")) != GAME_KEY:
		leave()
		lobby_failed.emit("That lobby belongs to a different game.")
		return
	var theirs := str(api.getLobbyData(id,"version"))
	if theirs != version():
		leave()
		lobby_failed.emit(mismatch(theirs))
		return
	lobby_entered.emit()

static func mismatch(theirs: String) -> String:
	return "This match runs version %s and you have %s. Update the game to play together." % [clean(theirs,16),version()]

## A connection for the current lobby, or null when Steam refuses. Traffic goes through Valve's
## relay, so nobody has to open a port or sees anyone else's address.
func make_peer() -> MultiplayerPeer:
	var peer: MultiplayerPeer = ClassDB.instantiate("SteamMultiplayerPeer")
	peer.set("server_relay",true)
	var result: int = peer.call("host_with_lobby" if hosting else "connect_to_lobby",lobby)
	return peer if result == OK else null

## The Steam name behind a connection. Asking Steam means nobody can claim someone else's.
func name_of(peer: MultiplayerPeer, id: int) -> String:
	if not ready_to_use or lobby == 0 or not peer.has_method("get_steam_id_for_peer_id"): return ""
	var account := int(peer.call("get_steam_id_for_peer_id",id))
	return clean(str(api.getFriendPersonaName(account)),24) if account else ""

## Ping and packet loss to the host, for the performance bar. Steam reports -1 until it has measured them.
func connection_to_host(peer: MultiplayerPeer) -> Dictionary:
	if not peer.has_method("get_peer"): return {}
	var host: Object = peer.call("get_peer",1)
	if host == null: return {}
	var report: Dictionary = api.getConnectionRealTimeStatus(int(host.call("get_connection_handle")),0,true)
	var status: Dictionary = report.get("connection_status",{})
	var found := {}
	if int(status.get("ping",-1)) >= 0: found.ping = int(status.ping)
	var quality := float(status.get("local_quality",-1.0))
	if quality >= 0.0: found.loss = (1.0-quality)*100.0
	return found

func leave() -> void:
	creating = false
	entering = 0
	hosting = false
	if lobby and ready_to_use: api.leaveLobby(lobby)
	lobby = 0

func invite() -> void:
	if lobby: api.activateGameOverlayInviteDialog(lobby)

func refresh() -> void:
	if not ready_to_use: return
	api.addRequestLobbyListStringFilter("game",GAME_KEY,EQUAL)
	api.addRequestLobbyListStringFilter("version",version(),EQUAL)
	api.addRequestLobbyListDistanceFilter(WORLDWIDE)
	api.addRequestLobbyListResultCountFilter(100)
	api.requestLobbyList()

func _listed(found: Array) -> void:
	var entries := []
	for id in found:
		var entry := {"lobby": int(id), "ping": -1}
		for key in ["name","map","mode"]: entry[key] = clean(str(api.getLobbyData(id,key)),48)
		for key in ["players","bots","capacity"]: entry[key] = clampi(int(str(api.getLobbyData(id,key))),0,99)
		entries.append(entry)
	lobbies_changed.emit(entries)

## Other players write these, so keep them to one short printable line.
static func clean(text: String, limit: int) -> String:
	var line := ""
	for letter in text.left(limit*4):
		if letter.unicode_at(0) >= 32 and letter.unicode_at(0) != 127: line += letter
	return line.strip_edges().left(limit)
