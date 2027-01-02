class_name RelayJoinBridge
extends RefCounted

## The joiner's end of the relay (MP-4, #2295). It takes a relay seat in the
## host's room on the room-code server and listens on this machine for the
## game's `NetClient`, which connects to `port` as if it were the host. Every
## packet passes between that local connection and the server, which relays it
## to the host, on the channel it came on (`RelayFrames`), so voice keeps its
## own channel (#2310). A packet too large for the server goes as parts and
## is put back together on the other side (`RelayFrames.parts`, #3047). When
## either side goes, the other is closed too, so the game sees an ordinary
## disconnect. Holds no nodes and runs only when polled (ARC-1).
##
## A code join carries the lobby and then the game over one seat (#2297): with
## `keep_seat` a local connection leaving keeps the seat, and the next one, the
## game's, is the seat's next phase. The lobby's stays beside the game's until the
## first level starts (#3331).

## The joiner's room connection, which `start` opens.
var room: RoomClient = RoomClient.new()
## The local port the game's `NetClient` connects to, once started.
var port: int = 0
## The most recent problem; empty if none.
var error: String = ""
## Bytes of game packets handed to the relay, without its header, so a test
## can tell the header's share of `room.meter` (MP-7).
var sent_to_relay: int = 0
## Whether a local connection leaving keeps the seat for the next one.
var keep_seat: bool = false
## The newest local connection: 0 for the first, one more for each after. A launch
## sets it, as launches that led to no game count too (`CoopLaunch.seat_phase`).
var phase: int = 0

## Local connections at once: the lobby's and the game's.
const LOCALS: int = 2

var _local: ENetConnection = null
## The open local connections by their phase.
var _peers: Dictionary[int, ENetPacketPeer] = {}
## Relay-ready packets from the game waiting for the seat.
var _waiting: Array[Array] = []
var _had_game: bool = false
## Puts the host's parted packets back together (#3047).
var _assembler: RelayAssembler = RelayAssembler.new()


## Asks for a seat in room `code` and opens the local port.
func start(server_address: String, server_port: int, code: String) -> Error:
	_local = ENetConnection.new()
	var result: Error = _local.create_host_bound("127.0.0.1", 0, LOCALS, NetVoice.CHANNELS)
	if result != OK:
		error = "could not open a local port for the game (%s)" % error_string(result)
		_local = null
		return result
	port = _local.get_local_port()
	result = room.relay_join(server_address, server_port, code)
	if result != OK:
		error = room.error if not room.error.is_empty() else room.refusal
		stop()
	return result


## True once the server has refused the seat or the room has gone.
func ended() -> bool:
	return not room.refusal.is_empty() or (room.disconnected and room.seat != 0)


## Passes everything waiting both ways; call it as often as the game polls.
func poll() -> void:
	if _local == null:
		return
	room.poll()
	while true:
		var event: Array = _local.service(0)
		var type: int = event[0]
		if type == ENetConnection.EVENT_NONE or type == ENetConnection.EVENT_ERROR:
			break
		var from: Variant = _peers.find_key(event[1])
		if type == ENetConnection.EVENT_CONNECT:
			if _had_game:
				phase = mini(phase + 1, RelayFrames.MAX_PHASE)
			_peers[phase] = event[1]
			_had_game = true
		elif type == ENetConnection.EVENT_RECEIVE and from != null:
			var packet: PackedByteArray = _peers[from].get_packet()
			sent_to_relay += packet.size()
			var parts: Array[PackedByteArray] = RelayFrames.parts(from, event[3], packet)
			var lane: int = RelayFrames.lane(event[3], packet, parts.size())
			for part: PackedByteArray in parts:
				_waiting.append([part, lane])
		elif type == ENetConnection.EVENT_DISCONNECT and from != null:
			if not keep_seat:
				room.stop()  # The game left: so does its seat.
			_peers.erase(from)
	if room.seat != 0:
		for waiting: Array in _waiting:
			room.relay_send(0, waiting[0], waiting[1])
		_waiting.clear()
	if not _peers.is_empty():
		for relayed: Array in room.relayed:
			var unwrapped: Dictionary = _assembler.take(relayed[1])
			if unwrapped.has("error"):
				error = unwrapped["error"]
			elif not unwrapped.is_empty() and _peers.has(unwrapped["phase"]):
				_peers[unwrapped["phase"]].send(unwrapped["channel"], unwrapped["packet"], RelayFrames.flags_for(unwrapped["channel"]))
		room.relayed.clear()
		for peer: ENetPacketPeer in _peers.values():
			if ended() and peer.get_state() == ENetPacketPeer.STATE_CONNECTED:
				peer.peer_disconnect_later()  # The host or the server went.
	room.poll()
	_local.flush()


func stop() -> void:
	room.stop()
	if _local != null:
		for peer: ENetPacketPeer in _peers.values():
			if peer.is_active():
				peer.peer_disconnect()
		_local.flush()
		_local.destroy()
	_local = null
	_peers.clear()
