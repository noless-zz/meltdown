class_name RoomClient
extends RefCounted

## A game's end of the room-code server (MP-4, #2294). A host calls `register`
## with its game port and gets `code`; it keeps this client polled while the
## room should stay open and calls `close_room` or `stop` to close it. A joiner
## calls `join` with the code it was told and gets `address` and `port`, the
## host's game. Uses ENet directly, holds no nodes and runs only when polled
## (ARC-1).

const CHANNEL: int = 0

## The room's code once the server has answered a register.
var code: String = ""
## The host's game address and port once the server has answered a join.
var address: String = ""
var port: int = 0
## Why the server, or this client, refused; empty unless refused.
var refusal: String = ""
## The most recent problem with the socket; empty if none.
var error: String = ""

var _connection: ENetConnection = null
var _server: ENetPacketPeer = null
## Sent as soon as ENet reports the connection.
var _first: PackedByteArray = PackedByteArray()


## Opens a room for the game listening on `game_port` on this machine.
func register(server_address: String, server_port: int, game_port: int) -> Error:
	return _open(server_address, server_port, RoomMessages.encode_register(game_port))


## Asks for the room `typed`; spaces, dashes and lower case are accepted.
func join(server_address: String, server_port: int, typed: String) -> Error:
	var wanted: String = RoomCodes.normalise(typed)
	if wanted.is_empty():
		refusal = "\"%s\" is not a room code: codes are %d letters" % [typed, RoomCodes.LENGTH]
		return ERR_INVALID_PARAMETER
	return _open(server_address, server_port, RoomMessages.encode_join(wanted))


## True once the server has answered, either way.
func answered() -> bool:
	return not code.is_empty() or port != 0 or not refusal.is_empty()


func poll() -> void:
	if _connection == null:
		return
	while true:
		var event: Array = _connection.service(0)
		var type: int = event[0]
		if type == ENetConnection.EVENT_NONE:
			break
		if type == ENetConnection.EVENT_ERROR:
			error = "the room-code socket failed"
			break
		if type == ENetConnection.EVENT_CONNECT:
			_server.send(CHANNEL, _first, ENetPacketPeer.FLAG_RELIABLE)
		elif type == ENetConnection.EVENT_RECEIVE:
			_receive(_server.get_packet())
		elif type == ENetConnection.EVENT_DISCONNECT and not answered() and not _first.is_empty():
			refusal = "the room-code server closed the connection without answering"
	_connection.flush()


## Closes this host's room. The server then drops the connection, as it does
## every connection that holds no room; that is not reported as a refusal.
func close_room() -> void:
	if _server != null:
		_server.send(CHANNEL, RoomMessages.encode_close(), ENetPacketPeer.FLAG_RELIABLE)
		_connection.flush()
	code = ""
	_first = PackedByteArray()


## Disconnects; a host's room closes with it.
func stop() -> void:
	if _connection == null:
		return
	if _server != null and _server.is_active():
		_server.peer_disconnect()
		_connection.flush()
	_connection.destroy()
	_connection = null
	_server = null


func _open(server_address: String, server_port: int, first: PackedByteArray) -> Error:
	stop()
	code = ""
	address = ""
	port = 0
	refusal = ""
	_first = first
	_connection = ENetConnection.new()
	var result: Error = _connection.create_host(1, 1)
	if result == OK:
		_server = _connection.connect_to_host(server_address, server_port, 1)
		if _server == null:
			result = ERR_CANT_CONNECT
	if result != OK:
		error = "could not reach the room-code server at %s:%d (%s)" % [server_address, server_port, error_string(result)]
		_connection = null
	return result


func _receive(bytes: PackedByteArray) -> void:
	var message: Dictionary = RoomMessages.decode(bytes)
	if message.has("error"):
		refusal = "the room-code server sent a bad packet: %s" % message["error"]
		return
	match int(message["type"]):
		RoomMessages.TYPE_ROOM:
			code = message["code"]
		RoomMessages.TYPE_FOUND:
			address = message["address"]
			port = message["port"]
		RoomMessages.TYPE_REFUSED:
			refusal = message["reason"]
