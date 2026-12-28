class_name NetEscapeMessages
extends RefCounted

## The packets with which a co-op team leaves the escape screen together (#3152,
## decision record 0024, MP-1, MP-2, `CoopEscapeReady`), beside
## `NetSessionMessages`. `NetMessages.decode` hands these types here.
##
## escape_press, client to host: this pilot has pressed on the escape screen: type,
## index of the level escaped (u8).
## escape_team, host to one client each time it changes: type, index of the level
## escaped (u8), where that client's pilot stands (u8, `CoopEscapeReady.Stand`),
## whole seconds left (u8), number of pilots in the game (u8), then for each the
## ship (u8) and whether they have pressed (u8, 0 or 1).

const TYPE_PRESS: int = 16
const TYPE_TEAM: int = 17

const PRESS_SIZE: int = 2
const TEAM_HEADER_SIZE: int = 5


## Empty if the index does not fit.
static func encode_press(level_index: int) -> PackedByteArray:
	return PackedByteArray([TYPE_PRESS, level_index]) if level_index >= 0 and level_index <= 0xFF else PackedByteArray()


## Empty if a number does not fit.
static func encode_team(level_index: int, stand: CoopEscapeReady.Stand, seconds_left: int, pilots: Array[int],
		ready: Array[int]) -> PackedByteArray:
	if level_index < 0 or level_index > 0xFF or seconds_left < 0 or seconds_left > 0xFF or pilots.size() > 0xFF:
		return PackedByteArray()
	var bytes: PackedByteArray = PackedByteArray([TYPE_TEAM, level_index, stand, seconds_left, pilots.size()])
	for ship: int in pilots:
		if ship < 0 or ship > NetMessages.MAX_SHIP_INDEX:
			return PackedByteArray()
		bytes.append_array(PackedByteArray([ship, 1 if ready.has(ship) else 0]))
	return bytes


## escape_press: `type`, `level_index`. escape_team: `type`, `level_index`, `stand`,
## `seconds_left`, `pilots` and `ready` (ships). Otherwise `error`.
static func decode(bytes: PackedByteArray) -> Dictionary:
	if bytes.decode_u8(0) == TYPE_PRESS:
		var size_error: String = NetMessages._size_error("escape_press", bytes.size(), PRESS_SIZE)
		return {"type": TYPE_PRESS, "level_index": bytes.decode_u8(1)} if size_error == "" else {"error": size_error}
	if bytes.size() < TEAM_HEADER_SIZE or bytes.size() != TEAM_HEADER_SIZE + 2 * bytes[4]:
		return {"error": "escape_team of %d bytes does not hold its pilots" % bytes.size()}
	if bytes[2] > CoopEscapeReady.Stand.ALONE:
		return {"error": "escape_team has no stand %d" % bytes[2]}
	var pilots: Array[int] = []
	var ready: Array[int] = []
	for at: int in range(TEAM_HEADER_SIZE, bytes.size(), 2):
		if pilots.has(bytes[at]) or bytes[at + 1] > 1:
			return {"error": "escape_team is unclear about ship %d" % bytes[at]}
		pilots.append(bytes[at])
		if bytes[at + 1] == 1:
			ready.append(bytes[at])
	return {"type": TYPE_TEAM, "level_index": bytes[1], "stand": bytes[2] as CoopEscapeReady.Stand,
		"seconds_left": bytes[3], "pilots": pilots, "ready": ready}
