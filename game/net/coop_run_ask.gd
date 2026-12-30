class_name CoopRunAsk
extends RefCounted

## A dropped player's question to the co-op run's door (#2963, MP-8): connects
## to the host's lobby port (`CoopRunDoor`), sends WHERE with the ship and its
## token, and keeps the answer: where the team's run stands (`answer`, the
## RUN_AT message as `CoopLobbyMessages.decode` gives it) or why not
## (`problem`). Holds no nodes and runs only when `poll` is called with the
## time in seconds (ARC-1).

## A door that has not answered by then is taken as gone with its game.
const ANSWER_SECONDS: float = 10.0
const CLOSED: String = "the team's game has closed"

## The door's RUN_AT; empty until it answers.
var answer: Dictionary = {}
## Why there is no answer: refused, gone, or silent too long; "" while waiting.
var problem: String = ""

var _connection: ENetConnection = null
var _door: ENetPacketPeer = null
var _question: PackedByteArray
var _since: float = -1.0


## Asks the door at `address`:`port` about `ship`, taken back with `token`.
## Returns "" or why the question could not go.
func start(address: String, port: int, ship: int, token: int) -> String:
	stop()
	answer = {}
	problem = ""
	_since = -1.0
	_question = CoopRunDoorMessages.encode_where(ship, token)
	_connection = ENetConnection.new()
	var result: Error = _connection.create_host(1, 1)
	if result == OK:
		_door = _connection.connect_to_host(address, port, 1)
	if result != OK or _door == null:
		problem = "could not ask %s:%d (%s)" % [address, port, error_string(result)]
		stop()
	return problem


## True once there is an answer or a problem.
func done() -> bool:
	return not answer.is_empty() or problem != ""


## Handles what came from the door; `now` is the caller's clock in seconds.
func poll(now: float) -> void:
	if _connection == null:
		return
	if _since < 0.0:
		_since = now
	while true:
		var event: Array = _connection.service(0)
		var type: int = event[0]
		if type == ENetConnection.EVENT_NONE or type == ENetConnection.EVENT_ERROR:
			break
		if type == ENetConnection.EVENT_CONNECT:
			_door.send(0, _question, ENetPacketPeer.FLAG_RELIABLE)
		elif type == ENetConnection.EVENT_RECEIVE and not done():
			_take(CoopLobbyMessages.decode(_door.get_packet()))
		elif type == ENetConnection.EVENT_DISCONNECT:
			if not done():
				problem = CLOSED
	if not done() and now - _since >= ANSWER_SECONDS:
		problem = CLOSED
	_connection.flush()


func stop() -> void:
	if _connection != null:
		if _door != null and _door.is_active():
			_door.peer_disconnect_now()
		_connection.destroy()
	_connection = null
	_door = null


func _take(message: Dictionary) -> void:
	if message.has("error"):
		problem = "the host's answer could not be read: %s" % message["error"]
	elif int(message["type"]) == CoopLobbyMessages.REFUSED:
		problem = str(message["reason"])
	elif int(message["type"]) == CoopLobbyMessages.RUN_AT:
		answer = message
	else:
		problem = "the host answered with a lobby message of type %d" % message["type"]
