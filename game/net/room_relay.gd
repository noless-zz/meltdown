class_name RoomRelay
extends RefCounted

## The room-code server's relay (MP-4, #2295): when a joiner cannot reach a
## host's game directly, both keep their connection to the server and it
## passes their game packets along, so neither needs its router set up.
##
## A joiner takes a seat in one host's room. A packet from a joiner goes only
## to its own room's host, marked with its seat; a packet from a host goes only
## to the joiner in the seat it names, in that host's own room. The seat comes
## from the connection, never from the packet, so no one can reach another
## room. Pure bookkeeping over the connections as plain objects: the caller
## sends what `outbox` holds and drops what `dropped` holds, so a test needs no
## socket (ARC-1).

## A host and up to three relayed joiners: four players (MP-1).
const SEATS_PER_ROOM: int = 3
## A game packet is far smaller; anything bigger is not a game packet.
const MAX_PACKET_BYTES: int = 1024

## `[connection, bytes]` to send, in order, or `[connection, bytes, lane]` for a
## relayed packet, which goes on in the lane it came in (#3031); the caller empties it.
var outbox: Array[Array] = []
## Connections to drop once their last packet has gone; the caller empties it.
var dropped: Array[Object] = []

## Joiner to `[host, seat]`.
var _seats: Dictionary[Object, Array] = {}
## Host to its seats: seat to joiner.
var _rooms: Dictionary[Object, Dictionary] = {}


## Seats `joiner` in `host`'s room. Returns "" or why it was refused.
func seat(joiner: Object, host: Object) -> String:
	if _seats.has(joiner) or _rooms.has(joiner):
		return "this connection is already in a room"
	var taken: Dictionary = _rooms.get(host, {})
	for number: int in range(1, SEATS_PER_ROOM + 1):
		if not taken.has(number):
			taken[number] = joiner
			_rooms[host] = taken
			_seats[joiner] = [host, number]
			outbox.append([joiner, RoomMessages.encode_seated(number)])
			return ""
	return "the room is full: a host relays for at most %d players" % SEATS_PER_ROOM


func is_seated(joiner: Object) -> bool:
	return _seats.has(joiner)


## Seats in use, across every room.
func seated() -> int:
	return _seats.size()


## A game packet from a seated joiner, for its host.
func from_joiner(joiner: Object, packet: PackedByteArray, lane: int = 0) -> String:
	if not _seats.has(joiner):
		return "this connection has no seat"
	if packet.size() > MAX_PACKET_BYTES:
		return "a relayed packet is at most %d bytes" % MAX_PACKET_BYTES
	outbox.append([_seats[joiner][0], RoomMessages.encode_data(_seats[joiner][1], packet), lane])
	return ""


## A game packet from `host` for the joiner in `number`. A seat that is empty,
## or another room's, is ignored: the joiner may just have left.
func from_host(host: Object, number: int, packet: PackedByteArray, lane: int = 0) -> String:
	if packet.size() > MAX_PACKET_BYTES:
		return "a relayed packet is at most %d bytes" % MAX_PACKET_BYTES
	var joiner: Object = _rooms.get(host, {}).get(number, null)
	if joiner != null:
		outbox.append([joiner, RoomMessages.encode_data(0, packet), lane])
	return ""


## The host wants the joiner in `number` gone, as when its game refused it.
func release(host: Object, number: int) -> void:
	var joiner: Object = _rooms.get(host, {}).get(number, null)
	if joiner != null:
		_unseat(joiner)
		dropped.append(joiner)


## `joiner`'s connection has gone; its host hears which seat left.
func joiner_left(joiner: Object) -> void:
	if _seats.has(joiner):
		var host: Object = _seats[joiner][0]
		outbox.append([host, RoomMessages.encode_left(_seats[joiner][1])])
		_unseat(joiner)


## `host`'s room has closed: every joiner in it is dropped.
func host_left(host: Object) -> void:
	for joiner: Object in _rooms.get(host, {}).values():
		_seats.erase(joiner)
		dropped.append(joiner)
	_rooms.erase(host)


func _unseat(joiner: Object) -> void:
	var host: Object = _seats[joiner][0]
	_rooms[host].erase(_seats[joiner][1])
	if _rooms[host].is_empty():
		_rooms.erase(host)
	_seats.erase(joiner)
