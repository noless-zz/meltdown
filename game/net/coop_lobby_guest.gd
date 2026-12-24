class_name CoopLobbyGuest
extends RefCounted

## A joiner's end of the co-op lobby on the network (#2297 part 3, MP-4,
## MP-5): connects to a host's lobby, asks to join with this player's name and
## fitted ship, and keeps `lobby` as the host last said, the launch included.
## Holds no nodes and runs only when `poll` is called (ARC-1).

var lobby: CoopLobby = CoopLobby.new()
## Why this player is not in the lobby: refused by the host, the host gone or
## never reached. Empty while connecting or in.
var problem: String = ""

var _connection: ENetConnection = null
var _host: ENetPacketPeer = null
var _join: PackedByteArray = PackedByteArray()
var _connected: bool = false


## Connects to the lobby at `address`:`port` as `name` flying `ship`.
func start(address: String, port: int, name: String, ship: String) -> String:
	stop()
	lobby = CoopLobby.new()
	problem = ""
	_join = CoopLobbyMessages.encode_join(name, ship)
	_connection = ENetConnection.new()
	var result: Error = _connection.create_host(1, 1)
	if result == OK:
		_host = _connection.connect_to_host(address, port, 1)
		if _host == null:
			result = ERR_CANT_CONNECT
	if result != OK:
		_connection = null
		problem = "could not connect to %s:%d (%s)" % [address, port, error_string(result)]
	return problem


## True once the host has said which player this is.
func is_in() -> bool:
	return lobby.my_id != 0 and problem == ""


## Handles every waiting network event. Returns true when anything shown
## changed: the players (links and guns too), the launch or `problem`.
func poll() -> bool:
	if _connection == null:
		return false
	var before: String = "%s|%s|%d|%s" % [lobby.shown(), problem, lobby.my_id, lobby.launched != null]
	while _connection != null:
		var event: Array = _connection.service(0)
		var type: int = event[0]
		if type == ENetConnection.EVENT_NONE:
			break
		if type == ENetConnection.EVENT_ERROR:
			_end("the connection failed")
		elif type == ENetConnection.EVENT_CONNECT:
			_connected = true
			_host.send(0, _join, ENetPacketPeer.FLAG_RELIABLE)
		elif type == ENetConnection.EVENT_RECEIVE:
			var reason: String = lobby.apply(_host.get_packet())
			if reason != "":
				_end(reason)
			elif lobby.refusal != "":
				_end(lobby.refusal)
		elif type == ENetConnection.EVENT_DISCONNECT:
			_end("the host closed the game" if _connected else "the game could not be reached")
	if _connection != null:
		_connection.flush()
	return "%s|%s|%d|%s" % [lobby.shown(), problem, lobby.my_id, lobby.launched != null] != before


## Asks the host to mark this player ready or not; the lobby shows it once the host answers.
func set_ready(ready: bool) -> void:
	if _connected and _host != null and _host.is_active():
		_host.send(0, CoopLobbyMessages.encode_ready(ready), ENetPacketPeer.FLAG_RELIABLE)


func stop() -> void:
	if _connection == null:
		return
	if _host != null and _host.is_active():
		_host.peer_disconnect()
		_connection.flush()
	_connection.destroy()
	_connection = null
	_host = null
	_connected = false


func _end(reason: String) -> void:
	if problem == "":
		problem = reason
	stop()
