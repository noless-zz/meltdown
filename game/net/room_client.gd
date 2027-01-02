class_name RoomClient
extends RefCounted

## A game's end of the room-code server (MP-4, #2294). A host calls `register`
## with its game port and gets `code`; it keeps this client polled while the
## room should stay open and calls `close_room` or `stop` to close it. A joiner
## calls `join` with the code it was told and gets `address` and `port`, the
## host's game. Uses ENet directly, holds no nodes and runs only when polled
## (ARC-1).
##
## A joiner that cannot reach the host's game calls `relay_join` instead and
## gets `seat`; then both ends pass game packets through the server with
## `relay_send` and read them from `relayed` (#2295). `meter` counts every byte
## this client sends and receives, the relay's header included (MP-7).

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
## A relayed joiner's seat in its host's room; 0 until seated.
var seat: int = 0
## Relayed game packets that arrived, as `[seat, bytes]`; the reader empties
## it. A joiner's seat is always 0: everything comes from its host.
var relayed: Array[Array] = []
## Seats whose joiner has gone, for a host; the reader empties it.
var left_seats: Array[int] = []
## True once the server connection has gone, for whatever reason.
var disconnected: bool = false
var meter: NetMeter = NetMeter.new()

var _connection: ENetConnection = null
var _server: ENetPacketPeer = null
## Sent as soon as ENet reports the connection.
var _first: PackedByteArray = PackedByteArray()
## Whether this host asked the server to close its room.
var _closing: bool = false


## How patient the connection to the server is with a cut (#3031).
var _rules: ConnectionRules = ConnectionRules.new()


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


## Asks for a relay seat in the room `typed`, keeping the connection.
func relay_join(server_address: String, server_port: int, typed: String) -> Error:
	var wanted: String = RoomCodes.normalise(typed)
	if wanted.is_empty():
		refusal = "\"%s\" is not a room code: codes are %d letters" % [typed, RoomCodes.LENGTH]
		return ERR_INVALID_PARAMETER
	return _open(server_address, server_port, RoomMessages.encode_relay_join(wanted))


## Queues a game packet for the server to relay: a host names the seat, a
## joiner's always goes to its host. Sent at the next `poll`, on `lane`
## (`RelayFrames.lane`), or lane 0 when the server has fewer.
func relay_send(to_seat: int, packet: PackedByteArray, lane: int = 0) -> void:
	if _server != null and _server.is_active():
		_send(RoomMessages.encode_data(to_seat, packet), lane)


## A host asks the server to drop the joiner in `gone`.
func release_seat(gone: int) -> void:
	if _server != null and _server.is_active():
		_send(RoomMessages.encode_left(gone))


## True once the server has answered, either way.
func answered() -> bool:
	return not code.is_empty() or port != 0 or seat != 0 or not refusal.is_empty()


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
			# As patient with a Wi-Fi cut as a direct game (#3031): ENet's own
			# times would drop the seat or the room after about five seconds.
			_rules.apply(_server)
			_send(_first)
		elif type == ENetConnection.EVENT_RECEIVE:
			var bytes: PackedByteArray = _server.get_packet()
			# ENet never acknowledges what came unsequenced: voice, heads, poses (#3341).
			meter.received(_server, bytes.size(), RelayFrames.lane_flags(event[3]) == ENetPacketPeer.FLAG_RELIABLE)
			_receive(bytes)
		elif type == ENetConnection.EVENT_DISCONNECT:
			disconnected = true
			if not answered() and not _first.is_empty():
				refusal = "the room-code server closed the connection without answering"
	meter.flush()
	_connection.flush()


## Closes this host's room. The server then drops the connection, as it does
## every connection that holds no room; that is not reported as a refusal.
func close_room() -> void:
	if _server != null:
		_send(RoomMessages.encode_close())
		_connection.flush()
		_closing = true
	code = ""
	_first = PackedByteArray()


## Disconnects; a host's room closes with it. Not right behind a `close_room`: ENet throws
## away what a peer sent and nobody has read yet once its disconnect arrives, and the server
## reads its socket only 20 times a second. So it would lose the close, and what went to the
## seats before it (#3142). The server drops the connection itself then.
func stop() -> void:
	if _connection == null:
		return
	if _server != null and _server.is_active() and not _closing:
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
	seat = 0
	relayed.clear()
	left_seats.clear()
	disconnected = false
	_closing = false
	_first = first
	_connection = ENetConnection.new()
	var result: Error = _connection.create_host(1, RelayFrames.LANES)
	if result == OK:
		_server = _connection.connect_to_host(server_address, server_port, RelayFrames.LANES)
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
		RoomMessages.TYPE_SEATED:
			seat = message["seat"]
		RoomMessages.TYPE_DATA:
			relayed.append([message["seat"], message["packet"]])
		RoomMessages.TYPE_LEFT:
			left_seats.append(message["seat"])


func _send(bytes: PackedByteArray, lane: int = CHANNEL) -> void:
	meter.sent(_server, bytes.size())
	if lane >= _server.get_channels():
		lane = CHANNEL
	_server.send(lane, bytes, RelayFrames.lane_flags(lane))
