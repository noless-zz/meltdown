class_name RoomService
extends RefCounted

## The room-code server's socket (MP-4, #2294): hosts register their game and
## get a code, joiners send a code and get the host's address and game port.
## The address is the one the packets came from, so a host behind a home
## router is found at its public address. A host's room closes when it sends
## close or its connection drops. Like `NetHost` it uses ENet directly, holds
## no nodes and runs only when `poll` is called with the time (ARC-1).
##
## A host keeps its connection open for as long as its room should stay open.
## Every other connection gets one answer and is then dropped, and anything it
## sends after that is ignored: the port faces the internet, so idle joiners
## must not fill the socket's slots, and one connection must not walk the code
## space by asking again and again (#2294 review).
##
## A joiner that cannot reach the host's game asks for a relay seat instead
## and keeps its connection; `RoomRelay` then passes game packets between it
## and its room's host over their connections to this server (#2295). A
## seated joiner may only send game packets and leave: anything else unseats
## and drops it without an answer, so a seat cannot be used to walk the code
## space. Every packet from a host or a seated joiner is held to `RelayBudget`,
## and a connection that keeps going over it is cut off (#2295 review).

const CHANNEL: int = 0
## ENet peers the socket accepts at once beyond every room's host and its
## relay seats: joiners asking.
const EXTRA_PEERS: int = 32

var registry: RoomRegistry
var port: int = 0
## The most recent problem with the socket or a packet; empty if none.
var error: String = ""
## One line per change, for the server log.
var events: Array[String] = []
var relay: RoomRelay = RoomRelay.new()
var budget: RelayBudget = RelayBudget.new()

var _connection: ENetConnection = null
## Peer to the owner id the registry knows it by.
var _owners: Dictionary[ENetPacketPeer, int] = {}
var _next_owner: int = 1
## How patient a connection is with a cut, the same as a direct game's (#3005).
var rules: ConnectionRules = ConnectionRules.new()
## Peers that hold no room, were answered and are being dropped.
var _dropping: Dictionary[ENetPacketPeer, bool] = {}


func _init(p_registry: RoomRegistry) -> void:
	registry = p_registry


## Opens the socket; port 0 asks for a free one, for tests.
func start(listen_port: int, address: String = "*") -> Error:
	_connection = ENetConnection.new()
	var result: Error = _connection.create_host_bound(address, listen_port,
			registry.max_rooms * (1 + RoomRelay.SEATS_PER_ROOM) + EXTRA_PEERS, RelayFrames.LANES)
	if result != OK:
		error = "could not open %s:%d (%s)" % [address, listen_port, error_string(result)]
		_connection = null
		return result
	port = _connection.get_local_port()
	return OK


## Answers every waiting packet; `now` is the time in seconds.
func poll(now: float) -> void:
	if _connection == null:
		return
	while true:
		var event: Array = _connection.service(0)
		var type: int = event[0]
		if type == ENetConnection.EVENT_NONE:
			break
		if type == ENetConnection.EVENT_ERROR:
			error = "the room socket failed"
			break
		var peer: ENetPacketPeer = event[1]
		if type == ENetConnection.EVENT_CONNECT:
			# A host or joiner on Wi-Fi may go quiet for seconds and come back
			# (#3031); ENet's own times would drop them after about five.
			rules.apply(peer)
		elif type == ENetConnection.EVENT_RECEIVE:
			var bytes: PackedByteArray = peer.get_packet()
			if _dropping.has(peer) or not _within_budget(peer, bytes.size(), now):
				continue
			_receive(peer, bytes, now, event[3])
			if not _dropping.has(peer):
				if not _owners.has(peer) and not relay.is_seated(peer):
					_drop(peer)
		elif type == ENetConnection.EVENT_DISCONNECT:
			_dropping.erase(peer)
			budget.forget(peer)
			relay.joiner_left(peer)
			if _owners.has(peer):
				_closed(registry.close_owner(_owners[peer]), "its host left")
				_owners.erase(peer)
				relay.host_left(peer)
	_pass_relayed()
	# Rooms past their lifetime go when a register or a join next meets them
	# (`RoomRegistry`), so a joiner hears "expired" rather than "no room".
	_connection.flush()


## True while any joiner is relayed, so the server polls fast enough to play.
func relaying() -> bool:
	return relay.seated() > 0


func stop() -> void:
	if _connection == null:
		return
	_connection.flush()
	_connection.destroy()
	_connection = null


## True if `peer` may send this packet; a host or seated joiner over budget for
## too long is cut off, closing its room or freeing its seat.
func _within_budget(peer: ENetPacketPeer, size: int, now: float) -> bool:
	var host: bool = _owners.has(peer)
	if not host and not relay.is_seated(peer):
		return true
	var verdict: int = budget.check(peer, size, host, now)
	if verdict == RelayBudget.CUT:
		events.append("a connection was cut off for sending too much")
		if host:
			_closed(registry.close_owner(_owners[peer]), "its host sent too much")
			_owners.erase(peer)
			relay.host_left(peer)
		relay.joiner_left(peer)
		_drop(peer)
	return verdict == RelayBudget.PASS


func _receive(peer: ENetPacketPeer, bytes: PackedByteArray, now: float, lane: int = CHANNEL) -> void:
	var message: Dictionary = RoomMessages.decode(bytes)
	if relay.is_seated(peer) and int(message.get("type", -1)) != RoomMessages.TYPE_DATA:
		relay.joiner_left(peer)  # Leaving, or anything else: no answer, then dropped.
		return
	if message.has("error"):
		_send(peer, RoomMessages.encode_refused(message["error"]))
		return
	match int(message["type"]):
		RoomMessages.TYPE_REGISTER:
			if not _owners.has(peer):
				_owners[peer] = _next_owner
				_next_owner += 1
			_closed(registry.close_owner(_owners[peer]), "its host registered again")
			relay.host_left(peer)
			var opened: Dictionary = registry.register(_owners[peer], peer.get_remote_address(),
					message["port"], now)
			if opened.has("error"):
				_owners.erase(peer)  # Holds no room, so it is dropped after this answer.
				_send(peer, RoomMessages.encode_refused(opened["error"]))
			else:
				events.append("room %s opened" % opened["code"])
				_send(peer, RoomMessages.encode_room(opened["code"]))
		RoomMessages.TYPE_JOIN:
			if _owners.has(peer):
				_send(peer, RoomMessages.encode_refused("a host cannot join a room"))
				return
			var found: Dictionary = registry.lookup(message["code"], now)
			if found.has("error"):
				_send(peer, RoomMessages.encode_refused(found["error"]))
			else:
				_send(peer, RoomMessages.encode_found(found["address"], found["port"]))
		RoomMessages.TYPE_CLOSE:
			if _owners.has(peer):
				_closed(registry.close_owner(_owners[peer]), "its host closed it")
				_owners.erase(peer)
				relay.host_left(peer)
		RoomMessages.TYPE_RELAY_JOIN:
			_seat(peer, message["code"], now)
		RoomMessages.TYPE_DATA:
			var problem: String = relay.from_host(peer, message["seat"], message["packet"], lane) \
					if _owners.has(peer) else relay.from_joiner(peer, message["packet"], lane)
			if not problem.is_empty():
				_send(peer, RoomMessages.encode_refused(problem))
		RoomMessages.TYPE_LEFT:
			if _owners.has(peer):
				relay.release(peer, message["seat"])
		_:
			_send(peer, RoomMessages.encode_refused("that packet is not for the room server"))


func _seat(peer: ENetPacketPeer, code: String, now: float) -> void:
	var found: Dictionary = registry.lookup(code, now)
	var problem: String = found.get("error", "")
	if _owners.has(peer):
		problem = "a host cannot join a room"
	elif problem.is_empty():
		var host: ENetPacketPeer = _owners.find_key(found["owner"])
		problem = "the room's host has left" if host == null else relay.seat(peer, host)
	if not problem.is_empty():
		_send(peer, RoomMessages.encode_refused(problem))


func _pass_relayed() -> void:
	for sending: Array in relay.outbox:
		_send(sending[0], sending[1], sending[2] if sending.size() > 2 else CHANNEL)
	relay.outbox.clear()
	for peer: Object in relay.dropped:
		if not _dropping.has(peer):
			_drop(peer as ENetPacketPeer)
	relay.dropped.clear()


## Lets the answer go out first, then disconnects.
func _drop(peer: ENetPacketPeer) -> void:
	_dropping[peer] = true
	peer.peer_disconnect_later()


func _closed(code: String, why: String) -> void:
	if not code.is_empty():
		events.append("room %s closed: %s" % [code, why])


## On `lane`, or lane 0 for a headset with fewer (an older build).
func _send(peer: ENetPacketPeer, bytes: PackedByteArray, lane: int = CHANNEL) -> void:
	if lane >= peer.get_channels():
		lane = CHANNEL
	peer.send(lane, bytes, RelayFrames.lane_flags(lane))
