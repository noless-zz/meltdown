class_name LanListener
extends RefCounted

## Lists the hosts announcing themselves on the local network (MP-5, #2293).
## A host is listed from its first announcement and dropped `TIMEOUT` seconds
## after its last, so a host that stops leaves the list on its own. Packets
## that are not announcements are ignored without an error, since anything on
## the network may send to the port. Runs only when `poll` is called with the
## time in seconds, and holds no nodes (ARC-1).

const PORT: int = 24770
## Three missed announcements.
const TIMEOUT: float = 3.0

## The most recent socket problem; empty if none.
var error: String = ""
## Packets that were not announcements, for tests.
var ignored: int = 0

var _peer: PacketPeerUDP = null
## "address:port" to the decoded announcement plus "address" and "heard".
var _hosts: Dictionary[String, Dictionary] = {}


## Listens on `port` (0 for any free one, for tests) on every interface, or
## only on `address`.
func start(port: int = PORT, address: String = "*") -> Error:
	stop()
	_peer = PacketPeerUDP.new()
	var result: Error = _peer.bind(port, address)
	if result != OK:
		error = "cannot listen on %s:%d (%s)" % [address, port, error_string(result)]
		_peer = null
	return result


## The port listened on, once started.
func port() -> int:
	return _peer.get_local_port() if _peer != null else 0


## Reads every waiting packet and drops hosts not heard for `TIMEOUT`.
func poll(now: float) -> void:
	if _peer == null:
		return
	while _peer.get_available_packet_count() > 0:
		var bytes: PackedByteArray = _peer.get_packet()
		var address: String = _peer.get_packet_ip()
		var heard: Dictionary = LanAnnouncement.decode(bytes)
		if heard.is_empty() or address.is_empty():
			ignored += 1
			continue
		heard["address"] = address
		heard["heard"] = now
		_hosts["%s:%d" % [address, heard["port"]]] = heard
	for key: String in _hosts.keys():
		if now - float(_hosts[key]["heard"]) > TIMEOUT:
			_hosts.erase(key)


## The hosts heard, joinable first, then by name.
func hosts() -> Array[Dictionary]:
	var listed: Array[Dictionary] = []
	listed.assign(_hosts.values())
	listed.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a["joinable"] != b["joinable"]:
			return a["joinable"]
		return String(a["name"]) < String(b["name"]))
	return listed


func stop() -> void:
	if _peer != null:
		_peer.close()
	_peer = null
	_hosts.clear()
