class_name NetHost
extends RefCounted

## The authoritative end of a networked game: owns the only `Sim` that counts,
## one ship per client, and steps it in lockstep with its clients' inputs
## (MP-2). Talks ENet directly with no nodes or scene multiplayer, and runs only
## when the caller calls `poll`, so the same code can run inside a headless
## dedicated server or beside a local player (MP-3, ARC-1).
##
## `door` decides who gets in and which ship each player flies: hello and
## protocol check (MP-11), welcome (#2291) and rejoin (#2303).
##
## A client that drops once the game has started keeps its ship for
## `NetSlots.REJOIN_TICKS` (#2303, MP-8). Meanwhile its ship takes no input:
## the host applies an empty one for it every tick and the others play on. When
## the hold runs out the ship is lost: every client is told the tick, and host
## and clients take the ship's hull to zero before stepping it.
##
## Tick `t` is stepped once every client's input for `t` has arrived. A client
## that keeps it waiting too long is `quiet`: its ship then takes neutral input
## until it answers, so one bad connection does not stop the others (#2928).
## The clients never guess: after the step each is sent every ship's applied input for
## `t` in one message (#2350) and, every `HASH_INTERVAL` ticks, the host's state hash.
## A head direction is passed on unreliably to the others and kept in `heads`; it
## never reaches the sim or the hash (#2305).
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
## True once the game may tick (`NetHostDoor.started`).
var started: bool:
	get:
		return door.started
## Why each refused client was refused, in order.
var refusals: Array[String]:
	get:
		return door.refusals
## The most recent problem with the socket, a client or a packet; empty if none.
var error: String = ""
## Accepted clients away now, so a dedicated server knows when all have left.
var left: int:
	get:
		return door.left
## Bytes sent and received, for the MP-7 bandwidth check (#2287).
var meter: NetMeter = NetMeter.new()
## Conditions every packet received, for tests; null hands them on at once.
var link: NetLink = null
## Tokens, dropped and lost ships (#2303).
var slots: NetSlots = null
## Players the game goes on without until they answer (#2928).
var quiet: QuietPlayers = QuietPlayers.new()
## Players who dropped and came back.
var rejoins: int:
	get:
		return door.rejoins
## Who is in the game and which ship each flies.
var door: NetHostDoor = null
## Every player's newest head direction (#2305).
var heads: NetHeads = NetHeads.new()
## How long a connection may be cut, and what was sent lately, for a player who missed it (#3005).
var rules: ConnectionRules = ConnectionRules.new()
var history: NetHistory = null
## Voice frames passed between players on their own channel (#2310).
var voice: NetVoice = NetVoice.new()
## Joiners' shaft picks not yet taken, oldest first, each {"ship", "level_index",
## "kind"} (#2700); the co-op run takes the first valid one (`CoopNextLevel`).
var shaft_picks: Array[Dictionary] = []

var _connection: ENetConnection = null
## Inputs per tick from the clients, null until they arrive.
var _pending: NetInputTable = null


## `game_sim` must have one ship per expected client; `build` is the build
## string sent in the host's hello.
func _init(game_sim: Sim, build: String = "") -> void:
	sim = game_sim
	var ships: int = game_sim.ships.size() if game_sim != null else 0
	slots = NetSlots.new(ships)
	door = NetHostDoor.new(game_sim, slots, build, _send)
	_pending = NetInputTable.new(ships)
	history = NetHistory.new(rules)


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
## complete. `elapsed_msec` is the real time since the last call, which the
## voice budget and the wait for a quiet player count. It has no default: a host
## polled without time never refills its talkers' credit and goes silent after
## the burst (#2310), and waits for a quiet player for ever (#2928).
## Returns the number of ticks stepped.
func poll(elapsed_msec: int) -> int:
	if _connection == null:
		return 0
	voice.pass_time(elapsed_msec)
	history.pass_time(elapsed_msec)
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
				var ship: int = door.ship_of(peer)
				if ship >= 0:
					voice.relay(peer, ship, door.clients, meter, bytes)
			elif link == null:
				_receive(peer, bytes)
			else:
				link.push(peer, bytes)
		elif type == ENetConnection.EVENT_CONNECT:
			rules.apply(peer)
		elif type == ENetConnection.EVENT_DISCONNECT:
			_drop(peer)
	if link != null:
		for packet: Dictionary in link.take_due():
			_receive(packet["peer"], packet["bytes"])
	if started:
		quiet.pass_time(elapsed_msec)
	var stepped: int = _step_ready_ticks()
	meter.flush()
	_connection.flush()
	return stepped


## Closes the socket; clients see a disconnect.
func stop() -> void:
	if _connection == null:
		return
	for peer: ENetPacketPeer in door.clients:
		if peer != null and peer.is_active():  # A client that left has no connection to close (#2292).
			peer.peer_disconnect()
	_connection.flush()
	_connection.destroy()
	_connection = null


## Number of clients connected and flying their ship.
func client_count() -> int:
	return door.clients.size() - door.clients.count(null)


## Sends `bytes` reliably to the player flying `ship` (#2391: the next co-op
## level, one player at a time). False when that ship has no player now.
func send_to_ship(ship: int, bytes: PackedByteArray) -> bool:
	if _connection == null or bytes.is_empty() or ship < 0 or ship >= door.clients.size() \
			or door.clients[ship] == null:
		return false
	_send(door.clients[ship], bytes)
	_connection.flush()
	return true


## Clients accepted since the start, gone or not.
func accepted_count() -> int:
	return door.clients.size()


func _receive(peer: ENetPacketPeer, bytes: PackedByteArray) -> void:
	if door.is_refused(peer):
		return
	var message: Dictionary = NetMessages.decode(bytes)
	if door.admit(peer, message):
		return
	var ship: int = door.ship_of(peer)
	if message.has("error"):
		error = "ship %d sent a bad packet: %s" % [ship, message["error"]]
		return
	if message["type"] == NetSessionMessages.TYPE_HEAD:
		_relay_head(peer, ship, message)
	if message["type"] == NetSessionMessages.TYPE_SHAFT_PICK and ship >= 0:
		shaft_picks.append({"ship": ship, "level_index": message["level_index"], "kind": message["kind"]})
	if message["type"] == NetSessionMessages.TYPE_RESYNC and ship >= 0:
		door.send_state(peer)  # Only to a player in the game: it is large (#2931).
	if message["type"] == NetSessionMessages.TYPE_CATCH_UP and ship >= 0:
		for missed: PackedByteArray in history.answer(peer, message["attempt"], message["tick"], sim.tick):
			_send(peer, missed)
	if message["type"] != NetMessages.TYPE_INPUT:
		return
	var tick: int = message["tick"]
	quiet.clear(ship)
	# The game went on without this player: the tick was flown with neutral input.
	if tick < sim.tick:
		return
	if tick >= sim.tick + MAX_INPUT_LEAD:
		error = "ship %d sent input for tick %d while the host is at %d" % [ship, tick, sim.tick]
		return
	# The connection decides the ship, not the packet: a client cannot fly
	# someone else's ship by writing another index.
	_pending.put(tick, ship, message["input"])


## Before the first level's start a lost client means the game cannot start;
## otherwise the ship waits for its player and takes no input (#2303, #2957).
func _drop(peer: ENetPacketPeer) -> void:
	history.forget(peer)
	var ship: int = door.disconnected(peer)
	if ship < 0:
		return
	if not started and not door.seats_kept:
		error = "client for ship %d disconnected before the start" % ship
		return
	# Inputs it sent ahead are not used: from the drop on it takes none.
	_pending.clear_ship(ship)
	quiet.clear(ship)


func _step_ready_ticks() -> int:
	var stepped: int = 0
	# With every player away or quiet the game waits rather than racing ahead.
	while started and _is_flown():
		# A missing player's ship is lost when its hold runs out, or once it is all
		# that keeps the level from ending (#2957).
		for ship: int in slots.expire(sim.tick) + slots.holding_up(sim):
			_send_all(sim.tick, NetSessionMessages.encode_ship_lost(sim.tick, ship))
			NetSlots.lose_ship(sim, ship)
		var missing: Array[int] = _missing_players()
		if not missing.all(quiet.is_quiet):
			if quiet.give_up_on(missing):
				continue
			break
		var applied: int = sim.tick
		# A ship without its player, or with a quiet one, flies idle: its slot is empty.
		var inputs: Array[ShipInput] = _pending.take(applied)
		sim.step(inputs)
		stepped += 1
		quiet.stepped(missing)
		# One message per tick to each player, every ship's input in it (#2350).
		_send_all(applied, NetMessages.encode_tick(applied, inputs))
		if sim.tick % HASH_INTERVAL == 0:
			_send_all(sim.tick, NetMessages.encode_state_hash(sim.tick, sim.state_hash()))
	return stepped


## True while some player is here and answering, who sets the game's pace.
func _is_flown() -> bool:
	return range(door.clients.size()).any(func(ship: int) -> bool:
			return door.clients[ship] != null and not quiet.is_quiet(ship))


## Ships with a player here whose input for the due tick has not come.
func _missing_players() -> Array[int]:
	return _pending.missing(sim.tick).filter(func(ship: int) -> bool: return door.clients[ship] != null)


## `bytes` to every player; a client at `tick` still needs them.
func _send_all(tick: int, bytes: PackedByteArray) -> void:
	history.keep(tick, bytes)
	for peer: ENetPacketPeer in door.clients:
		if peer != null:
			_send(peer, bytes)


func _send(peer: ENetPacketPeer, bytes: PackedByteArray, flags: int = ENetPacketPeer.FLAG_RELIABLE) -> void:
	meter.sent(peer, bytes.size())
	peer.send(history.channel_of(peer), bytes, flags)


func _relay_head(peer: ENetPacketPeer, ship: int, message: Dictionary) -> void:
	var bytes: PackedByteArray = heads.relay(ship, message)
	for other: ENetPacketPeer in door.clients:
		if other != null and other != peer and not bytes.is_empty():
			_send(other, bytes, ENetPacketPeer.FLAG_UNSEQUENCED)
