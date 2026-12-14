class_name RelayHostBridge
extends RefCounted

## The host's end of the relay (MP-4, #2295). The host's `RoomClient` holds
## its room on the room-code server; this gives each relayed joiner its own
## connection to the host's `NetHost` on this machine, so the game sees an
## ordinary client and needs no change. Packets from a seat go to that seat's
## local connection and back. A joiner that leaves loses its connection, and a
## joiner the game drops (a refused version, a full game) loses its seat.
## Holds no nodes and runs only when polled (ARC-1).

const CHANNEL: int = 0

## The host's room connection, already registered.
var room: RoomClient
## The most recent problem; empty if none.
var error: String = ""
## Bytes of game packets handed to the relay, without its header, so a test
## can tell the header's share of `room.meter` (MP-7).
var sent_to_relay: int = 0

var _game_port: int = 0
## Seat to `[connection, peer, connected, waiting packets]`.
var _seats: Dictionary[int, Array] = {}


## `game_port` is the local port the host's `NetHost` listens on.
func _init(host_room: RoomClient, game_port: int) -> void:
	room = host_room
	_game_port = game_port


## Number of seats with a local connection.
func joiners() -> int:
	return _seats.size()


## Passes everything waiting both ways; call it as often as the game polls.
func poll() -> void:
	room.poll()
	for packet: Array in room.relayed:
		_to_game(packet[0], packet[1])
	room.relayed.clear()
	for gone: int in room.left_seats:
		_close(gone, false)
	room.left_seats.clear()
	for number: int in _seats.keys():
		_poll_seat(number)
	room.poll()


func stop() -> void:
	for number: int in _seats.keys():
		_close(number, false)


func _to_game(number: int, packet: PackedByteArray) -> void:
	if not _seats.has(number):
		var connection: ENetConnection = ENetConnection.new()
		if connection.create_host(1, 1) != OK:
			error = "could not open a local connection for seat %d" % number
			room.release_seat(number)
			return
		var peer: ENetPacketPeer = connection.connect_to_host("127.0.0.1", _game_port, 1)
		if peer == null:
			error = "could not reach the game on port %d for seat %d" % [_game_port, number]
			room.release_seat(number)
			return
		_seats[number] = [connection, peer, false, []]
	var seat: Array = _seats[number]
	if seat[2]:
		_pass_to_game(seat[1], packet)
	else:
		seat[3].append(packet)


func _poll_seat(number: int) -> void:
	var seat: Array = _seats[number]
	var connection: ENetConnection = seat[0]
	while true:
		var event: Array = connection.service(0)
		var type: int = event[0]
		if type == ENetConnection.EVENT_NONE or type == ENetConnection.EVENT_ERROR:
			break
		if type == ENetConnection.EVENT_CONNECT:
			seat[2] = true
			for waiting: PackedByteArray in seat[3]:
				_pass_to_game(seat[1], waiting)
			seat[3].clear()
		elif type == ENetConnection.EVENT_RECEIVE:
			var packet: PackedByteArray = seat[1].get_packet()
			sent_to_relay += packet.size()
			room.relay_send(number, packet)
		elif type == ENetConnection.EVENT_DISCONNECT:
			# The game dropped this joiner; its last packets have been passed on.
			_close(number, true)
			return
	connection.flush()


func _pass_to_game(peer: ENetPacketPeer, packet: PackedByteArray) -> void:
	peer.send(CHANNEL, packet, ENetPacketPeer.FLAG_RELIABLE)


func _close(number: int, release: bool) -> void:
	if not _seats.has(number):
		return
	var connection: ENetConnection = _seats[number][0]
	var peer: ENetPacketPeer = _seats[number][1]
	_seats.erase(number)
	if peer.is_active():
		peer.peer_disconnect()
		connection.flush()
	connection.destroy()
	if release:
		room.release_seat(number)
