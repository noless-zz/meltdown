class_name RelayHostBridge
extends RefCounted

## The host's end of the relay (MP-4, #2295). The host's `RoomClient` holds
## its room on the room-code server; this gives each relayed joiner its own
## connection to the host's game on this machine, so the game sees an
## ordinary client and needs no change. Packets from a seat go to that seat's
## local connection and back, on the channel they came on (`RelayFrames`), so
## voice keeps its own channel (#2310). A joiner that leaves loses its
## connection, and a joiner the game drops (a refused version, a full game)
## loses its seat. A packet too large for the server goes as parts and is put
## back together on the other side (`RelayFrames.parts`, #3047). Holds no nodes
## and runs only when polled (ARC-1).
##
## A code join carries the lobby and then the game over one seat (#2297):
## `phases` is 2, the seat's first phase reaches the lobby's port and its
## second `game_port`. A joiner moving on closes its lobby connection and opens
## one to the game; the lobby dropping a joiner then keeps its seat. Every later
## level adds a phase and moves `game_port`. A player who rejoined on one took a
## new seat and is some phases behind the others (#3117), so what frees a seat
## is which game dropped the joiner (`_is_current_game`), not the seat's phase.

## The host's room connection, already registered.
var room: RoomClient
## The most recent problem; empty if none.
var error: String = ""
## Bytes of game packets handed to the relay, without any header, so a test
## can tell the headers' share of `room.meter` (MP-7).
var sent_to_relay: int = 0
## How many local ports a seat moves through: 1 for a game alone, 2 for a
## lobby then its game.
var phases: int = 1
## The port of a seat's second phase, the game after the lobby; 0 until the
## game is open, and a seat that moves on before then waits.
var game_port: int = 0

var _first_port: int = 0
## Seat to its `_Seat`.
var _seats: Dictionary[int, _Seat] = {}
## Seat to what puts its parted packets back together (#3047); kept while the
## seat moves from the lobby to the game.
var _assemblers: Dictionary[int, RelayAssembler] = {}
## Seat to the newest phase a lobby or game let go while the seat was kept. Its
## joiner is not told and may still send on it; those packets go nowhere, as
## the ports have moved on and the next level's game would refuse them (#3117).
## `RelayFrames.MAX_PHASE` stands for every later game too, so it is never let go.
var _let_go: Dictionary[int, int] = {}


class _Seat:
	var connection: ENetConnection
	var peer: ENetPacketPeer
	var connected: bool = false
	var phase: int = 0
	## The local port it is connected to; 0 while it waits for the game to open.
	var port: int = 0
	## `[channel, packet]` waiting for the connection.
	var waiting: Array[Array] = []


## `first_port` is the local port of a seat's first phase: the host's game,
## or its lobby when `phases` is 2.
func _init(host_room: RoomClient, first_port: int) -> void:
	room = host_room
	_first_port = first_port


## Number of seats with a local connection.
func joiners() -> int:
	return _seats.size()


## Passes everything waiting both ways; call it as often as the game polls.
func poll() -> void:
	room.poll()
	for packet: Array in room.relayed:
		_to_game(packet[0], packet[1])
	room.relayed.clear()
	for gone: int in room.left_seats:
		_close(gone, false)
		_assemblers.erase(gone)
		_let_go.erase(gone)
	room.left_seats.clear()
	for number: int in _seats.keys():
		_poll_seat(number)
	room.poll()


## Sends `packet` to every joiner whose seat is still on its first connection, the lobby's,
## as if it came from there; whether there was one. The caller's next poll, or the close of
## the room, sends it on.
func tell_lobby(packet: PackedByteArray) -> bool:
	var told: bool = false
	for number: int in _seats:
		if _seats[number].phase == 0:
			for part: PackedByteArray in RelayFrames.parts(0, 0, packet):
				room.relay_send(number, part)
			told = true
	return told


func stop() -> void:
	for number: int in _seats.keys():
		_close(number, false)


func _port(phase: int) -> int:
	return _first_port if phase == 0 else game_port


func _to_game(number: int, framed: PackedByteArray) -> void:
	var unwrapped: Dictionary = _assemblers.get_or_add(number, RelayAssembler.new()).take(framed)
	if unwrapped.is_empty() or unwrapped.has("error"):
		if unwrapped.has("error"):
			error = "seat %d: %s" % [number, unwrapped["error"]]
		return
	var phase: int = unwrapped["phase"]
	if phase >= phases or (phase <= _let_go.get(number, -1) and phase < RelayFrames.MAX_PHASE):
		return
	var seat: _Seat = _seats.get(number)
	if seat != null and phase < seat.phase:
		return  # Late from a phase the joiner has left.
	if seat != null and phase > seat.phase:
		_close(number, false, CoopLobbyWay.MOVED_ON)  # Its seat stays.
		seat = null
	if seat == null:
		seat = _open(number, phase)
		if seat == null:
			return
	if seat.connected:
		_pass_to_game(seat.peer, unwrapped["channel"], unwrapped["packet"])
	else:
		seat.waiting.append([unwrapped["channel"], unwrapped["packet"]])


func _open(number: int, phase: int) -> _Seat:
	var seat: _Seat = _Seat.new()
	seat.phase = phase
	_seats[number] = seat
	if _port(phase) == 0:
		return seat  # Waits for the game to open; `_poll_seat` connects it.
	if not _connect(number, seat):
		_seats.erase(number)
		room.release_seat(number)
		return null
	return seat


func _connect(number: int, seat: _Seat) -> bool:
	seat.port = _port(seat.phase)
	seat.connection = ENetConnection.new()
	if seat.connection.create_host(1, NetVoice.CHANNELS) != OK:
		error = "could not open a local connection for seat %d" % number
		return false
	seat.peer = seat.connection.connect_to_host("127.0.0.1", seat.port, NetVoice.CHANNELS)
	if seat.peer == null:
		error = "could not reach the game on port %d for seat %d" % [seat.port, number]
		seat.connection.destroy()
		return false
	return true


func _poll_seat(number: int) -> void:
	var seat: _Seat = _seats[number]
	if seat.connection == null:
		if _port(seat.phase) == 0 or not _connect(number, seat):
			return
	while true:
		var event: Array = seat.connection.service(0)
		var type: int = event[0]
		if type == ENetConnection.EVENT_NONE or type == ENetConnection.EVENT_ERROR:
			break
		if type == ENetConnection.EVENT_CONNECT:
			seat.connected = true
			for waiting: Array in seat.waiting:
				_pass_to_game(seat.peer, waiting[0], waiting[1])
			seat.waiting.clear()
		elif type == ENetConnection.EVENT_RECEIVE:
			var packet: PackedByteArray = seat.peer.get_packet()
			sent_to_relay += packet.size()
			var parts: Array[PackedByteArray] = RelayFrames.parts(seat.phase, event[3], packet)
			var lane: int = RelayFrames.lane(event[3], packet, parts.size())
			for part: PackedByteArray in parts:
				room.relay_send(number, part, lane)
		elif type == ENetConnection.EVENT_DISCONNECT:
			# Its last packets have been passed on. The game flown now dropped this
			# joiner and the seat goes; the lobby, the run's door or the game of the
			# level before letting it go keeps it for the game that follows.
			var release: bool = _is_current_game(seat)
			_close(number, release)
			if not release:
				_let_go[number] = seat.phase
			return
	seat.connection.flush()


## Whether `seat` is connected to the last game open here, which no other follows
## for a joiner it drops.
func _is_current_game(seat: _Seat) -> bool:
	return seat.port != 0 and seat.port == _port(phases - 1)


func _pass_to_game(peer: ENetPacketPeer, channel: int, packet: PackedByteArray) -> void:
	peer.send(channel, packet, RelayFrames.flags_for(channel))


## `data` is the ENet disconnect data the lobby or game reads.
func _close(number: int, release: bool, data: int = 0) -> void:
	if not _seats.has(number):
		return
	var seat: _Seat = _seats[number]
	_seats.erase(number)
	if seat.connection != null:
		if seat.peer != null and seat.peer.is_active():
			seat.peer.peer_disconnect(data)
			seat.connection.flush()
		seat.connection.destroy()
	if release:
		_let_go.erase(number)  # The next joiner in this seat starts afresh.
		room.release_seat(number)
