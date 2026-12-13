class_name RoomService
extends RefCounted

## The room-code server's socket (MP-4, #2294): hosts register their game and
## get a code, joiners send a code and get the host's address and game port.
## The address is the one the packets came from, so a host behind a home
## router is found at its public address. A host's room closes when it sends
## close or its connection drops. Like `NetHost` it uses ENet directly, holds
## no nodes and runs only when `poll` is called with the time (ARC-1).
##
## Each peer is answered and then left to disconnect itself; a host keeps its
## connection open for as long as its room should stay open.

const CHANNEL: int = 0
## ENet peers the socket accepts at once: every room's host plus joiners asking.
const EXTRA_PEERS: int = 32

var registry: RoomRegistry
var port: int = 0
## The most recent problem with the socket or a packet; empty if none.
var error: String = ""
## One line per change, for the server log.
var events: Array[String] = []

var _connection: ENetConnection = null
## Peer to the owner id the registry knows it by.
var _owners: Dictionary[ENetPacketPeer, int] = {}
var _next_owner: int = 1


func _init(p_registry: RoomRegistry) -> void:
	registry = p_registry


## Opens the socket; port 0 asks for a free one, for tests.
func start(listen_port: int, address: String = "*") -> Error:
	_connection = ENetConnection.new()
	var result: Error = _connection.create_host_bound(address, listen_port,
			registry.max_rooms + EXTRA_PEERS, 1)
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
		if type == ENetConnection.EVENT_RECEIVE:
			_receive(peer, peer.get_packet(), now)
		elif type == ENetConnection.EVENT_DISCONNECT and _owners.has(peer):
			_closed(registry.close_owner(_owners[peer]), "its host left")
			_owners.erase(peer)
	# Rooms past their lifetime go when a register or a join next meets them
	# (`RoomRegistry`), so a joiner hears "expired" rather than "no room".
	_connection.flush()


func stop() -> void:
	if _connection == null:
		return
	_connection.flush()
	_connection.destroy()
	_connection = null


func _receive(peer: ENetPacketPeer, bytes: PackedByteArray, now: float) -> void:
	var message: Dictionary = RoomMessages.decode(bytes)
	if message.has("error"):
		_send(peer, RoomMessages.encode_refused(message["error"]))
		return
	match int(message["type"]):
		RoomMessages.TYPE_REGISTER:
			if not _owners.has(peer):
				_owners[peer] = _next_owner
				_next_owner += 1
			var opened: Dictionary = registry.register(_owners[peer], peer.get_remote_address(),
					message["port"], now)
			if opened.has("error"):
				_send(peer, RoomMessages.encode_refused(opened["error"]))
			else:
				events.append("room %s opened" % opened["code"])
				_send(peer, RoomMessages.encode_room(opened["code"]))
		RoomMessages.TYPE_JOIN:
			var found: Dictionary = registry.lookup(message["code"], now)
			if found.has("error"):
				_send(peer, RoomMessages.encode_refused(found["error"]))
			else:
				_send(peer, RoomMessages.encode_found(found["address"], found["port"]))
		RoomMessages.TYPE_CLOSE:
			if _owners.has(peer):
				_closed(registry.close_owner(_owners[peer]), "its host closed it")
		_:
			_send(peer, RoomMessages.encode_refused("that packet is not for the room server"))


func _closed(code: String, why: String) -> void:
	if not code.is_empty():
		events.append("room %s closed: %s" % [code, why])


func _send(peer: ENetPacketPeer, bytes: PackedByteArray) -> void:
	peer.send(CHANNEL, bytes, ENetPacketPeer.FLAG_RELIABLE)
