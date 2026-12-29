extends Control
## A thin strip of live readouts along the very top of the screen: white labels, coloured values.
## It stays inside the margin the HUD, scoreboard and menus already leave free.

const UI = preload("res://look/ui.gd")
const HEIGHT := 20.0
const FONT_SIZE := 13
const GOOD := Color("#8dff4a")
const FAIR := Color("#ffd23f")
const POOR := Color("#ff5a45")
## Long enough to read, short enough to catch a dip.
const REFRESH_USEC := 400000

var steam
## Label, value, colour, and the widest value to leave room for, so the row never shifts about.
var items: Array[Array] = []
var frames := 0
var since := 0
var render_cpu := 0.0
var render_gpu := 0.0
var measuring := false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	offset_bottom = HEIGHT
	hide()

func _process(_delta: float) -> void:
	var on := bool(ProjectSettings.get_setting("arena/show_fps",false))
	if on != measuring: _measure(on)
	if not on: return
	var view := get_viewport().get_viewport_rid()
	frames += 1
	render_cpu += RenderingServer.viewport_get_measured_render_time_cpu(view)+RenderingServer.get_frame_setup_time_cpu()
	render_gpu += RenderingServer.viewport_get_measured_render_time_gpu(view)
	var elapsed := Time.get_ticks_usec()-since
	if elapsed < REFRESH_USEC: return
	_refresh(elapsed)
	_restart()

func _measure(on: bool) -> void:
	measuring = on
	visible = on
	items.clear()
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(),on)
	_restart()

func _restart() -> void:
	frames = 0
	since = Time.get_ticks_usec()
	render_cpu = 0.0
	render_gpu = 0.0

func _refresh(elapsed: int) -> void:
	var fps := roundi(frames*1000000.0/elapsed)
	items = [
		["FPS",str(fps),grade(-fps,-55,-30),"000"],
		["Frame Time(ms)","%.1f" % (elapsed/1000.0/frames),GOOD,"00.0"],
		# The slowest physics step of the last second, which is where the match itself runs.
		["CPU Sim(ms)","%.1f" % (Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1000.0),GOOD,"00.0"],
		["CPU Render(ms)","%.1f" % (render_cpu/frames),GOOD,"00.0"]]
	# Some drivers cannot time the GPU and report nothing.
	if render_gpu > 0.0: items.append(["GPU(ms)","%.1f" % (render_gpu/frames),GOOD,"00.0"])
	var net := connection()
	if net.has("ping"): items.append(["Ping(ms)",str(net.ping),grade(net.ping,80,150),"000"])
	if net.has("loss"): items.append(["Packet Loss","%.1f%%" % net.loss,grade(net.loss,1.0,5.0),"00.0%"])
	items.append(["UTC",Time.get_time_string_from_system(true),GOOD,"00:00:00"])
	queue_redraw()

static func grade(value: float, fair: float, poor: float) -> Color:
	return POOR if value > poor else (FAIR if value > fair else GOOD)

## Round trip and loss to the host. Empty for the host itself and in the menus.
func connection() -> Dictionary:
	var peer := multiplayer.multiplayer_peer
	if peer == null or peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED or multiplayer.is_server(): return {}
	if peer is ENetMultiplayerPeer:
		var host: ENetPacketPeer = peer.get_peer(1)
		if host == null: return {}
		return {
			"ping": roundi(host.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME)),
			"loss": host.get_statistic(ENetPacketPeer.PEER_PACKET_LOSS)*100.0/ENetPacketPeer.PACKET_LOSS_SCALE}
	if steam and steam.ready_to_use: return steam.connection_to_host(peer)
	return {}

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),Color(.01,.03,.05,.62))
	var x := 27.0
	for item in items:
		UI.text(self,Vector2(x,15),item[0],FONT_SIZE,Color.WHITE)
		x += UI.text_width(item[0],FONT_SIZE)+6.0
		UI.text(self,Vector2(x,15),item[1],FONT_SIZE,item[2],HORIZONTAL_ALIGNMENT_LEFT,-1,true)
		x += maxf(UI.text_width(item[1],FONT_SIZE,true),UI.text_width(item[3],FONT_SIZE,true))+22.0
