class_name NetSessionMessages
extends RefCounted

## The packets about who flies which ship, beside `NetMessages`' per-tick ones:
## the host's welcome (#2291), a dropped player's rejoin, the agreed state a
## rejoining client starts from, and a ship lost because its player did not
## come back in time (#2303, MP-8). `NetMessages.decode` hands these types here.
##
## welcome, host to client: type, ship (u8), rejoin token (u32).
## rejoin, client to host right after its hello: type, ship (u8), token (u32).
## state, host to a rejoined client or one that asked with a resync: type, tick (u32), `SimWire` bytes.
## ship_lost, host to clients, before that tick's inputs: type, tick (u32), ship (u8).
## head, client to host and host to the others, unreliable (#2305): type, ship
## (u8), sequence (u32), direction in the ship's frame (3 x s16, `NetHeads`),
## flags (u8; bit 0: the map is held up, #2306).
## next, host to one client after a co-op level's shaft choice (#2391): type,
## level index the choice was made for (u8), the next game's port (u16), its
## level seed (s64), the ship whose pick was taken (u8, #2921), the shaft's kind
## (length u8, UTF-8).
## shaft_pick, client to host (#2700, decision record 0019): type, level index the
## pick is for (u8), the shaft's kind (length u8, UTF-8).
## resync, client to host when its state hash differs (#2931): type alone. The
## host answers with a state.
## catch_up, client to host, unreliable, when its game stands still (#3005): type,
## request number (u16), its tick (u32). The host's answer is the same with its own
## tick, reliable, first on the channel the game uses from then on (`NetCatchUp`).

const TYPE_WELCOME: int = 4
const TYPE_REJOIN: int = 5
const TYPE_STATE: int = 6
const TYPE_SHIP_LOST: int = 7
const TYPE_HEAD: int = 8
const TYPE_NEXT: int = 11
const TYPE_SHAFT_PICK: int = 12
const TYPE_RESYNC: int = 13
const TYPE_CATCH_UP: int = 14

const WELCOME_SIZE: int = 6
const REJOIN_SIZE: int = 6
const STATE_HEADER_SIZE: int = 5
const SHIP_LOST_SIZE: int = 6
const RESYNC_SIZE: int = 1
const CATCH_UP_SIZE: int = 7
const HEAD_SIZE: int = 13
const HEAD_MAP_HELD: int = 1
## The pilot's headset is off (#2394, PLT-7). A spare bit of the same flags
## byte, so the layout and the protocol stay as they were; an older build
## ignores it and shows no away mark.
const HEAD_AWAY: int = 2
const NEXT_HEADER_SIZE: int = 14
const MAX_KIND_BYTES: int = 64
## A state larger than this is refused rather than sent: ENet would carry it,
## but a sim this big means something is wrong.
const MAX_STATE_BYTES: int = 4 * 1024 * 1024


## The welcome for the client flying `ship`; empty if the index does not fit.
static func encode_welcome(ship: int, token: int) -> PackedByteArray:
	return _ship_and_token(TYPE_WELCOME, ship, token)


static func encode_rejoin(ship: int, token: int) -> PackedByteArray:
	return _ship_and_token(TYPE_REJOIN, ship, token)


## Empty if the tick does not fit or the state is too large.
static func encode_state(tick: int, state: PackedByteArray) -> PackedByteArray:
	if tick < 0 or tick > NetMessages.MAX_TICK or state.size() > MAX_STATE_BYTES:
		return PackedByteArray()
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(STATE_HEADER_SIZE)
	bytes.encode_u8(0, TYPE_STATE)
	bytes.encode_u32(1, tick)
	bytes.append_array(state)
	return bytes


static func encode_resync() -> PackedByteArray:
	return PackedByteArray([TYPE_RESYNC])


## Empty if the number or the tick does not fit.
static func encode_catch_up(attempt: int, tick: int) -> PackedByteArray:
	if attempt < 0 or attempt > 0xFFFF or tick < 0 or tick > NetMessages.MAX_TICK:
		return PackedByteArray()
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(CATCH_UP_SIZE)
	bytes.encode_u8(0, TYPE_CATCH_UP)
	bytes.encode_u16(1, attempt)
	bytes.encode_u32(3, tick)
	return bytes


static func encode_ship_lost(tick: int, ship: int) -> PackedByteArray:
	if tick < 0 or tick > NetMessages.MAX_TICK or ship < 0 or ship > NetMessages.MAX_SHIP_INDEX:
		return PackedByteArray()
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(SHIP_LOST_SIZE)
	bytes.encode_u8(0, TYPE_SHIP_LOST)
	bytes.encode_u32(1, tick)
	bytes.encode_u8(5, ship)
	return bytes


## Empty if the ship or sequence does not fit. A client sends 0 as the ship:
## the host fills it in from the connection.
static func encode_head(ship: int, sequence: int, direction: Vector3,
		map_held: bool = false, away: bool = false) -> PackedByteArray:
	if ship < 0 or ship > NetMessages.MAX_SHIP_INDEX or sequence < 0 or sequence > NetMessages.MAX_TICK:
		return PackedByteArray()
	var q: Vector3i = NetHeads.quantize(direction)
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(HEAD_SIZE)
	bytes.encode_u8(0, TYPE_HEAD)
	bytes.encode_u8(1, ship)
	bytes.encode_u32(2, sequence)
	for axis: int in 3:
		bytes.encode_s16(6 + axis * 2, q[axis])
	bytes.encode_u8(12, (HEAD_MAP_HELD if map_held else 0) | (HEAD_AWAY if away else 0))
	return bytes


## The next co-op level for one client: the host took `picker`'s pick of `kind`
## after level `level_index`, and the level with `level_seed` is hosted on
## `port`. Empty when a field does not fit.
static func encode_next(level_index: int, kind: String, level_seed: int, port: int, picker: int) -> PackedByteArray:
	var text: PackedByteArray = kind.to_utf8_buffer()
	if level_index < 0 or level_index > 0xFF or port < 0 or port > 0xFFFF or text.is_empty() \
			or text.size() > MAX_KIND_BYTES or picker < 0 or picker > NetMessages.MAX_SHIP_INDEX:
		return PackedByteArray()
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(NEXT_HEADER_SIZE)
	bytes.encode_u8(0, TYPE_NEXT)
	bytes.encode_u8(1, level_index)
	bytes.encode_u16(2, port)
	bytes.encode_s64(4, level_seed)
	bytes.encode_u8(12, picker)
	bytes.encode_u8(13, text.size())
	bytes.append_array(text)
	return bytes


## welcome and rejoin: `type`, `ship`, `token`. state: `type`, `tick`,
## `state`. ship_lost: `type`, `tick`, `ship`. head: `type`, `ship`, `sequence`,
## `direction` (a unit `Vector3`), `map_held`. next: `type`, `level_index`,
## `kind`, `level_seed`, `port`, `picker`. resync: `type`. catch_up: `type`,
## `attempt`, `tick`. Otherwise `error`.
static func decode(bytes: PackedByteArray) -> Dictionary:
	var type: int = bytes.decode_u8(0)
	match type:
		TYPE_WELCOME, TYPE_REJOIN:
			var name: String = "welcome" if type == TYPE_WELCOME else "rejoin"
			var size_error: String = NetMessages._size_error(name, bytes.size(), WELCOME_SIZE)
			if not size_error.is_empty():
				return {"error": size_error}
			return {"type": type, "ship": bytes.decode_u8(1), "token": bytes.decode_u32(2)}
		TYPE_STATE:
			if bytes.size() < STATE_HEADER_SIZE:
				return {"error": "truncated state: %d bytes, header needs %d"
						% [bytes.size(), STATE_HEADER_SIZE]}
			if bytes.size() - STATE_HEADER_SIZE > MAX_STATE_BYTES:
				return {"error": "oversized state: %d bytes" % bytes.size()}
			return {"type": type, "tick": bytes.decode_u32(1), "state": bytes.slice(STATE_HEADER_SIZE)}
		TYPE_SHIP_LOST:
			var size_error: String = NetMessages._size_error("ship_lost", bytes.size(), SHIP_LOST_SIZE)
			if not size_error.is_empty():
				return {"error": size_error}
			return {"type": type, "tick": bytes.decode_u32(1), "ship": bytes.decode_u8(5)}
		TYPE_HEAD:
			var size_error: String = NetMessages._size_error("head", bytes.size(), HEAD_SIZE)
			if not size_error.is_empty():
				return {"error": size_error}
			var q: Vector3i = Vector3i(bytes.decode_s16(6), bytes.decode_s16(8), bytes.decode_s16(10))
			if q == Vector3i.ZERO:
				return {"error": "head direction is zero"}
			return {"type": type, "ship": bytes.decode_u8(1), "sequence": bytes.decode_u32(2),
				"direction": NetHeads.unquantize(q), "map_held": bytes.decode_u8(12) & HEAD_MAP_HELD != 0,
				"away": bytes.decode_u8(12) & HEAD_AWAY != 0}
		TYPE_NEXT:
			return _decode_next(bytes)
		TYPE_SHAFT_PICK:
			return _decode_shaft_pick(bytes)
		TYPE_RESYNC:
			var size_error: String = NetMessages._size_error("resync", bytes.size(), RESYNC_SIZE)
			return {"type": type} if size_error.is_empty() else {"error": size_error}
		TYPE_CATCH_UP:
			var size_error: String = NetMessages._size_error("catch_up", bytes.size(), CATCH_UP_SIZE)
			if not size_error.is_empty():
				return {"error": size_error}
			return {"type": type, "attempt": bytes.decode_u16(1), "tick": bytes.decode_u32(3)}
	return {"error": "unknown message type %d" % type}


## A joiner's pick of shaft `kind` for the choice after level `level_index`.
## Empty when a field does not fit.
static func encode_shaft_pick(level_index: int, kind: String) -> PackedByteArray:
	var text: PackedByteArray = kind.to_utf8_buffer()
	if level_index < 0 or level_index > 0xFF or text.is_empty() or text.size() > MAX_KIND_BYTES:
		return PackedByteArray()
	var bytes: PackedByteArray = PackedByteArray([TYPE_SHAFT_PICK, level_index, text.size()])
	bytes.append_array(text)
	return bytes


static func _decode_shaft_pick(bytes: PackedByteArray) -> Dictionary:
	if bytes.size() < 4 or bytes.size() != 3 + bytes.decode_u8(2) or bytes.decode_u8(2) == 0:
		return {"error": "shaft_pick of %d bytes does not hold its shaft" % bytes.size()}
	return {"type": TYPE_SHAFT_PICK, "level_index": bytes.decode_u8(1),
		"kind": bytes.slice(3).get_string_from_utf8()}


static func _decode_next(bytes: PackedByteArray) -> Dictionary:
	if bytes.size() < NEXT_HEADER_SIZE:
		return {"error": "truncated next: %d bytes, header needs %d" % [bytes.size(), NEXT_HEADER_SIZE]}
	var length: int = bytes.decode_u8(13)
	if length == 0 or bytes.size() != NEXT_HEADER_SIZE + length:
		return {"error": "next names a shaft of %d bytes in a packet of %d" % [length, bytes.size()]}
	return {"type": TYPE_NEXT, "level_index": bytes.decode_u8(1), "port": bytes.decode_u16(2),
		"level_seed": bytes.decode_s64(4), "picker": bytes.decode_u8(12),
		"kind": bytes.slice(NEXT_HEADER_SIZE).get_string_from_utf8()}


static func _ship_and_token(type: int, ship: int, token: int) -> PackedByteArray:
	if ship < 0 or ship > NetMessages.MAX_SHIP_INDEX or token < 0 or token > 0xFFFFFFFF:
		return PackedByteArray()
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(WELCOME_SIZE)
	bytes.encode_u8(0, type)
	bytes.encode_u8(1, ship)
	bytes.encode_u32(2, token)
	return bytes


## What a client tells its player when the host disconnects it with `reason`;
## empty for an ordinary disconnect.
static func refusal_text(reason: int) -> String:
	match reason:
		NetHost.REFUSED_PROTOCOL:
			return "host refused: protocol version mismatch"
		NetHost.REFUSED_FULL:
			return "host refused: every ship already has a client"
		NetHost.REFUSED_NOT_HELLO:
			return "host refused: the first packet was not a hello"
		NetHost.REFUSED_REJOIN:
			return "host refused: the ship cannot be taken back"
	return ""
