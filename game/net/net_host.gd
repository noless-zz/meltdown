class_name NetHost
extends RefCounted

## The authoritative end of a networked game: owns the only `Sim` that counts,
## one ship per client, and steps it in lockstep with its clients' inputs
## (MP-2). Talks ENet directly with no nodes or scene multiplayer, and runs only
## when the caller calls `poll`, so the same code can run inside a headless
## dedicated server or beside a local player (MP-3, ARC-1).
##
## A client sends `hello` first. The host answers every hello with its own, so
## the client learns the host's protocol and build, and then refuses a client
## whose protocol differs by disconnecting it with `REFUSED_PROTOCOL` (MP-11).
## Ships are handed out in the order clients are accepted, and each accepted
## client is told its ship in a welcome right after the host's hello (#2291).
##
## A client that drops once the game has started keeps its ship for
## `NetSlots.REJOIN_TICKS` (#2303, MP-8). Meanwhile its ship takes no input:
## the host applies an empty one for it every tick and the others play on. The
## player comes back with a new connection, a hello and then a rejoin carrying
## the token from its welcome; the host welcomes it again and sends the agreed
## state, and from that tick it is in lockstep like the others. When the hold
## runs out the ship is lost: every client is told the tick, and host and
## clients take the ship's hull to zero before stepping it.
##
## Tick `t` is stepped only once every client's input for `t` has arrived:
## guessing a missing input would fork the clients from the host. After the
## step every client is sent one tick message with each ship's applied input
## for `t` (#2350), and, whenever
## the tick count reaches a multiple of `HASH_INTERVAL`, the host's state hash.
##
## A head direction from a client is passed on unreliably to the others and
## kept in `heads`; it never reaches the sim or the hash (#2305).
##
## `meter` counts every byte the host sends and receives (MP-7, #2287). A test
## may set `link` to hold incoming packets back as a slow, lossy link would (#2286).

## Ticks between state hashes sent to the clients: one a second at 60 Hz.
const HASH_INTERVAL: int = 60
## Inputs further ahead of the host's tick than this are dropped, so a client
## cannot make the host buffer without limit. Two seconds at 60 Hz.
const MAX_INPUT_LEAD: int = 120
## ENet disconnect data, so a refused client can tell why.
const REFUSED_PROTOCOL: int = 1
const REFUSED_FULL: int = 2
const REFUSED_NOT_HELLO: int = 3
const REFUSED_REJOIN: int = 4
const CHANNEL: int = 0

var sim: Sim
## The UDP port the host listens on, set by `start`. Port 0 asks the system
## for a free one, which is how tests avoid colliding with each other.
var port: int = 0
## True once every ship has a client; ticks run only from then on.
var started: bool = false
## Why each refused client was refused, in order.
var refusals: Array[String] = []
## The most recent problem with the socket, a client or a packet; empty if none.
var error: String = ""
## Accepted clients away now (dropped and not rejoined), so a dedicated server
## knows when every player has left (#2292, #2303).
var left: int = 0
## Bytes sent and received, for the MP-7 bandwidth check (#2287).
var meter: NetMeter = NetMeter.new()
## Conditions every packet received, for tests; null hands them on at once.
var link: NetLink = null
## Tokens, dropped and lost ships (#2303).
var slots: NetSlots = null
## Players who dropped and came back, in order.
var rejoins: int = 0
## Every player's newest head direction (#2305).
var heads: NetHeads = NetHeads.new()
## Voice frames passed between players on their own channel (#2310).
var voice: NetVoice = NetVoice.new()

var _build: String = ""
var _connection: ENetConnection = null
## Ship index of every accepted client, by its peer.
var _ships: Dictionary[ENetPacketPeer, int] = {}
## Clients in ship order, for relaying; null while a ship's player is away.
var _clients: Array[ENetPacketPeer] = []
## Clients that said hello after the start, until their rejoin arrives.
var _rejoining: Dictionary[ENetPacketPeer, bool] = {}
## Refused clients still waiting to be disconnected; their packets are ignored.
var _refused: Dictionary[ENetPacketPeer, bool] = {}
## Tick to one input per ship, null until it arrives.
var _pending: Dictionary[int, Array] = {}


## `game_sim` must have one ship per expected client; `build` is the build
## string sent in the host's hello.
func _init(game_sim: Sim, build: String = "") -> void:
	sim = game_sim
	_build = build
	slots = NetSlots.new(game_sim.ships.size() if game_sim != null else 0)


## Opens the socket on `address` and `listen_port` (0 for any free port).
## Returns the error instead of retrying, so a test fails rather than hangs.
func start(listen_port: int = 0, address: String = "127.0.0.1") -> Error:
	if sim == null or sim.ships.is_empty():
		error = "the host needs a sim with at least one ship"
		return ERR_INVALID_PARAMETER
	_connection = ENetConnection.new()
	var result: Error = _connection.create_host_bound(address, listen_port, sim.ships.size() + 1, NetVoice.CHANNELS)
	if result != OK:
		error = "could not open %s:%d (%s)" % [address, listen_port, error_string(result)]
		_connection = null
		return result
	port = _connection.get_local_port()
	return OK


## Handles every waiting network event and steps every tick whose inputs are
## complete. Returns the number of ticks stepped.
func poll() -> int:
	if _connection == null:
		return 0
	while true:
		var event: Array = _connection.service(0)
		var type: int = event[0]
		if type == ENetConnection.EVENT_NONE:
			break
		if type == ENetConnection.EVENT_ERROR:
			error = "the host socket failed"
			break
		var peer: ENetPacketPeer = event[1]
		if type == ENetConnection.EVENT_RECEIVE:
			var bytes: PackedByteArray = peer.get_packet()
			meter.received(peer, bytes.size(), event[3] != NetVoice.CHANNEL)
			if event[3] == NetVoice.CHANNEL:
				if _ships.has(peer):
					voice.relay(peer, _ships[peer], _clients, meter, bytes, sim.tick)
			elif link == null:
				_receive(peer, bytes)
			else:
				link.push(peer, bytes)
		elif type == ENetConnection.EVENT_DISCONNECT and _refused.has(peer):
			_refused.erase(peer)
		elif type == ENetConnection.EVENT_DISCONNECT and _rejoining.has(peer):
			_rejoining.erase(peer)
		elif type == ENetConnection.EVENT_DISCONNECT and _ships.has(peer):
			left += 1
			_drop(peer)
	if link != null:
		for packet: Dictionary in link.take_due():
			_receive(packet["peer"], packet["bytes"])
	var stepped: int = _step_ready_ticks()
	meter.flush()
	_connection.flush()
	return stepped


## Closes the socket; clients see a disconnect.
func stop() -> void:
	if _connection == null:
		return
	for peer: ENetPacketPeer in _clients:
		if peer != null and peer.is_active():  # A client that left has no connection to close (#2292).
			peer.peer_disconnect()
	_connection.flush()
	_connection.destroy()
	_connection = null


## Number of clients connected and flying their ship.
func client_count() -> int:
	return _clients.size() - _clients.count(null)


## Clients accepted since the start, gone or not.
func accepted_count() -> int:
	return _clients.size()


func _receive(peer: ENetPacketPeer, bytes: PackedByteArray) -> void:
	if _refused.has(peer):
		return
	var message: Dictionary = NetMessages.decode(bytes)
	if _rejoining.has(peer):
		_rejoin(peer, message)
		return
	if not _ships.has(peer):
		_greet(peer, message)
		return
	if message.has("error"):
		error = "ship %d sent a bad packet: %s" % [_ships[peer], message["error"]]
		return
	if message["type"] == NetSessionMessages.TYPE_HEAD:
		_relay_head(peer, message)
	if message["type"] != NetMessages.TYPE_INPUT:
		return
	var tick: int = message["tick"]
	if tick < sim.tick or tick >= sim.tick + MAX_INPUT_LEAD:
		error = "ship %d sent input for tick %d while the host is at %d" % [_ships[peer], tick, sim.tick]
		return
	if not _pending.has(tick):
		var slots: Array = []
		slots.resize(sim.ships.size())
		_pending[tick] = slots
	# The connection decides the ship, not the packet: a client cannot fly
	# someone else's ship by writing another index.
	var ship: int = _ships[peer]
	if _pending[tick][ship] == null:
		_pending[tick][ship] = message["input"]


## A client's first packet must be a hello with this build's protocol.
func _greet(peer: ENetPacketPeer, message: Dictionary) -> void:
	var is_hello: bool = message.get("type", -1) == NetMessages.TYPE_HELLO
	var reason: int = 0
	if message.has("error"):
		# A protocol mismatch is the one decode error a newer or older build
		# sends on purpose; anything else is not a hello at all.
		is_hello = String(message["error"]).begins_with("protocol version mismatch")
		reason = REFUSED_PROTOCOL if is_hello else REFUSED_NOT_HELLO
		refusals.append(message["error"])
	elif not is_hello:
		reason = REFUSED_NOT_HELLO
		refusals.append("first packet was not a hello")
	if is_hello:
		# Answered even when refusing, so the client can name the host's version.
		_send(peer, NetMessages.encode_hello(_build))
	if reason != 0:
		_refuse(peer, reason)
		return
	if started:
		# Only a player taking back a dropped ship gets in now (#2303).
		_rejoining[peer] = true
		return
	var ship: int = _clients.size()
	_ships[peer] = ship
	_clients.append(peer)
	# Which ship it flies, so the client can predict it (#2291), and the token
	# that takes it back after a drop (#2303).
	_send(peer, NetSessionMessages.encode_welcome(ship, slots.token(ship)))
	started = _clients.size() == sim.ships.size()


## After the start a hello must be followed by a rejoin for a dropped ship.
func _rejoin(peer: ENetPacketPeer, message: Dictionary) -> void:
	_rejoining.erase(peer)
	if message.get("type", -1) != NetSessionMessages.TYPE_REJOIN:
		refusals.append("every ship already has a client")
		_refuse(peer, REFUSED_FULL)
		return
	var ship: int = message["ship"]
	var problem: String = slots.check_rejoin(ship, message["token"])
	if not problem.is_empty():
		refusals.append(problem)
		_refuse(peer, REFUSED_REJOIN)
		return
	slots.rejoin(ship)
	left -= 1
	_ships[peer] = ship
	_clients[ship] = peer
	rejoins += 1
	_send(peer, NetSessionMessages.encode_welcome(ship, slots.token(ship)))
	_send(peer, NetSessionMessages.encode_state(sim.tick, SimWire.encode(sim)))


func _refuse(peer: ENetPacketPeer, reason: int) -> void:
	_refused[peer] = true
	peer.peer_disconnect_later(reason)


## Before the start a lost client means the game cannot start; after it, the
## ship waits for its player (#2303).
func _drop(peer: ENetPacketPeer) -> void:
	var ship: int = _ships[peer]
	if not started:
		error = "client for ship %d disconnected before the start" % ship
		return
	_ships.erase(peer)
	_clients[ship] = null
	slots.drop(ship, sim.tick)
	# Inputs it sent ahead are not used: from the drop on it takes none.
	for tick: int in _pending:
		_pending[tick][ship] = null


func _step_ready_ticks() -> int:
	var stepped: int = 0
	# With every player away the game waits rather than racing ahead.
	while started and client_count() > 0:
		for ship: int in slots.expire(sim.tick):
			_send_all(NetSessionMessages.encode_ship_lost(sim.tick, ship))
			NetSlots.lose_ship(sim, ship)
		if not _is_complete(sim.tick):
			break
		var applied: int = sim.tick
		var inputs: Array[ShipInput] = []
		inputs.assign(_pending[applied])
		_pending.erase(applied)
		for ship: int in inputs.size():
			if slots.is_empty(ship):
				inputs[ship] = ShipInput.new()
		sim.step(inputs)
		stepped += 1
		# One message per tick to each player, every ship's input in it (#2350).
		_send_all(NetMessages.encode_tick(applied, inputs))
		if sim.tick % HASH_INTERVAL == 0:
			_send_all(NetMessages.encode_state_hash(sim.tick, sim.state_hash()))
	return stepped


func _is_complete(tick: int) -> bool:
	if not _pending.has(tick):
		return false
	for ship: int in sim.ships.size():
		if _pending[tick][ship] == null and not slots.is_empty(ship):
			return false
	return true


func _send_all(bytes: PackedByteArray) -> void:
	for peer: ENetPacketPeer in _clients:
		if peer != null:
			_send(peer, bytes)


func _send(peer: ENetPacketPeer, bytes: PackedByteArray, flags: int = ENetPacketPeer.FLAG_RELIABLE) -> void:
	meter.sent(peer, bytes.size())
	peer.send(CHANNEL, bytes, flags)


## As with inputs, the connection names the ship. A stale head is not passed on.
func _relay_head(peer: ENetPacketPeer, message: Dictionary) -> void:
	var ship: int = _ships[peer]
	if not heads.take(ship, message["sequence"], message["direction"], message["map_held"]):
		return
	var bytes: PackedByteArray = NetSessionMessages.encode_head(ship, message["sequence"],
			message["direction"], message["map_held"])
	for other: ENetPacketPeer in _clients:
		if other != null and other != peer:
			_send(other, bytes, ENetPacketPeer.FLAG_UNSEQUENCED)
