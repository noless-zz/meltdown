extends RefCounted

## The base's Co-op station (#2297, MP-4, MP-5): its rows come from the lobby,
## the network list and the letter pad and change when they do; the letter pad
## builds a room code from pointed keys and refuses one of the wrong length;
## and none of it writes the lobby or the simulation (MP-2, ARC-3).

const SHIP_FILE: String = "res://data/ships/default_ship.json"
const WEAPON_DIR: String = "res://data/weapons"


func test_the_lobby_rows_follow_the_lobby() -> String:
	var station: CoopStationRows = CoopStationRows.new()
	if station.error != "":
		return station.error
	var lobby: CoopLobby = CoopLobby.new()
	lobby.my_id = lobby.join("Noa", _ship())
	var rows: Array[Dictionary] = station.rows(CoopStationRows.LOBBY, [], null, lobby, true, "")
	if _texts(rows) != ["Getting a room code", "Noa (you)  not ready", "I'm ready", "Launch", "Leave"]:
		return "first rows %s" % [_texts(rows)]
	if _row(rows, CoopStationRows.LAUNCH)["enabled"] or not String(_row(rows, CoopStationRows.LAUNCH)["detail"]).contains("Noa"):
		return "launch was offered before Noa was ready: %s" % _row(rows, CoopStationRows.LAUNCH)
	var tal: int = lobby.join("Tal", _ship())
	lobby.set_ready(lobby.my_id, true)
	rows = station.rows(CoopStationRows.LOBBY, [], null, lobby, true, "ACDEF")
	var code: String = "Room code " + station.colours.names_of(RoomColours.of_code("ACDEF"))  # As colours (#2702).
	if _texts(rows) != [code, "Noa (you)  ready", "Tal  not ready", "Mute Tal", "Not ready yet", "Launch", "Leave"]:
		return "rows after Tal joined %s" % [_texts(rows)]
	lobby.set_ready(tal, true)
	rows = station.rows(CoopStationRows.LOBBY, [], null, lobby, true, "ACDEF")
	if not _row(rows, CoopStationRows.LAUNCH)["enabled"]:
		return "launch stayed off with everyone ready"
	lobby.leave(tal)
	rows = station.rows(CoopStationRows.LOBBY, [], null, lobby, false, "")
	return "" if _texts(rows) == ["Noa (you)  ready", "Not ready yet", "Leave"] else "a joiner's rows %s" % [_texts(rows)]


func test_the_first_screen_lists_the_games_heard() -> String:
	var station: CoopStationRows = CoopStationRows.new()
	var rows: Array[Dictionary] = station.rows(CoopStationRows.MENU)
	if _texts(rows) != ["Host a game", "Join with a room code", "On this network", "No games heard on this network yet"]:
		return "empty network rows %s" % [_texts(rows)]
	var lan: Array[Dictionary] = [
		_heard("Noa's mine", "192.168.1.20", 1, 4, NetMessages.PROTOCOL_VERSION),
		_heard("Full house", "192.168.1.21", 4, 4, NetMessages.PROTOCOL_VERSION),
		_heard("Old build", "192.168.1.22", 1, 4, NetMessages.PROTOCOL_VERSION - 1)]
	rows = station.rows(CoopStationRows.MENU, lan)
	if _texts(rows).slice(3) != ["Noa's mine  1/4", "Full house  full", "Old build  other version"]:
		return "network rows %s" % [_texts(rows).slice(3)]
	if not rows[3]["enabled"] or rows[4]["enabled"] or rows[5]["enabled"]:
		return "only the joinable game should be on: %s" % [rows.slice(3)]
	if rows[3]["action"] != "%s192.168.1.20:24770" % CoopStationRows.JOIN_LAN:
		return "the joinable game's action is %s" % rows[3]["action"]
	return "" if not rows[2]["enabled"] else "the title row can be pressed"


func test_the_pad_builds_a_colour_code_with_delete_and_refuses_the_wrong_length() -> String:
	var pad: CoopCodePad = CoopCodePad.new()
	var station: CoopStationRows = CoopStationRows.new()
	for key: String in ["c0", "c2", "c2", "c99", "A", "c5"]:  # A repeat, a colour past 16 and a letter are refused.
		pad.press(key)
	var want: Array[int] = [0, 2, 5]
	if pad.typed != want or pad.code() != "":
		return "typed %s, code '%s'" % [pad.typed, pad.code()]
	var join: Dictionary = _row(station.rows(CoopStationRows.TYPING, [], pad), CoopStationRows.JOIN_CODE)
	if join["enabled"] or join.get("detail") != "A room code has 6 colours":
		return "a 3-colour code could be joined: %s" % join
	pad.press(CoopCodePad.DELETE)
	for key: String in CoopCodePad.keys_for("ACEFG").slice(2):
		pad.press(key)
	var rows: Array[Dictionary] = station.rows(CoopStationRows.TYPING, [], pad)
	if pad.code() != "" and pad.code() != "ACEFG":
		return "the code is '%s'" % pad.code()
	pad.clear()
	for key: String in CoopCodePad.keys_for("ACEFG"):
		pad.press(key)
	rows = station.rows(CoopStationRows.TYPING, [], pad)
	var names: String = station.colours.names_of(RoomColours.of_code("ACEFG"))
	if rows[0]["text"] != "Code " + names or not _row(rows, CoopStationRows.JOIN_CODE)["enabled"]:
		return "a whole code shows %s" % [_texts(rows)]
	if pad.code() != "ACEFG" or pad.press("c1"):
		return "the code is '%s'; a seventh colour was taken" % pad.code()
	if CoopCodePad.keys().size() != RoomColours.COUNT + 1 or not CoopCodePad.keys().has(CoopCodePad.DELETE):
		return "the pad has %s" % [CoopCodePad.keys()]
	var emptied: CoopCodePad = CoopCodePad.new()
	return "" if not emptied.press(CoopCodePad.DELETE) else "delete on nothing changed something"


func test_nothing_writes_the_lobby_or_the_simulation() -> String:
	var sim: Sim = Sim.new(2297, 2)
	var before: int = sim.state_hash()
	var lobby: CoopLobby = CoopLobby.new()
	lobby.my_id = lobby.join("Noa", _ship())
	lobby.join("Tal", _ship())
	var described: String = lobby.describe()
	var message: PackedByteArray = lobby.state_message(lobby.my_id)
	var station: CoopStationRows = CoopStationRows.new()
	var pad: CoopCodePad = CoopCodePad.new()
	for key: String in CoopCodePad.keys():
		pad.press(key)
		for screen: String in [CoopStationRows.MENU, CoopStationRows.TYPING, CoopStationRows.LOBBY]:
			station.rows(screen, [], pad, lobby, true, "ACDEF")
	if lobby.describe() != described or lobby.state_message(lobby.my_id) != message:
		return "building the rows changed the lobby"
	return "" if sim.state_hash() == before else "the simulation changed"


func _texts(rows: Array[Dictionary]) -> Array[String]:
	var texts: Array[String] = []
	for row: Dictionary in rows:
		texts.append(row["text"])
	return texts


func _row(rows: Array[Dictionary], action: String) -> Dictionary:
	for row: Dictionary in rows:
		if row["action"] == action:
			return row
	return {}


func _heard(name: String, address: String, players: int, max_players: int, protocol: int) -> Dictionary:
	return {"name": name, "address": address, "port": LanListener.PORT, "players": players,
		"max_players": max_players, "protocol": protocol,
		"joinable": protocol == NetMessages.PROTOCOL_VERSION and players < max_players}


func _ship() -> String:
	var tuning: ShipTuning = ShipTuning.parse_json(FileAccess.get_file_as_string(SHIP_FILE))
	var loadout: ShipLoadout = ShipLoadout.from_data({"primary": ["pulse_cannon"]})
	loadout.resolve({"pulse_cannon": FileAccess.get_file_as_string("%s/pulse_cannon.json" % WEAPON_DIR)})
	return ReplayShipLines.ship_text(tuning, loadout)
