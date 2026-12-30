class_name CoopRunDoorMessages
extends RefCounted

## What a dropped player and the run's door (`CoopRunDoor`) say to each other on
## the lobby's port, beside the lobby's own messages (`CoopLobbyMessages`, which
## has every type's number, the version and `decode`; split off in #3080). After
## the type and the version:
##
##   WHERE (client)  ship u8, token u32: a dropped player asks the run's door (#2963)
##   RUN_AT (host)   level index u8, level seed s64, the game's port u16, count
##                   u8, then per level so far: kind length u8, kind (#2963)


static func encode_where(ship: int, token: int) -> PackedByteArray:
	var bytes: PackedByteArray = CoopLobbyWire.head(CoopLobbyMessages.WHERE)
	bytes.append(clampi(ship, 0, 255))
	bytes.resize(bytes.size() + 4)
	bytes.encode_u32(bytes.size() - 4, token)
	return bytes


## Where the team's run stands: the level flown now, `shafts` the kinds chosen
## into it and every level before (index 0 first), its seed and its game's port.
static func encode_run_at(level_index: int, shafts: Array[String], level_seed: int, port: int) -> PackedByteArray:
	var bytes: PackedByteArray = CoopLobbyWire.head(CoopLobbyMessages.RUN_AT)
	bytes.append(level_index)
	bytes.resize(bytes.size() + 10)
	bytes.encode_s64(bytes.size() - 10, level_seed)
	bytes.encode_u16(bytes.size() - 2, port)
	CoopLobbyWire.put_shafts(bytes, shafts)
	return bytes


## Reads into `message`, by its "type", what follows that and the version.
static func read(reader: Dictionary, message: Dictionary) -> void:
	match int(message["type"]):
		CoopLobbyMessages.WHERE:
			message["ship"] = CoopLobbyWire.read_byte(reader)
			message["token"] = CoopLobbyWire.read_byte(reader) | (CoopLobbyWire.read_byte(reader) << 8) \
				| (CoopLobbyWire.read_byte(reader) << 16) | (CoopLobbyWire.read_byte(reader) << 24)
		CoopLobbyMessages.RUN_AT:
			message["level_index"] = CoopLobbyWire.read_byte(reader)
			message["level_seed"] = CoopLobbyWire.read_s64(reader)
			message["port"] = CoopLobbyWire.read_byte(reader) | (CoopLobbyWire.read_byte(reader) << 8)
			message["shafts"] = CoopLobbyWire.read_shafts(reader, message["level_index"], int(message["level_index"]) + 1)
