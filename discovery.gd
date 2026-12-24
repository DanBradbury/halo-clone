extends Node

signal servers_changed(entries: Array)

const PORT := 27661
const QUERY := "VECTORFALL/1 "
var responder: PacketPeerUDP
var scanner: PacketPeerUDP
var info := {}
var listings := {}
var started := 0

func advertise(details: Dictionary) -> void:
	info = details
	responder = PacketPeerUDP.new()
	if responder.bind(PORT) != OK:
		responder = null

func stop() -> void:
	if responder:
		responder.close()
	responder = null
	info = {}

func refresh() -> void:
	if scanner:
		scanner.close()
	scanner = PacketPeerUDP.new()
	listings.clear()
	servers_changed.emit([])
	if scanner.bind(0) != OK:
		scanner = null
		return
	started = Time.get_ticks_msec()
	scanner.set_broadcast_enabled(true)
	for ip in ["255.255.255.255", "127.0.0.1"]:
		scanner.set_dest_address(ip, PORT)
		scanner.put_packet((QUERY + str(started)).to_utf8_buffer())

func _process(_delta: float) -> void:
	if responder:
		for i in mini(32, responder.get_available_packet_count()):
			var query := responder.get_packet().get_string_from_utf8()
			if query.begins_with(QUERY) and query.length() < 40:
				var reply := info.duplicate()
				reply["nonce"] = query.trim_prefix(QUERY)
				responder.set_dest_address(responder.get_packet_ip(), responder.get_packet_port())
				responder.put_packet(JSON.stringify(reply).to_utf8_buffer())
	if not scanner:
		return
	if Time.get_ticks_msec() - started > 1800:
		scanner.close()
		scanner = null
		return
	for i in mini(32, scanner.get_available_packet_count()):
		var packet := scanner.get_packet()
		if packet.size() > 1024:
			continue
		var data = JSON.parse_string(packet.get_string_from_utf8())
		if typeof(data) != TYPE_DICTIONARY or data.get("nonce") != str(started):
			continue
		if not data.has_all(["name","map","mode","players","capacity","port"]):
			continue
		data["address"] = scanner.get_packet_ip()
		data["ping"] = maxi(1, Time.get_ticks_msec() - started)
		listings[data.address] = data
		servers_changed.emit(listings.values())
