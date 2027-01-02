class_name CoopLobbyGuest
extends RefCounted

## A joiner's end of the co-op lobby on the network (#2297 part 3, MP-4,
## MP-5): connects to a host's lobby, asks to join with this player's name and
## fitted ship, and keeps `lobby` as the host last said, the launch included.
## Holds no nodes and runs only when `poll` is called (ARC-1).

## What a joiner reads when the host closes the lobby. By room code the host's relay says
## it, as the joiner's own connection ends at the relay (`CoopRelay.stop`, #3142).
const HOST_CLOSED: String = "the host closed the game"

var lobby: CoopLobby = CoopLobby.new()
## Why this player is not in the lobby: refused by the host, the host gone or
## never reached. Empty while connecting or in.
var problem: String = ""
## Whether `offer_card` was called since `start`.
var card_offered: bool = false

var _connection: ENetConnection = null
var _host: ENetPacketPeer = null
var _join: PackedByteArray = PackedByteArray()
var _connected: bool = false
var _card: PackedByteArray = PackedByteArray()
var _card_sent: bool = false


## Connects to the lobby at `address`:`port` as `name` flying `ship`.
func start(address: String, port: int, name: String, ship: String) -> String:
	stop()
	lobby = CoopLobby.new()
	problem = ""
	card_offered = false
	_card_sent = false
	_join = CoopLobbyMessages.encode_join(name, ship)
	_connection = ENetConnection.new()
	var result: Error = _connection.create_host(1, CoopLobbyPoses.CHANNELS)
	if result == OK:
		_host = _connection.connect_to_host(address, port, CoopLobbyPoses.CHANNELS)
		if _host == null:
			result = ERR_CANT_CONNECT
	if result != OK:
		_connection = null
		problem = "could not connect to %s:%d (%s)" % [address, port, error_string(result)]
	return problem


## True once the host has said which player this is.
func is_in() -> bool:
	return lobby.my_id != 0 and problem == ""


## Handles every waiting network event at `now` seconds, which only the poses and the
## voice need (`CoopLobbyPoses`, `CoopLobbyVoice`). Returns true when anything shown
## changed: the players (links and guns too), the launch or `problem`.
func poll(now: float = 0.0) -> bool:
	if _connection == null:
		return false
	lobby.poses.pass_time(now)
	lobby.voice.pass_time(now)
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
		elif type == ENetConnection.EVENT_RECEIVE and event[3] == NetVoice.CHANNEL:
			_hear(_host.get_packet())
		elif type == ENetConnection.EVENT_RECEIVE:
			var reason: String = lobby.apply(_host.get_packet())
			if reason != "":
				_end(reason)
			elif lobby.refusal != "":
				_end(lobby.refusal)
		elif type == ENetConnection.EVENT_DISCONNECT:
			_end(HOST_CLOSED if _connected else "the game could not be reached")
	if _connection != null:
		_send_card()
		_send_pose()
		_send_deal(now)
		if lobby.gather.take_answer():
			_host.send(0, lobby.gather.message(), ENetPacketPeer.FLAG_RELIABLE)
		_connection.flush()
	return "%s|%s|%d|%s" % [lobby.shown(), problem, lobby.my_id, lobby.launched != null] != before


## Asks the host to mark this player ready or not; the lobby shows it once the host answers.
func set_ready(ready: bool) -> void:
	if _connected and _host != null and _host.is_active():
		_host.send(0, CoopLobbyMessages.encode_ready(ready), ENetPacketPeer.FLAG_RELIABLE)


## Sends one 20 ms Opus frame of this pilot's voice to everyone in the lobby, through the
## host (#3297); false when it is no voice frame, nobody is there or the run has started.
func speak(opus: PackedByteArray) -> bool:
	return lobby.voice.speak(lobby, _host, opus)


## Gives the lobby this pilot's base `card` (#3292; empty for none), sent once the
## host has let them in; `check` judges the others' (`CoopLobbyCards.check`).
func offer_card(card: PackedByteArray, check: Callable = Callable()) -> void:
	lobby.cards.check = check
	_card = card
	card_offered = true


## This pilot's ship and card as a deal left them (#3336). The host decides whether it
## takes them (`CoopLobbyRenewals`); not after the launch.
func renew(ship: String, card: PackedByteArray) -> void:
	if is_in() and lobby.launched == null and _host != null and _host.is_active():
		lobby.cards.renew(lobby.my_id, card)
		_host.send(0, CoopLobbyMessages.encode_renew(ship, lobby.cards.bytes_of(lobby.my_id)), ENetPacketPeer.FLAG_RELIABLE)


## After the launch, as often as there is a frame until the game starts: answers the host,
## which then knows that this player is still on the way (#3148), and hears from them when
## there is no game after all (`CoopLobbyGather.failure`, #3331).
func keep_open() -> void:
	while _connection != null:
		var event: Array = _connection.service(0)
		var type: int = event[0]
		if type == ENetConnection.EVENT_NONE or type == ENetConnection.EVENT_ERROR:
			return
		if type == ENetConnection.EVENT_DISCONNECT:
			_end(HOST_CLOSED)
		elif type == ENetConnection.EVENT_RECEIVE:
			var bytes: PackedByteArray = _host.get_packet()
			if event[3] != NetVoice.CHANNEL and (lobby.apply(bytes) != "" or lobby.refusal != ""):
				_end(HOST_CLOSED)


func is_open() -> bool:
	return _connection != null


## This pilot is home again from a launch without the game (#3331), and back in the lobby.
## The host is told, unless it was the host who said so.
func come_home() -> void:
	if lobby.launched == null or not _host.is_active():
		return
	lobby.call_off("")
	_host.send(0, CoopLobbyGather.encode(CoopLobbyGather.HOME, ""), ENetPacketPeer.FLAG_RELIABLE)
	_connection.flush()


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
	lobby.deal_desk.end(CoopLobbyDeal.GONE)


## Not after the launch: this player is then on the way into the game.
func _send_card() -> void:
	if not card_offered or _card_sent or not is_in() or lobby.launched != null or not _host.is_active():
		return
	_card_sent = true
	lobby.cards.put(lobby.my_id, _card)
	_host.send(0, CoopLobbyMessages.encode_card(0, lobby.cards.bytes_of(lobby.my_id)), ENetPacketPeer.FLAG_RELIABLE)


## Voice or a pose. A bad one is dropped: it is no reason to leave the lobby.
func _hear(bytes: PackedByteArray) -> void:
	if lobby.voice.hear(lobby, bytes):
		return
	var message: Dictionary = CoopLobbyMessages.decode(bytes)
	if message.get("type") == CoopLobbyMessages.POSE:
		lobby.poses.hear(lobby, message["id"], message)


func _send_pose() -> void:
	var pose: PackedByteArray = lobby.poses.take_due(lobby)
	if not pose.is_empty() and _host.is_active():
		_host.send(CoopLobbyPoses.CHANNEL, pose, CoopLobbyPoses.FLAGS)


## What this pilot did at the terminal (#3335); not after the launch, which closed the list.
func _send_deal(now: float) -> void:
	if is_in() and lobby.launched == null and _host.is_active():
		for bytes: PackedByteArray in lobby.deal_desk.take_due(lobby.my_id, now):
			_host.send(0, bytes, ENetPacketPeer.FLAG_RELIABLE)


func _end(reason: String) -> void:
	if problem == "":
		problem = reason
	stop()
