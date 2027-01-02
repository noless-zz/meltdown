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
##                   id u8, ready u8, link u8, whose base they are in u8
##                   (#3296), name length u8, name UTF-8,
##                   guns length u8, guns UTF-8 (#2702)
##   REFUSED (host)  length u16, reason UTF-8
##   CARD (both)     id u8 of the player whose base it shows (0 from a client:
##                   their own), length u16, card (`CoopLobbyCards`, #3292)
##   RENEW (client)  ship length u32, ship text, length u16, card: both as a deal
##                   left them (`CoopLobbyRenewals`, #3336)
##
## POSE is in `CoopLobbyPoseMessages`, GATHER in `CoopLobbyGather`, DEAL in
## `CoopLobbyDealMessages`, LAUNCH, SHAFT and RESULTS are in `CoopRunMessages`, WHERE and RUN_AT in
## `CoopRunDoorMessages`; how a value is laid out is in `CoopLobbyWire` (#3080).
## Their numbers, the version and `decode` are here, for all of them.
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
## 11: CARD, what each pilot's base shows (#3292). 12: POSE, how a pilot stands, and
## the state says whose base each is in (#3296).
## 13: voice frames (`CoopLobbyVoice`), which have the game's layout and no version of their own (#3297).
## 14: GATHER, the team comes to the host's base (#3295).
## 15: a ship's text can hold the seconds its crew adds to the meltdown (#3251).
## 16: DEAL, two pilots build one list and both approve it (#3335).
## 17: the words of DEAL that carry a list out, and RENEW (#3336).
## 18: no layout changed here, but the card in CARD and RENEW has a new one (#3371).
## 19: no layout changed, but a launched joiner stays in the lobby until the game has let
## them in (#3148); a host would take an older build, which leaves at once, for gone.
## 20: they stay until the first level starts, GATHER can say that there is none after all,
## and the launch names the room-code seat's phase (#3331).
## 21: no layout changed, but a pilot who asks for a list names the last one they had (#3373).
const VERSION: int = 21
const JOIN: int = 1
const READY: int = 2
const STATE: int = 3
const REFUSED: int = 4
const LAUNCH: int = 5
const SHAFT: int = 6
const RESULTS: int = 7
const WHERE: int = 8
const RUN_AT: int = 9
const CARD: int = 10
const POSE: int = 11
const GATHER: int = 12
const DEAL: int = 13
const RENEW: int = 14
const MAX_NAME_BYTES: int = 24
## A fitted ship's text is a few kilobytes; this keeps a bad length harmless.
const MAX_SHIP_BYTES: int = 65536
## Two weapon ids and a comma.
const MAX_GUNS_BYTES: int = 64


static func encode_join(name: String, ship: String) -> PackedByteArray:
	var bytes: PackedByteArray = CoopLobbyWire.head(JOIN)
	CoopLobbyWire.put_text(bytes, name, 1)
	CoopLobbyWire.put_text(bytes, ship, 4)
	return bytes


static func encode_ready(ready: bool) -> PackedByteArray:
	var bytes: PackedByteArray = CoopLobbyWire.head(READY)
	bytes.append(1 if ready else 0)
	return bytes


static func encode_state(players: Array[CoopLobbyPlayer], your_id: int,
		friendly_fire: bool = false, kept_level: int = 0, kept_levels: int = 0) -> PackedByteArray:
	var bytes: PackedByteArray = CoopLobbyWire.head(STATE)
	bytes.append(your_id)
	bytes.append(1 if friendly_fire else 0)
	bytes.append(kept_level)
	bytes.append(kept_levels)
	bytes.append(players.size())
	for player: CoopLobbyPlayer in players:
		bytes.append(player.id)
		bytes.append(1 if player.ready else 0)
		bytes.append(player.link)
		bytes.append(player.base)
		CoopLobbyWire.put_text(bytes, player.name, 1)
		CoopLobbyWire.put_text(bytes, player.guns.left(MAX_GUNS_BYTES), 1)
	return bytes


static func encode_refused(reason: String) -> PackedByteArray:
	var bytes: PackedByteArray = CoopLobbyWire.head(REFUSED)
	CoopLobbyWire.put_text(bytes, reason, 2)
	return bytes


static func encode_card(id: int, card: PackedByteArray) -> PackedByteArray:
	var bytes: PackedByteArray = CoopLobbyWire.head(CARD)
	bytes.append(id)
	CoopLobbyWire.put_blob(bytes, card)
	return bytes


static func encode_renew(ship: String, card: PackedByteArray) -> PackedByteArray:
	var bytes: PackedByteArray = CoopLobbyWire.head(RENEW)
	CoopLobbyWire.put_text(bytes, ship, 4)
	CoopLobbyWire.put_blob(bytes, card)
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
			message["name"] = CoopLobbyWire.read_text(reader, 1, MAX_NAME_BYTES)
			message["ship"] = CoopLobbyWire.read_text(reader, 4, MAX_SHIP_BYTES)
		READY:
			message["ready"] = CoopLobbyWire.read_byte(reader) == 1
		STATE:
			message["your_id"] = CoopLobbyWire.read_byte(reader)
			message["friendly_fire"] = CoopLobbyWire.read_byte(reader) == 1
			message["kept_level"] = CoopLobbyWire.read_byte(reader)
			message["kept_levels"] = CoopLobbyWire.read_byte(reader)
			if message["kept_level"] > message["kept_levels"] and reader["error"] == "":
				reader["error"] = "a kept run at level %d of %d" % [message["kept_level"], message["kept_levels"]]
			var players: Array[CoopLobbyPlayer] = []
			for _player: int in CoopLobbyWire.read_byte(reader):
				var id: int = CoopLobbyWire.read_byte(reader)
				var ready: bool = CoopLobbyWire.read_byte(reader) == 1
				var link: int = CoopLobbyWire.read_byte(reader)
				if link > CoopLobbyPlayer.LINK_SLOW and reader["error"] == "":
					reader["error"] = "a player's link of %d is none" % link
				var base: int = CoopLobbyWire.read_byte(reader)
				var player: CoopLobbyPlayer = CoopLobbyPlayer.new(id,
					CoopLobbyWire.read_text(reader, 1, MAX_NAME_BYTES), ready)
				player.link = link
				player.base = base
				player.guns = CoopLobbyWire.read_text(reader, 1, MAX_GUNS_BYTES)
				players.append(player)
			message["players"] = players
		REFUSED:
			message["reason"] = CoopLobbyWire.read_text(reader, 2, 65535)
		CARD:
			message["id"] = CoopLobbyWire.read_byte(reader)
			message["card"] = CoopLobbyWire.read_blob(reader)
		RENEW:
			message["ship"] = CoopLobbyWire.read_text(reader, 4, MAX_SHIP_BYTES)
			message["card"] = CoopLobbyWire.read_blob(reader)
		POSE:
			CoopLobbyPoseMessages.read(reader, message)
		GATHER:
			var gather: int = CoopLobbyWire.read_byte(reader)
			message["on"] = gather == CoopLobbyGather.ON
			message["home"] = gather == CoopLobbyGather.HOME
			message["reason"] = CoopLobbyWire.read_text(reader, 2, 65535)
		DEAL:
			CoopLobbyDealMessages.read(reader, message)
		LAUNCH, SHAFT, RESULTS:
			CoopRunMessages.read(reader, message)
		WHERE, RUN_AT:
			CoopRunDoorMessages.read(reader, message)
		_:
			return {"error": "unknown lobby message type %d" % bytes[0]}
	if reader["error"] == "" and reader["at"] != bytes.size():
		reader["error"] = "%d bytes left over" % (bytes.size() - int(reader["at"]))
	if reader["error"] != "":
		return {"error": "lobby message type %d: %s" % [bytes[0], reader["error"]]}
	return message
