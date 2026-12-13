class_name NetClient
extends RefCounted

## One player's end of a networked game. Sends its ship's input for each tick
## to the host and runs its own `Sim` purely from the inputs the host says it
## applied, so it can never step a tick the host did not (MP-2). That sim
## trails the host by the round trip. With `enable_prediction` the player's own
## ship is also flown ahead in `prediction.predicted` (#2291, MP-6): input is
## then sampled by `tick_local`, once per 60 Hz tick, instead of in `poll`.
##
## A player who dropped comes back with a new client: `rejoin_as` the ship and
## token from the old one's welcome, then `connect_to`. Its sim, built like the
## host's, is replaced by the agreed state the host sends, and it carries on
## from that tick (#2303, MP-8).
##
## With a `head_source` the player's head direction goes out beside the inputs,
## in its own small unreliable message every `NetHeads.INTERVAL_TICKS`, and
## the other players' heads land in `heads`; neither touches `sim` (#2305).
##
## Every state hash the host sends is compared with this sim's hash at the same
## tick; a difference is recorded in `desyncs` with the tick. Like `NetHost`,
## it uses ENet directly, holds no nodes and runs only when `poll` is called
## (MP-3, ARC-1).

## Ticks of input the client may send ahead of its own sim. Small, so a client
## is never more than a few ticks of input ahead of what it has seen applied.
const INPUT_LEAD: int = 3

var sim: Sim
## True once the host has answered the hello with a matching protocol.
var accepted: bool = false
## Why the host refused this client; empty unless refused (MP-11).
var refusal: String = ""
## The most recent problem with the socket or a packet; empty if none.
var error: String = ""
## True once the connection is gone, for whatever reason.
var disconnected: bool = false
## The host's build string from its hello, for a mismatch report.
var host_build: String = ""
## State hashes that matched the host's.
var hash_checks: int:
	get:
		return _hashes.matched
## One `{"tick", "host_hash", "client_hash"}` per mismatched hash, in order.
var desyncs: Array[Dictionary]:
	get:
		return _hashes.desyncs
## Bytes sent and received, for the MP-7 bandwidth check (#2287).
var meter: NetMeter = NetMeter.new()
## Which ship this client flies, from the host's welcome; -1 until then.
var own_ship: int = -1
## The token that takes `own_ship` back after a drop, from the welcome.
var rejoin_token: int = -1
## The tick the host's agreed state arrived at after a rejoin, or -1.
var rejoined_at: int = -1
## The own ship flown ahead of `sim`, or null without prediction.
var prediction: ClientPrediction = null
## Conditions every packet received, for tests (#2286); null hands them on at once.
var link: NetLink = null
## Returns where the player looks, a `Vector3` in the ship's frame; unset sends none.
var head_source: Callable = Callable()
## Returns whether the player holds the map up, sent with the head (#2306).
var map_source: Callable = Callable()
## The other players' newest head directions, from the host (#2305).
var heads: NetHeads = NetHeads.new()
## Voice: this player's frames out, the others' in to `voice.inbox` (#2310).
var voice: NetVoice = NetVoice.new()
## Head messages sent.
var heads_sent: int = 0

var _input_source: ShipInputSource
var _build: String = ""
var _protocol: int = NetMessages.PROTOCOL_VERSION
var _connection: ENetConnection = null
var _host: ENetPacketPeer = null
## The next tick this client will send input for.
var _next_send_tick: int = 0
## Tick to one input per ship, as relayed by the host.
var _relayed: Dictionary[int, Array] = {}
var _hashes: NetHashCheck = NetHashCheck.new()
## The inputs of the last tick `sim` stepped, for the prediction's guesses.
var _last_applied: Array[ShipInput] = []
## Ships the host said were lost before each tick (#2303).
var _losses: Dictionary[int, Array] = {}
## Set by `rejoin_as`: nothing is sent or stepped until the state arrives.
var _rejoin_ship: int = -1
var _awaiting_state: bool = false


## `client_sim` must be built exactly as the host's (seed, ship count, loadout,
## robots), or the first hash check reports a desync. `protocol` exists so a
## test can play an older or newer build.
func _init(client_sim: Sim, input_source: ShipInputSource = null, build: String = "",
		protocol: int = NetMessages.PROTOCOL_VERSION) -> void:
	sim = client_sim
	_input_source = input_source if input_source != null else ShipInputSource.new()
	_build = build
	_protocol = protocol


## Flies this client's ship ahead of the agreed sim from now on; call before
## connecting. Returns the prediction, whose `predicted` sim an input source
## should read.
func enable_prediction() -> ClientPrediction:
	prediction = ClientPrediction.new(sim)
	return prediction


## Takes back `ship` after a drop with the `token` its welcome carried; call
## before `connect_to`.
func rejoin_as(ship: int, token: int) -> void:
	_rejoin_ship = ship
	rejoin_token = token
	_awaiting_state = true


## Replaces the input source, for one that reads `prediction.predicted`.
func set_input_source(source: ShipInputSource) -> void:
	_input_source = source


## With prediction on, samples this client's input for the next local tick,
## flies it at once and sends it. Called once per 60 Hz tick; returns false
## when it cannot yet (no welcome, or `ClientPrediction.MAX_AHEAD` ticks ahead
## of the agreed sim).
func tick_local() -> bool:
	if prediction == null or not accepted or disconnected or _awaiting_state \
			or not prediction.can_sample(sim.tick):
		return false
	var input: ShipInput = _input_source.next_input(prediction.local_tick)
	var bytes: PackedByteArray = NetMessages.encode_input(prediction.local_tick, 0, input)
	if bytes.is_empty():
		error = "input for tick %d does not fit a packet" % prediction.local_tick
		return false
	_send(bytes)
	_send_head(prediction.local_tick)
	prediction.apply_own(input)
	return true


## Starts connecting; the hello goes out once ENet reports the connection.
func connect_to(host_port: int, address: String = "127.0.0.1") -> Error:
	_connection = ENetConnection.new()
	var result: Error = _connection.create_host(1, NetVoice.CHANNELS)
	if result == OK:
		_host = _connection.connect_to_host(address, host_port, NetVoice.CHANNELS)
		if _host == null:
			result = ERR_CANT_CONNECT
	if result != OK:
		error = "could not connect to %s:%d (%s)" % [address, host_port, error_string(result)]
		_connection = null
	return result


## Handles every waiting network event, steps every tick whose relayed inputs
## are complete and sends input up to `INPUT_LEAD` ticks ahead. Returns the
## number of ticks stepped.
func poll() -> int:
	if _connection == null:
		return 0
	while true:
		var event: Array = _connection.service(0)
		var type: int = event[0]
		if type == ENetConnection.EVENT_NONE:
			break
		if type == ENetConnection.EVENT_ERROR:
			error = "the client socket failed"
			break
		if type == ENetConnection.EVENT_CONNECT:
			_send(NetMessages.encode_hello(_build, _protocol))
			if _rejoin_ship >= 0:
				_send(NetSessionMessages.encode_rejoin(_rejoin_ship, rejoin_token))
		elif type == ENetConnection.EVENT_DISCONNECT:
			_on_disconnect(event[2])
			break
		elif type == ENetConnection.EVENT_RECEIVE:
			var bytes: PackedByteArray = _host.get_packet()
			meter.received(_host, bytes.size(), event[3] != NetVoice.CHANNEL)
			if event[3] == NetVoice.CHANNEL:
				voice.hear(bytes, own_ship)
			elif link == null:
				_receive(bytes)
			else:
				link.push(_host, bytes)
	if _connection == null:
		return 0
	if link != null:
		for packet: Dictionary in link.take_due():
			_receive(packet["bytes"])
	var stepped: int = _step_ready_ticks()
	if prediction != null and stepped > 0:
		prediction.on_agreed(sim, _last_applied)
	_send_inputs()
	meter.flush()
	_connection.flush()
	return stepped


## Sends one 20 ms Opus frame of this player's voice; false before the
## welcome, after a disconnect, or when `opus` is not a voice frame.
func speak(opus: PackedByteArray) -> bool:
	if not accepted or disconnected or _host == null:
		return false
	return voice.speak(_host, meter, opus)


## Closes the connection.
func stop() -> void:
	if _connection == null:
		return
	if _host != null and not disconnected:
		_host.peer_disconnect()
		_connection.flush()
	_connection.destroy()
	_connection = null
	disconnected = true


func _receive(bytes: PackedByteArray) -> void:
	var message: Dictionary = NetMessages.decode(bytes)
	if message.has("error"):
		if not accepted and refusal.is_empty():
			refusal = "host refused: %s" % message["error"]
		else:
			error = "bad packet from host: %s" % message["error"]
		return
	match int(message["type"]):
		NetMessages.TYPE_HELLO:
			host_build = message["build"]
			if message["protocol"] != _protocol:
				refusal = "host refused: protocol version mismatch: host %d (build %s), this client %d" \
						% [message["protocol"], host_build, _protocol]
			else:
				accepted = true
		NetMessages.TYPE_TICK:
			_store_tick(message)
		NetSessionMessages.TYPE_WELCOME:
			own_ship = message["ship"]
			rejoin_token = message["token"]
			if prediction != null and not _awaiting_state:
				prediction.own_ship = own_ship
		NetSessionMessages.TYPE_STATE:
			_take_state(message["tick"], message["state"])
		NetSessionMessages.TYPE_SHIP_LOST:
			if not _losses.has(message["tick"]):
				_losses[message["tick"]] = []
			_losses[message["tick"]].append(message["ship"])
		NetMessages.TYPE_STATE_HASH:
			_hashes.host(message["tick"], message["hash"])
		NetSessionMessages.TYPE_HEAD:
			heads.take(message["ship"], message["sequence"], message["direction"], message["map_held"])


func _store_tick(message: Dictionary) -> void:
	var tick: int = message["tick"]
	var inputs: Array[ShipInput] = message["inputs"]
	if tick < sim.tick or inputs.size() != sim.ships.size():
		error = "host relayed %d ships for tick %d while this client is at %d with %d ships" \
				% [inputs.size(), tick, sim.tick, sim.ships.size()]
		return
	var slots: Array = []
	slots.assign(inputs)
	_relayed[tick] = slots


func _step_ready_ticks() -> int:
	var stepped: int = 0
	while _relayed.has(sim.tick) and not _relayed[sim.tick].has(null):
		var inputs: Array[ShipInput] = []
		inputs.assign(_relayed[sim.tick])
		_relayed.erase(sim.tick)
		for ship: int in _losses.get(sim.tick, []):
			NetSlots.lose_ship(sim, ship)
		_losses.erase(sim.tick)
		sim.step(inputs)
		_last_applied = inputs
		stepped += 1
		if sim.tick % NetHost.HASH_INTERVAL == 0:
			_hashes.own(sim.tick, sim.state_hash())
	return stepped


## The agreed state after a rejoin: everything before it is the host's.
func _take_state(tick: int, state: PackedByteArray) -> void:
	if not _awaiting_state:
		error = "host sent a state this client did not ask for"
		return
	var problem: String = SimWire.decode(state, sim)
	if not problem.is_empty() or sim.tick != tick:
		error = "the host's state for tick %d could not be read: %s" % [tick, problem]
		return
	_awaiting_state = false
	_hashes.clear_waiting()
	rejoined_at = tick
	_next_send_tick = tick
	if prediction != null:
		prediction.restart(sim, own_ship)


func _send_inputs() -> void:
	if not accepted or disconnected or prediction != null or _awaiting_state:
		return
	while _next_send_tick < sim.tick + INPUT_LEAD:
		var input: ShipInput = _input_source.next_input(_next_send_tick)
		# The host fills in the ship from the connection, so 0 is sent here.
		var bytes: PackedByteArray = NetMessages.encode_input(_next_send_tick, 0, input)
		if bytes.is_empty():
			error = "input for tick %d does not fit a packet" % _next_send_tick
			return
		_send(bytes)
		_send_head(_next_send_tick)
		_next_send_tick += 1


func _send(bytes: PackedByteArray, flags: int = ENetPacketPeer.FLAG_RELIABLE) -> void:
	meter.sent(_host, bytes.size())
	_host.send(NetHost.CHANNEL, bytes, flags)


## The head rides with the input of every due tick, numbered by that tick so a
## late one is ignored; unsequenced, so a lost one is never waited for.
func _send_head(tick: int) -> void:
	if not head_source.is_valid() or not NetHeads.due(tick):
		return
	var map_held: bool = map_source.is_valid() and map_source.call()
	_send(NetSessionMessages.encode_head(0, tick, head_source.call(), map_held), ENetPacketPeer.FLAG_UNSEQUENCED)
	heads_sent += 1


func _on_disconnect(reason: int) -> void:
	disconnected = true
	accepted = false
	if refusal.is_empty():
		refusal = NetSessionMessages.refusal_text(reason)
		if refusal.is_empty():
			error = "disconnected from the host at tick %d" % sim.tick
	_connection.destroy()
	_connection = null
