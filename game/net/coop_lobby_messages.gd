class_name CoopLobbyMessages
extends RefCounted

## The co-op lobby's messages (#2296), pure encode and decode functions like
## `NetMessages`. Little-endian; every message starts with its type and
## `VERSION`:
##
##   JOIN (client)   name length u8, name UTF-8, ship length u32, ship text
##   READY (client)  ready u8
##   STATE (host)    your id u8 (0 on the host), friendly fire u8 (#2744),
##                   the kept run's next level u8 and its levels u8, 0 and 0 for a
##                   new run (#3211), count u8, then per player:
##                   id u8, ready u8, link u8, name length u8, name UTF-8,
##                   guns length u8, guns UTF-8 (#2702)
##   REFUSED (host)  length u16, reason UTF-8
##   LAUNCH (host)   run seed s64, level seed s64, levels u8 (#2996), friendly
##                   fire u8 (#2744), the level index to start on u8, count u8, then per level
##                   so far (none for the first): kind length u8, kind (#3207); count u8, then
##                   per ship: ship length u32, ship text; then the game's port u16
##   SHAFT (host)    level index u8, kind length u8, kind (#2298)
##   RESULTS (host)  run seed s64, escape count u8, then per escape: level
##                   index u8, rescued u8, player count u8 and ids u8, kind
##                   count u8, then per kind: id length u8, id, count u32 (#2302)
##   WHERE (client)  ship u8, token u32: a dropped player asks the run's door (#2963)
##   RUN_AT (host)   level index u8, level seed s64, the game's port u16, count
##                   u8, then per level so far: kind length u8, kind (#2963)
##
## `decode` returns {"error": ...} for anything malformed, never crashes.

## 2: the launch carries the game's port (#2297 part 4). 3: each player's
## link and guns for the slot tiles (#2702). 4: no layout changed, but a ship's
## text can hold its utility modules (#2994), which an older build refuses.
## 5: the launch carries the run's levels (#2996). 6: WHERE and RUN_AT, the run's
## door for a dropped player on the lobby's port (#2963). 7: the state and the
## launch carry the host's friendly fire choice (#2744). 8: the launch names the
## level to start on and the shafts up to it (#3207). 9: the state says which run
## the host will launch (#3211). 10: a ship's text can hold its salvage slots (#3250).
const VERSION: int = 10
const JOIN: int = 1
const READY: int = 2
const STATE: int = 3
const REFUSED: int = 4
const LAUNCH: int = 5
const SHAFT: int = 6
const RESULTS: int = 7
const WHERE: int = 8
const RUN_AT: int = 9
## More levels than any run file plans.
const MAX_LEVELS: int = 32
const MAX_NAME_BYTES: int = 24
## A fitted ship's text is a few kilobytes; this keeps a bad length harmless.
const MAX_SHIP_BYTES: int = 65536
## Two weapon ids and a comma.
const MAX_GUNS_BYTES: int = 64


static func encode_join(name: String, ship: String) -> PackedByteArray:
	var bytes: PackedByteArray = _head(JOIN)
	_put_text(bytes, name, 1)
	_put_text(bytes, ship, 4)
	return bytes


static func encode_ready(ready: bool) -> PackedByteArray:
	var bytes: PackedByteArray = _head(READY)
	bytes.append(1 if ready else 0)
	return bytes


static func encode_state(players: Array[CoopLobbyPlayer], your_id: int,
		friendly_fire: bool = false, kept_level: int = 0, kept_levels: int = 0) -> PackedByteArray:
	var bytes: PackedByteArray = _head(STATE)
	bytes.append(your_id)
	bytes.append(1 if friendly_fire else 0)
	bytes.append(kept_level)
	bytes.append(kept_levels)
	bytes.append(players.size())
	for player: CoopLobbyPlayer in players:
		bytes.append(player.id)
		bytes.append(1 if player.ready else 0)
		bytes.append(player.link)
		_put_text(bytes, player.name, 1)
		_put_text(bytes, player.guns.left(MAX_GUNS_BYTES), 1)
	return bytes


static func encode_refused(reason: String) -> PackedByteArray:
	var bytes: PackedByteArray = _head(REFUSED)
	_put_text(bytes, reason, 2)
	return bytes


static func encode_launch(launch: CoopLaunch) -> PackedByteArray:
	var bytes: PackedByteArray = _head(LAUNCH)
	var at: int = bytes.size()
	bytes.resize(at + 19)
	bytes.encode_s64(at, launch.run_seed)
	bytes.encode_s64(at + 8, launch.level_seed)
	bytes[at + 16] = launch.levels
	bytes[at + 17] = 1 if launch.friendly_fire else 0
	bytes[at + 18] = launch.start_index
	_put_shafts(bytes, launch.start_shafts)
	bytes.append(launch.ships.size())
	for ship: String in launch.ships:
		_put_text(bytes, ship, 4)
	var port_at: int = bytes.size()
	bytes.resize(port_at + 2)
	bytes.encode_u16(port_at, launch.game_port)
	return bytes


static func encode_shaft(level_index: int, kind: String) -> PackedByteArray:
	var bytes: PackedByteArray = _head(SHAFT)
	bytes.append(level_index)
	_put_text(bytes, kind, 1)
	return bytes


static func encode_where(ship: int, token: int) -> PackedByteArray:
	var bytes: PackedByteArray = _head(WHERE)
	bytes.append(clampi(ship, 0, 255))
	bytes.resize(bytes.size() + 4)
	bytes.encode_u32(bytes.size() - 4, token)
	return bytes


## Where the team's run stands: the level flown now, `shafts` the kinds chosen
## into it and every level before (index 0 first), its seed and its game's port.
static func encode_run_at(level_index: int, shafts: Array[String], level_seed: int, port: int) -> PackedByteArray:
	var bytes: PackedByteArray = _head(RUN_AT)
	bytes.append(level_index)
	bytes.resize(bytes.size() + 10)
	bytes.encode_s64(bytes.size() - 10, level_seed)
	bytes.encode_u16(bytes.size() - 2, port)
	_put_shafts(bytes, shafts)
	return bytes


## The message as a dictionary with "type" and its fields, or {"error": ...}.
static func decode(bytes: PackedByteArray) -> Dictionary:
	if bytes.size() < 2:
		return {"error": "a lobby message of %d bytes is too short" % bytes.size()}
	if bytes[1] != VERSION:
		return {"error": "lobby version mismatch: this build speaks %d, the other %d" % [VERSION, bytes[1]]}
	var reader: Dictionary = {"bytes": bytes, "at": 2, "error": ""}
	var message: Dictionary = {"type": bytes[0]}
	match bytes[0]:
		JOIN:
			message["name"] = _text(reader, 1, MAX_NAME_BYTES)
			message["ship"] = _text(reader, 4, MAX_SHIP_BYTES)
		READY:
			message["ready"] = _byte(reader) == 1
		STATE:
			message["your_id"] = _byte(reader)
			message["friendly_fire"] = _byte(reader) == 1
			message["kept_level"] = _byte(reader)
			message["kept_levels"] = _byte(reader)
			if message["kept_level"] > message["kept_levels"] and reader["error"] == "":
				reader["error"] = "a kept run at level %d of %d" % [message["kept_level"], message["kept_levels"]]
			var players: Array[CoopLobbyPlayer] = []
			for _player: int in _byte(reader):
				var id: int = _byte(reader)
				var ready: bool = _byte(reader) == 1
				var link: int = _byte(reader)
				if link > CoopLobbyPlayer.LINK_SLOW and reader["error"] == "":
					reader["error"] = "a player's link of %d is none" % link
				var player: CoopLobbyPlayer = CoopLobbyPlayer.new(id, _text(reader, 1, MAX_NAME_BYTES), ready)
				player.link = link
				player.guns = _text(reader, 1, MAX_GUNS_BYTES)
				players.append(player)
			message["players"] = players
		REFUSED:
			message["reason"] = _text(reader, 2, 65535)
		LAUNCH:
			var run_seed: int = _s64(reader)
			var level_seed: int = _s64(reader)
			var levels: int = _byte(reader)
			var friendly_fire: bool = _byte(reader) == 1
			var start_index: int = _byte(reader)
			var start_shafts: Array[String] = _shafts(reader, start_index, start_index + 1 if start_index > 0 else 0)
			var ships: Array[String] = []
			for _ship: int in _byte(reader):
				ships.append(_text(reader, 4, MAX_SHIP_BYTES))
			var launch: CoopLaunch = CoopLaunch.new(run_seed, level_seed, ships, levels, friendly_fire)
			launch.start_index = start_index
			launch.start_shafts = start_shafts
			launch.game_port = _byte(reader) | (_byte(reader) << 8)
			message["launch"] = launch
		SHAFT:
			message["level_index"] = _byte(reader)
			message["kind"] = _text(reader, 1, ShaftOffer.LABEL_MAX_LENGTH)
		RESULTS:
			message["results"] = CoopResults.read(reader)
		WHERE:
			message["ship"] = _byte(reader)
			message["token"] = _byte(reader) | (_byte(reader) << 8) | (_byte(reader) << 16) | (_byte(reader) << 24)
		RUN_AT:
			message["level_index"] = _byte(reader)
			message["level_seed"] = _s64(reader)
			message["port"] = _byte(reader) | (_byte(reader) << 8)
			message["shafts"] = _shafts(reader, message["level_index"], int(message["level_index"]) + 1)
		_:
			return {"error": "unknown lobby message type %d" % bytes[0]}
	if reader["error"] == "" and reader["at"] != bytes.size():
		reader["error"] = "%d bytes left over" % (bytes.size() - int(reader["at"]))
	if reader["error"] != "":
		return {"error": "lobby message type %d: %s" % [bytes[0], reader["error"]]}
	return message


static func _head(type: int) -> PackedByteArray:
	return PackedByteArray([type, VERSION])


## Appends `text` as UTF-8 after its length in `width` bytes (1, 2 or 4).
static func _put_text(bytes: PackedByteArray, text: String, width: int) -> void:
	var utf8: PackedByteArray = text.to_utf8_buffer()
	var at: int = bytes.size()
	bytes.resize(at + width)
	match width:
		1: bytes[at] = utf8.size()
		2: bytes.encode_u16(at, utf8.size())
		_: bytes.encode_u32(at, utf8.size())
	bytes.append_array(utf8)


static func _put_shafts(bytes: PackedByteArray, shafts: Array[String]) -> void:
	bytes.append(shafts.size())
	for kind: String in shafts:
		_put_text(bytes, kind, 1)


static func encode_results(results: CoopResults) -> PackedByteArray:
	var bytes: PackedByteArray = _head(RESULTS)
	results.write(bytes)
	return bytes


## Readers for `CoopResults.read`, which shares this file's reader.
static func read_byte(reader: Dictionary) -> int:
	return _byte(reader)


static func read_s64(reader: Dictionary) -> int:
	return _s64(reader)


static func read_text(reader: Dictionary, width: int, limit: int) -> String:
	return _text(reader, width, limit)


static func put_text(bytes: PackedByteArray, text: String, width: int) -> void:
	_put_text(bytes, text, width)


static func _byte(reader: Dictionary) -> int:
	var bytes: PackedByteArray = reader["bytes"]
	if reader["error"] != "" or int(reader["at"]) >= bytes.size():
		reader["error"] = "it ends early"
		return 0
	reader["at"] = int(reader["at"]) + 1
	return bytes[int(reader["at"]) - 1]


## The shaft kinds of a run at `level_index`, which must be `due` many.
static func _shafts(reader: Dictionary, level_index: int, due: int) -> Array[String]:
	var shafts: Array[String] = []
	var count: int = _byte(reader)
	if reader["error"] == "" and (count > MAX_LEVELS or count != due):
		reader["error"] = "%d shafts for level index %d" % [count, level_index]
	for _level: int in mini(count, MAX_LEVELS):
		shafts.append(_text(reader, 1, ShaftOffer.LABEL_MAX_LENGTH))
	return shafts


static func _s64(reader: Dictionary) -> int:
	var bytes: PackedByteArray = reader["bytes"]
	var at: int = reader["at"]
	if reader["error"] != "" or at + 8 > bytes.size():
		reader["error"] = "it ends early"
		return 0
	reader["at"] = at + 8
	return bytes.decode_s64(at)


static func _text(reader: Dictionary, width: int, limit: int) -> String:
	var bytes: PackedByteArray = reader["bytes"]
	var at: int = reader["at"]
	if reader["error"] != "" or at + width > bytes.size():
		reader["error"] = "it ends early"
		return ""
	var size: int = bytes[at] if width == 1 else (bytes.decode_u16(at) if width == 2 else bytes.decode_u32(at))
	if size > limit or at + width + size > bytes.size():
		reader["error"] = "a text of %d bytes does not fit" % size
		return ""
	reader["at"] = at + width + size
	return bytes.slice(at + width, at + width + size).get_string_from_utf8()
