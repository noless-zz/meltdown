class_name CoopRunMessages
extends RefCounted

## What the team is sent about its run, from the launch to the results, beside
## the lobby's own messages (`CoopLobbyMessages`, which has every type's number,
## the version and `decode`; split off in #3080). After the type and the version:
##
##   LAUNCH (host)   run seed s64, level seed s64, levels u8 (#2996), friendly
##                   fire u8 (#2744), the level index to start on u8, count u8, then per level
##                   so far (none for the first): kind length u8, kind (#3207); count u8, then
##                   per ship: ship length u32, ship text; then the game's port u16
##                   and its room-code seat phase u8 (#3331)
##   SHAFT (host)    level index u8, kind length u8, kind (#2298)
##   RESULTS (host)  run seed s64, escape count u8, then per escape: level
##                   index u8, rescued u8, player count u8 and ids u8, kind
##                   count u8, then per kind: id length u8, id, count u32 (#2302)


static func encode_launch(launch: CoopLaunch) -> PackedByteArray:
	var bytes: PackedByteArray = CoopLobbyWire.head(CoopLobbyMessages.LAUNCH)
	var at: int = bytes.size()
	bytes.resize(at + 19)
	bytes.encode_s64(at, launch.run_seed)
	bytes.encode_s64(at + 8, launch.level_seed)
	bytes[at + 16] = launch.levels
	bytes[at + 17] = 1 if launch.friendly_fire else 0
	bytes[at + 18] = launch.start_index
	CoopLobbyWire.put_shafts(bytes, launch.start_shafts)
	bytes.append(launch.ships.size())
	for ship: String in launch.ships:
		CoopLobbyWire.put_text(bytes, ship, 4)
	var port_at: int = bytes.size()
	bytes.resize(port_at + 2)
	bytes.encode_u16(port_at, launch.game_port)
	bytes.append(launch.seat_phase)
	return bytes


static func encode_shaft(level_index: int, kind: String) -> PackedByteArray:
	var bytes: PackedByteArray = CoopLobbyWire.head(CoopLobbyMessages.SHAFT)
	bytes.append(level_index)
	CoopLobbyWire.put_text(bytes, kind, 1)
	return bytes


static func encode_results(results: CoopResults) -> PackedByteArray:
	var bytes: PackedByteArray = CoopLobbyWire.head(CoopLobbyMessages.RESULTS)
	results.write(bytes)
	return bytes


## Reads into `message`, by its "type", what follows that and the version.
static func read(reader: Dictionary, message: Dictionary) -> void:
	match int(message["type"]):
		CoopLobbyMessages.LAUNCH:
			var run_seed: int = CoopLobbyWire.read_s64(reader)
			var level_seed: int = CoopLobbyWire.read_s64(reader)
			var levels: int = CoopLobbyWire.read_byte(reader)
			var friendly_fire: bool = CoopLobbyWire.read_byte(reader) == 1
			var start_index: int = CoopLobbyWire.read_byte(reader)
			var start_shafts: Array[String] = CoopLobbyWire.read_shafts(reader, start_index,
				start_index + 1 if start_index > 0 else 0)
			var ships: Array[String] = []
			for _ship: int in CoopLobbyWire.read_byte(reader):
				ships.append(CoopLobbyWire.read_text(reader, 4, CoopLobbyMessages.MAX_SHIP_BYTES))
			var launch: CoopLaunch = CoopLaunch.new(run_seed, level_seed, ships, levels, friendly_fire)
			launch.start_index = start_index
			launch.start_shafts = start_shafts
			launch.game_port = CoopLobbyWire.read_byte(reader) | (CoopLobbyWire.read_byte(reader) << 8)
			launch.seat_phase = CoopLobbyWire.read_byte(reader)
			message["launch"] = launch
		CoopLobbyMessages.SHAFT:
			message["level_index"] = CoopLobbyWire.read_byte(reader)
			message["kind"] = CoopLobbyWire.read_text(reader, 1, ShaftOffer.LABEL_MAX_LENGTH)
		CoopLobbyMessages.RESULTS:
			message["results"] = CoopResults.read(reader)
