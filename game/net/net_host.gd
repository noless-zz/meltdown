class_name NetHost
extends RefCounted

## The authoritative end of a networked game: owns the only `Sim` that counts,
## one ship per client, and steps it in lockstep with its clients' inputs
## (MP-2). Talks ENet directly with no nodes or scene multiplayer, and runs only
## when the caller calls `poll`, so the same code can run inside a headless
## dedicated server or beside a local player (MP-3, ARC-1).
##
## `door` decides who gets in and which ship each player flies: hello and
## protocol check (MP-11), welcome (#2291) and rejoin (#2303). `NetHostInbox`
## handles the players' messages and `NetHostTicks` steps the sim (#3029).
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
## Joiners' votes for the next shaft not yet counted, oldest first, each {"ship",
## "level_index", "kind"} (#2700, #3151); the co-op run counts them (`CoopNextLevel`).
var shaft_picks: Array[Dictionary] = []
## Joiners' presses on the escape screen not yet counted: the index of the level
## escaped by ship (#3152, `CoopEscapeTogether`).
var escape_presses: Dictionary[int, int] = {}
## The time `poll` was given so far, for what the team waits for (`CoopTeamWait`).
var time_msec: int = 0
## Inputs per tick from the clients, null until they arrive: put in by
## `NetHostInbox`, taken by `NetHostTicks`.
var pending: NetInputTable = null

var _connection: ENetConnection = null


## `game_sim` must have one ship per expected client; `build` is the build
## string sent in the host's hello.
func _init(game_sim: Sim, build: String = "") -> void:
	sim = game_sim
	var ships: int = game_sim.ships.size() if game_sim != null else 0
	slots = NetSlots.new(ships)
	door = NetHostDoor.new(game_sim, slots, build, send)
	pending = NetInputTable.new(ships)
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
	time_msec += maxi(elapsed_msec, 0)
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
				NetHostInbox.receive(self, peer, bytes)
			else:
				link.push(peer, bytes)
		elif type == ENetConnection.EVENT_CONNECT:
			rules.apply(peer)
		elif type == ENetConnection.EVENT_DISCONNECT:
			_drop(peer)
	if link != null:
		for packet: Dictionary in link.take_due():
			NetHostInbox.receive(self, packet["peer"], packet["bytes"])
	if started:
		quiet.pass_time(elapsed_msec)
	var stepped: int = NetHostTicks.step_ready(self)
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


## The ships whose players are in the game now, in ship order.
func present_ships() -> Array[int]:
	var here: Array[int] = []
	for ship: int in door.clients.size():
		if door.clients[ship] != null:
			here.append(ship)
	return here


## Sends `bytes` reliably to the player flying `ship` (#2391: the next co-op
## level, one player at a time). False when that ship has no player now.
func send_to_ship(ship: int, bytes: PackedByteArray) -> bool:
	if _connection == null or bytes.is_empty() or ship < 0 or ship >= door.clients.size() \
			or door.clients[ship] == null:
		return false
	send(door.clients[ship], bytes)
	_connection.flush()
	return true


## Clients accepted since the start, gone or not.
func accepted_count() -> int:
	return door.clients.size()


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
	pending.clear_ship(ship)
	shaft_picks = shaft_picks.filter(func(pick: Dictionary) -> bool: return int(pick["ship"]) != ship)
	quiet.clear(ship)


## `bytes` to every player; a client at `tick` still needs them.
func send_all(tick: int, bytes: PackedByteArray) -> void:
	history.keep(tick, bytes)
	for peer: ENetPacketPeer in door.clients:
		if peer != null:
			send(peer, bytes)


func send(peer: ENetPacketPeer, bytes: PackedByteArray, flags: int = ENetPacketPeer.FLAG_RELIABLE) -> void:
	meter.sent(peer, bytes.size())
	peer.send(history.channel_of(peer), bytes, flags)
