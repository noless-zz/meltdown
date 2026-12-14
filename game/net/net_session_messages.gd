class_name NetSessionMessages
extends RefCounted

## The packets about who flies which ship, beside `NetMessages`' per-tick ones:
## the host's welcome (#2291), a dropped player's rejoin, the agreed state a
## rejoining client starts from, and a ship lost because its player did not
## come back in time (#2303, MP-8). `NetMessages.decode` hands these types here.
##
## welcome, host to client: type, ship (u8), rejoin token (u32).
## rejoin, client to host right after its hello: type, ship (u8), token (u32).
## state, host to a rejoined client: type, tick (u32), `SimWire` bytes.
## ship_lost, host to clients, before that tick's inputs: type, tick (u32), ship (u8).

const TYPE_WELCOME: int = 4
const TYPE_REJOIN: int = 5
const TYPE_STATE: int = 6
const TYPE_SHIP_LOST: int = 7

const WELCOME_SIZE: int = 6
const REJOIN_SIZE: int = 6
const STATE_HEADER_SIZE: int = 5
const SHIP_LOST_SIZE: int = 6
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


static func encode_ship_lost(tick: int, ship: int) -> PackedByteArray:
	if tick < 0 or tick > NetMessages.MAX_TICK or ship < 0 or ship > NetMessages.MAX_SHIP_INDEX:
		return PackedByteArray()
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(SHIP_LOST_SIZE)
	bytes.encode_u8(0, TYPE_SHIP_LOST)
	bytes.encode_u32(1, tick)
	bytes.encode_u8(5, ship)
	return bytes


## welcome and rejoin: `type`, `ship`, `token`. state: `type`, `tick`,
## `state`. ship_lost: `type`, `tick`, `ship`. Otherwise `error`.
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
	return {"error": "unknown message type %d" % type}


static func _ship_and_token(type: int, ship: int, token: int) -> PackedByteArray:
	if ship < 0 or ship > NetMessages.MAX_SHIP_INDEX or token < 0 or token > 0xFFFFFFFF:
		return PackedByteArray()
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(WELCOME_SIZE)
	bytes.encode_u8(0, type)
	bytes.encode_u8(1, ship)
	bytes.encode_u32(2, token)
	return bytes
