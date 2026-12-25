class_name NetBot
extends RefCounted

## A remote player stood in by a script, for the hosting check and tests
## (#2311, PRF-9): it says hello, takes the ship the host welcomes it to,
## sends that ship's input from an input source and a head now and then, and
## paces its inputs by the ticks the host relays, as a headset would. It keeps
## no sim: a real player's sim runs on their own headset, so bots run beside a
## hosting headset cost it only what remote players would, the host's sim and
## the network.

var own_ship: int = -1
## True once the host answered the hello with a matching protocol.
var accepted: bool = false
## The most recent problem; empty if none.
var error: String = ""
var disconnected: bool = false
## Ticks the host has stepped, as far as its relays have arrived.
var relayed_tick: int = 0
var inputs_sent: int = 0
## Voice frames the host passed to this bot; it never plays them.
var voice_heard: int = 0
## `(frame: int) -> PackedByteArray`: frame number `frame` of this bot's voice,
## one 20 ms Opus frame, sent at a talker's 50 a second; unset for a silent bot.
var voice_source: Callable = Callable()
## Voice frames this bot sent.
var voice_spoken: int = 0
var heads_sent: int = 0
## Returns where the bot's pilot looks for a tick, a `Vector3` in the ship's frame; unset sends none.
var head_source: Callable = Callable()
## Whether the bot's pilot holds the map up, sent with each head (#2306).
var holds_map: bool = false
## Its pilot has the headset off, sent with each head (#2394).
var away: bool = false

var _source: ShipInputSource
var _build: String = ""
var _connection: ENetConnection = null
var _host: ENetPacketPeer = null
var _next_send_tick: int = 0
var _voice: NetVoice = NetVoice.new()
var _meter: NetMeter = NetMeter.new()


func _init(source: ShipInputSource, build: String = "bot") -> void:
	_source = source
	_build = build


func connect_to(host_port: int, address: String = "127.0.0.1") -> Error:
	_connection = ENetConnection.new()
	# A player's channels, so the host can pass voice to a bot (#2310).
	var result: Error = _connection.create_host(1, NetVoice.CHANNELS)
	if result == OK:
		_host = _connection.connect_to_host(address, host_port, NetVoice.CHANNELS)
		if _host == null:
			result = ERR_CANT_CONNECT
	if result != OK:
		error = "could not connect to %s:%d (%s)" % [address, host_port, error_string(result)]
		_connection = null
	return result


## Handles every waiting event and sends input up to `NetClient.INPUT_LEAD`
## ticks past the last relayed tick. Returns the inputs sent.
func poll() -> int:
	if _connection == null:
		return 0
	while true:
		var event: Array = _connection.service(0)
		var type: int = event[0]
		if type == ENetConnection.EVENT_NONE:
			break
		if type == ENetConnection.EVENT_ERROR:
			error = "the bot's socket failed"
			break
		if type == ENetConnection.EVENT_CONNECT:
			ConnectionRules.new().apply(_host)
			_send(NetMessages.encode_hello(_build), ENetPacketPeer.FLAG_RELIABLE)
		elif type == ENetConnection.EVENT_DISCONNECT:
			disconnected = true
			_connection.destroy()
			_connection = null
			return 0
		elif type == ENetConnection.EVENT_RECEIVE:
			var bytes: PackedByteArray = _host.get_packet()
			if int(event[3]) == NetVoice.CHANNEL:
				voice_heard += 1  # A bot has no ears; it only counts what it was sent.
			else:
				_receive(bytes)
	var sent: int = 0
	while own_ship >= 0 and _next_send_tick < relayed_tick + NetClient.INPUT_LEAD:
		var tick: int = _next_send_tick
		_send(NetMessages.encode_input(tick, 0, _source.next_input(tick)), ENetPacketPeer.FLAG_RELIABLE)
		if head_source.is_valid() and NetHeads.due(tick):
			_send(NetSessionMessages.encode_head(0, tick, head_source.call(tick), holds_map, away), ENetPacketPeer.FLAG_UNSEQUENCED)
			heads_sent += 1
		_speak_until(tick + 1)
		_next_send_tick += 1
		inputs_sent += 1
		sent += 1
	_connection.flush()
	return sent


func stop() -> void:
	if _connection == null:
		return
	if not disconnected:
		_host.peer_disconnect()
		_connection.flush()
	_connection.destroy()
	_connection = null
	disconnected = true


func _receive(bytes: PackedByteArray) -> void:
	var message: Dictionary = NetMessages.decode(bytes)
	if message.has("error"):
		error = "bad packet from host: %s" % message["error"]
		return
	match int(message["type"]):
		NetMessages.TYPE_HELLO:
			accepted = message["protocol"] == NetMessages.PROTOCOL_VERSION
			if not accepted:
				error = "host protocol %d, bot %d" % [message["protocol"], NetMessages.PROTOCOL_VERSION]
		NetSessionMessages.TYPE_WELCOME:
			own_ship = message["ship"]
		NetMessages.TYPE_TICK:
			relayed_tick = maxi(relayed_tick, int(message["tick"]) + 1)


func _send(bytes: PackedByteArray, flags: int) -> void:
	_host.send(NetHost.CHANNEL, bytes, flags)


## Speaks the frames due by `tick`: 50 a second at 60 ticks a second.
func _speak_until(tick: int) -> void:
	if not voice_source.is_valid():
		return
	while voice_spoken < tick * VoiceMessages.FRAMES_PER_SECOND / NetMeter.TICKS_PER_SECOND:
		if not _voice.speak(_host, _meter, voice_source.call(voice_spoken)):
			return
		voice_spoken += 1
