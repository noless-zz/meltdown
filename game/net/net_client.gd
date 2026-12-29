class_name NetClient
extends RefCounted

## One player's end of a networked game. Sends its ship's input for each tick
## to the host and keeps the agreed game in `lockstep`, stepped purely from the
## inputs the host says it applied (MP-2); `sim` is that agreed sim. With `enable_prediction` the player's own
## ship is also flown ahead in `prediction.predicted` (#2291, MP-6): input is
## then sampled by `tick_local`, once per 60 Hz tick, instead of in `poll`.
##
## A player who dropped comes back with a new client: `rejoin_as` the ship and
## token from the old one's welcome, then `connect_to`. Its sim, built like the
## host's, is replaced by the agreed state the host sends, and it carries on
## from that tick (#2303, MP-8).
##
## With `heads.source` set the player's head goes out beside the inputs and the
## other players' heads land in `heads`; neither touches `sim` (#2305).
##
## A state hash that differs from the host's is recorded in `desyncs` with the
## tick, and `resync` asks the host for its state, to carry on from (#2931). Like `NetHost`, it uses ENet directly, holds no nodes and runs only
## when `poll` is called (MP-3, ARC-1). `NetClientInbox` handles each message
## from the host and `NetClientOutbox` sends the client's own.

## Ticks of input the client may send ahead of its own sim. Small, so a client
## is never more than a few ticks of input ahead of what it has seen applied.
const INPUT_LEAD: int = 3

## The agreed game, its hash checks and the inputs it last stepped with.
var lockstep: NetLockstep = null
## The agreed sim, which trails the host by the round trip.
var sim: Sim:
	get:
		return lockstep.sim
## True once the host has answered the hello with a matching protocol.
var accepted: bool = false
## True once the hello has gone out: the welcome is a round trip away (`LeadKeeper`, #3095).
var greeted: bool = false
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
		return lockstep.hashes.matched
	set(value):
		lockstep.hashes.matched = value
## The tick of the first state hash that matched the host's; -1 until one has.
var first_hash_match: int:
	get:
		return lockstep.hashes.first_match
## One `{"tick", "host_hash", "client_hash"}` per mismatched hash, in order.
var desyncs: Array[Dictionary]:
	get:
		return lockstep.hashes.desyncs
## Asks for the host's state after such a difference (#2931).
var resync: NetResync = NetResync.new()
## Asks for the ticks missed in a cut (#3005).
var catch_up: NetCatchUp = NetCatchUp.new()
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
## The other players' newest head directions, where this one looks and whether it holds the map (#2305, #2306).
var heads: NetHeads = NetHeads.new()
## Voice: this player's frames out, the others' in to `voice.inbox` (#2310).
var voice: NetVoice = NetVoice.new()
## Called with this client after each tick `sim` steps, the agreed state (#2306).
var agreed_tick: Callable = Callable()
## The host's last next-level message after a co-op shaft choice (#2391), as
## `NetSessionMessages.decode` gives it; empty until one comes.
var next_level: Dictionary = {}
## What the host last said of the team's vote for the next shaft (#3151), decoded
## likewise; empty until a vote is in.
var shaft_votes: Dictionary = {}
## What the host last said of the team on the escape screen (#3152), decoded likewise.
var escape_team: Dictionary = {}
## True once the host has said that it suspended the team's run (#3209).
var run_suspended: bool = false
## Sends to the host; it shares `meter` and `heads`, so neither is replaced.
var outbox: NetClientOutbox = NetClientOutbox.new(meter, heads)
## For `NetClientInbox`: the protocol this client speaks, the ship `rejoin_as`
## asked for (or -1), and whether nothing is sent or stepped until the host's
## state arrives.
var protocol: int = NetMessages.PROTOCOL_VERSION
var rejoin_ship: int = -1
var awaiting_state: bool = false

var _input_source: ShipInputSource
var _build: String = ""
var _connection: ENetConnection = null
var _host: ENetPacketPeer = null


## `client_sim` must be built exactly as the host's (seed, ship count, loadout,
## robots), or the first hash check reports a desync. `client_protocol` exists so
## a test can play an older or newer build.
func _init(client_sim: Sim, input_source: ShipInputSource = null, build: String = "",
		client_protocol: int = NetMessages.PROTOCOL_VERSION) -> void:
	lockstep = NetLockstep.new(client_sim)
	lockstep.after_step = _on_agreed_step
	_input_source = input_source if input_source != null else ShipInputSource.new()
	_build = build
	protocol = client_protocol


## Flies this client's ship ahead of the agreed sim from now on; call before
## connecting. Returns the prediction, whose `predicted` sim an input source
## should read.
func enable_prediction() -> ClientPrediction:
	prediction = ClientPrediction.new(sim)
	return prediction


## Takes back `ship` after a drop with the `token` its welcome carried; call
## before `connect_to`. Not `running`: a run's next level (#2957), which sends a
## state only to a player who comes after its start.
func rejoin_as(ship: int, token: int, running: bool = true) -> void:
	rejoin_ship = ship
	rejoin_token = token
	awaiting_state = running


## Replaces the input source, for one that reads `prediction.predicted`.
func set_input_source(source: ShipInputSource) -> void:
	_input_source = source


## With prediction on, samples this client's input for the next local tick,
## flies it at once and sends it. Called once per 60 Hz tick; returns false
## when it cannot yet (no welcome, or `ClientPrediction.MAX_AHEAD` ticks ahead
## of the agreed sim).
func tick_local() -> bool:
	if prediction == null or not accepted or disconnected or awaiting_state \
			or not prediction.can_sample(sim.tick):
		return false
	var input: ShipInput = _input_source.next_input(prediction.local_tick)
	var problem: String = outbox.send_input(prediction.local_tick, input)
	if not problem.is_empty():
		error = problem
		return false
	prediction.apply_own(input)
	return true


## Starts connecting; the hello goes out once ENet reports the connection.
func connect_to(host_port: int, address: String = "127.0.0.1") -> Error:
	_connection = ENetConnection.new()
	var result: Error = _connection.create_host(1, NetVoice.CHANNELS)
	if result == OK:
		_host = _connection.connect_to_host(address, host_port, NetVoice.CHANNELS)
		outbox.host = _host
		if _host == null:
			result = ERR_CANT_CONNECT
	if result != OK:
		error = "could not connect to %s:%d (%s)" % [address, host_port, error_string(result)]
		_connection = null
	return result


## Handles every waiting network event, steps every tick whose relayed inputs
## are complete and sends input up to `INPUT_LEAD` ticks ahead. `elapsed_msec` is
## the time since the last call; without it the client never asks for ticks missed
## in a cut (`catch_up`). Returns the number of ticks stepped.
func poll(elapsed_msec: int = 0) -> int:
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
			catch_up.rules.apply(_host)
			outbox.send(NetMessages.encode_hello(_build, protocol))
			greeted = true
			if rejoin_ship >= 0:
				outbox.send(NetSessionMessages.encode_rejoin(rejoin_ship, rejoin_token))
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
	var stepped: int = lockstep.step_ready()
	if prediction != null and stepped > 0:
		prediction.on_agreed(sim, lockstep.last_applied)
	elif prediction != null:
		prediction.fly_again()
	if resync.should_ask(desyncs, sim.tick, sim.run_seed):
		outbox.send(NetSessionMessages.encode_resync())
	if accepted and not awaiting_state and elapsed_msec > 0:
		var request: PackedByteArray = catch_up.pass_time(elapsed_msec, sim.tick)
		if not request.is_empty():
			outbox.send(request, ENetPacketPeer.FLAG_UNSEQUENCED)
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


## Sends this player's vote for a shaft to the host (#2700, #3151); false when it cannot.
func send_shaft_pick(level_index: int, kind: String) -> bool:
	var bytes: PackedByteArray = NetSessionMessages.encode_shaft_pick(level_index, kind)
	if bytes.is_empty() or _host == null or disconnected:
		return false
	outbox.send(bytes)
	return true


## Tells the host that this pilot has pressed on the escape screen of level
## `level_index` (#3152); false when it cannot.
func send_escape_press(level_index: int) -> bool:
	var bytes: PackedByteArray = NetEscapeMessages.encode_press(level_index)
	if bytes.is_empty() or _host == null or disconnected:
		return false
	outbox.send(bytes)
	return true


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
	NetClientInbox.receive(self, bytes)


func _on_agreed_step() -> void:
	if agreed_tick.is_valid():
		agreed_tick.call(self)


func _send_inputs() -> void:
	if not accepted or disconnected or prediction != null or awaiting_state:
		return
	var problem: String = outbox.send_ahead(_input_source, sim.tick + INPUT_LEAD)
	if not problem.is_empty():
		error = problem


func _on_disconnect(reason: int) -> void:
	disconnected = true
	accepted = false
	if refusal.is_empty():
		refusal = NetSessionMessages.refusal_text(reason)
		if refusal.is_empty():
			error = "disconnected from the host at tick %d" % sim.tick
	_connection.destroy()
	_connection = null
