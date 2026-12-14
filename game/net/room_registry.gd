class_name RoomRegistry
extends RefCounted

## The open rooms of the room-code server (MP-4, #2294): which code leads to
## which host's address and game port. Pure bookkeeping with no socket or
## clock: the caller passes the time in seconds, so a test can make a room
## expire without waiting (ARC-1).
##
## A room closes when its host closes it or leaves, and expires `lifetime`
## seconds after it was registered, so a forgotten room does not keep its code.
## At most `max_rooms` are open at once.

const DEFAULT_MAX_ROOMS: int = 50
## Four hours: longer than any run, short enough that a code is soon free again.
const DEFAULT_LIFETIME: float = 4.0 * 3600.0

var max_rooms: int = DEFAULT_MAX_ROOMS
var lifetime: float = DEFAULT_LIFETIME

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
## Code to {"owner", "address", "port", "opened"}.
var _rooms: Dictionary[String, Dictionary] = {}


func _init(rng_seed: int = 0, p_max_rooms: int = DEFAULT_MAX_ROOMS,
		p_lifetime: float = DEFAULT_LIFETIME) -> void:
	_rng.seed = rng_seed
	max_rooms = p_max_rooms
	lifetime = p_lifetime


## Opens a room for `owner` (any id the caller tells its hosts apart by) whose
## game listens on `address`:`port`. Returns {"code"} or {"error"}. An owner
## that registers again gets a new code and its old room closes.
func register(owner: int, address: String, port: int, now: float) -> Dictionary:
	expire(now)
	close_owner(owner)
	if port < 1 or port > 65535:
		return {"error": "the game port %d is not a UDP port" % port}
	if _rooms.size() >= max_rooms:
		return {"error": "the server already has its limit of %d rooms open; try again later" % max_rooms}
	var code: String = RoomCodes.fresh(_rng, _rooms)
	if code.is_empty():
		return {"error": "no free room code was found; try again"}
	_rooms[code] = {"owner": owner, "address": address, "port": port, "opened": now}
	return {"code": code}


## The room `typed` names: {"address", "port", "owner"} or {"error"}.
func lookup(typed: String, now: float) -> Dictionary:
	var code: String = RoomCodes.normalise(typed)
	if code.is_empty():
		return {"error": "\"%s\" is not a room code: codes are %d letters" % [typed, RoomCodes.LENGTH]}
	if _rooms.has(code) and _expired(_rooms[code], now):
		_rooms.erase(code)
		return {"error": "room %s has expired; ask the host for a new code" % code}
	if not _rooms.has(code):
		return {"error": "no room has the code %s; check it with the host" % code}
	return {"address": _rooms[code]["address"], "port": _rooms[code]["port"], "owner": _rooms[code]["owner"]}


## Closes `owner`'s room and returns its code; "" when it had none.
func close_owner(owner: int) -> String:
	for code: String in _rooms.keys():
		if _rooms[code]["owner"] == owner:
			_rooms.erase(code)
			return code
	return ""


## Closes every room older than `lifetime`.
func expire(now: float) -> void:
	for code: String in _rooms.keys():
		if _expired(_rooms[code], now):
			_rooms.erase(code)


func open_rooms() -> int:
	return _rooms.size()


func codes() -> Array[String]:
	var open: Array[String] = []
	open.assign(_rooms.keys())
	return open


func _expired(room: Dictionary, now: float) -> bool:
	return now - float(room["opened"]) >= lifetime
