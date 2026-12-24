class_name LanListener
extends RefCounted

## Lists the hosts announcing themselves on the local network (MP-5, #2293).
## A host is listed from its first announcement and dropped `TIMEOUT` seconds
## after its last, so a host that stops leaves the list on its own. Packets
## that are not announcements are ignored without an error, since anything on
## the network may send to the port. Runs only when `poll` is called with the
## time in seconds, and holds no nodes (ARC-1).
##
## Three ways a list went wrong in play (#2701): announcements that queued in
## the socket while nobody polled (another of the station's screens up: the
## lobby, the pad, joining) were read later as fresh, so a host long gone came back for
## three seconds; a host that restarted its lobby, on a new port, was listed
## twice until the old entry timed out; and a port refused once was never
## tried again. Now a poll after more than `TIMEOUT` of not polling drops what
## queued, a host heard from the same address under the same name replaces its
## old entry, and `listen_again` binds again where `start` last tried.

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

## Queued packets dropped as too old to trust (#2701), for tests.
var dropped: int = 0

var _peer: PacketPeerUDP = null
## "address:port" to the decoded announcement plus "address" and "heard".
var _hosts: Dictionary[String, Dictionary] = {}
## Where `start` last bound, for `listen_again`.
var _port: int = PORT
var _address: String = "*"
## When `poll` last ran since `start`; -INF before the first.
var _last_poll: float = -INF


## Listens on `port` (0 for any free one, for tests) on every interface, or
## only on `address`.
func start(port: int = PORT, address: String = "*") -> Error:
	stop()
	_port = port
	_address = address
	_last_poll = -INF
	error = ""
	_peer = PacketPeerUDP.new()
	var result: Error = _peer.bind(port, address)
	if result != OK:
		error = "cannot listen on %s:%d (%s)" % [address, port, error_string(result)]
		_peer = null
	return result


## The port listened on, once started.
func port() -> int:
	return _peer.get_local_port() if _peer != null else 0


## Whether the socket is bound now.
func bound() -> bool:
	return _peer != null


## Binds again where `start` last tried (`PORT` on every interface before any).
func listen_again() -> Error:
	return start(_port, _address)


## Reads every waiting packet and drops hosts not heard for `TIMEOUT`. After
## more than `TIMEOUT` without a poll, what queued is dropped unread: any of it
## may be from a host that has stopped since, and a live host is heard again
## within a second.
func poll(now: float) -> void:
	if _peer == null:
		return
	var stale: bool = _last_poll > -INF and now - _last_poll > TIMEOUT
	_last_poll = now
	_forget(now)
	while stale and _peer.get_available_packet_count() > 0:
		_peer.get_packet()
		dropped += 1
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
	if not _hosts.has(key):
		_forget_restarted(address, str(heard["name"]))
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


## Drops the entries of a host at `address` called `host_name`: heard on a
## new port, it has restarted its lobby, and its old port is closed.
func _forget_restarted(address: String, host_name: String) -> void:
	for key: String in _hosts.keys():
		if _hosts[key]["address"] == address and _hosts[key]["name"] == host_name:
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
