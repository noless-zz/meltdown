class_name CoopRunDoor
extends RefCounted

## The co-op run's door for a player who dropped (#2963, MP-8, MP-4, RUN-1).
## Once every launched player is in the first level's game, the lobby's port
## stops being a lobby (`CoopLobbyHost.hand_over`) and stays open as this door
## for the whole run. A dropped player asks it where the team is (WHERE, with
## their ship and its token) and hears the level flown now, the shafts chosen
## into it and every level before, its seed and the port of its game (RUN_AT).
## The team may have moved on to a new game on a new port since the drop; the
## door's port never moves. A player who came in by room code reaches it
## through a new relay seat's first phase, as they reached the lobby.
##
## A ship that can no longer be taken back is refused, with a reason a pilot
## reads at a glance. The door moves with the host's game from level to level
## (`HostedCoopOpening.open`) and closes with it. Holds no nodes and runs only
## when polled (ARC-1).

const LOST: String = "the team let your ship go after five minutes away"
const OTHER_GAME: String = "the team is flying another game now"
const STARTED: String = "the run has started and takes no new players"

var _connection: ENetConnection = null


func _init(connection: ENetConnection) -> void:
	_connection = connection


func is_open() -> bool:
	return _connection != null


## Answers every question waiting, from the game's `slots` for its
## `ship_count` ships and `where`, its RUN_AT message. Waits, answering nothing,
## while `where` is empty: the level's game is still opening.
func poll(slots: NetSlots, ship_count: int, where: PackedByteArray) -> void:
	if _connection == null or where.is_empty():
		return
	while true:
		var event: Array = _connection.service(0)
		var type: int = event[0]
		if type == ENetConnection.EVENT_NONE or type == ENetConnection.EVENT_ERROR:
			break
		if type == ENetConnection.EVENT_RECEIVE:
			var peer: ENetPacketPeer = event[1]
			var answer: PackedByteArray = CoopRunDoor.answer(CoopLobbyMessages.decode(peer.get_packet()), slots,
				ship_count, where)
			peer.send(0, answer, ENetPacketPeer.FLAG_RELIABLE)
			peer.peer_disconnect_later()
	_connection.flush()


## The door's answer to `message`: `where`, or a REFUSED with the reason.
static func answer(message: Dictionary, slots: NetSlots, ship_count: int, where: PackedByteArray) -> PackedByteArray:
	if message.has("error"):
		return CoopLobbyMessages.encode_refused(str(message["error"]))
	if int(message["type"]) != CoopLobbyMessages.WHERE:
		return CoopLobbyMessages.encode_refused(STARTED)
	var ship: int = message["ship"]
	if ship >= ship_count or int(message["token"]) != slots.token(ship):
		return CoopLobbyMessages.encode_refused(OTHER_GAME)
	if slots.lost.has(ship):
		return CoopLobbyMessages.encode_refused(LOST)
	return where


func stop() -> void:
	if _connection == null:
		return
	for peer: ENetPacketPeer in _connection.get_peers():
		if peer.is_active():
			peer.peer_disconnect()
	_connection.flush()
	_connection.destroy()
	_connection = null
