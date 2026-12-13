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
## Hosts listed at once, and from one address: anything on the network can
## send to the port, so a flood of made-up hosts must not grow the list or
## crowd out real ones (#2293 review). A new host past either limit is ignored
## until a listed one times out.
const MAX_HOSTS: int = 32
const MAX_PER_ADDRESS: int = 4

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
	_forget(now)
	while _peer.get_available_packet_count() > 0:
		var bytes: PackedByteArray = _peer.get_packet()
		hear(bytes, _peer.get_packet_ip(), now)


## Takes one packet from `address`; `poll` calls it for each packet read.
func hear(bytes: PackedByteArray, address: String, now: float) -> void:
	var heard: Dictionary = LanAnnouncement.decode(bytes)
	if heard.is_empty() or address.is_empty():
		ignored += 1
		return
	_forget(now)
	var key: String = "%s:%d" % [address, heard["port"]]
	if not _hosts.has(key) and (_hosts.size() >= MAX_HOSTS or _from(address) >= MAX_PER_ADDRESS):
		ignored += 1
		return
	heard["address"] = address
	heard["heard"] = now
	_hosts[key] = heard


## The hosts heard, joinable first, then by name.
func hosts() -> Array[Dictionary]:
	var listed: Array[Dictionary] = []
	listed.assign(_hosts.values())
	listed.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a["joinable"] != b["joinable"]:
			return a["joinable"]
		return String(a["name"]) < String(b["name"]))
	return listed


func _forget(now: float) -> void:
	for key: String in _hosts.keys():
		if now - float(_hosts[key]["heard"]) > TIMEOUT:
			_hosts.erase(key)


func _from(address: String) -> int:
	var count: int = 0
	for heard: Dictionary in _hosts.values():
		if heard["address"] == address:
			count += 1
	return count


func stop() -> void:
	if _peer != null:
		_peer.close()
	_peer = null
	_hosts.clear()
