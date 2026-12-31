extends RefCounted

## The Co-op station's colour room code and slot tiles (#2702, MP-4, MP-11):
## every letter code has one colour code of six different colours and back, so
## the room server and the wire keep the letters; the pad types colours; the
## lobby shows a tile for each of the four slots and the host's code as its
## colours; the board view draws them under the rows; the hub hands them over.

const SHIP_PATH: String = "res://data/ships/default_ship.json"
const WEAPON_DIR: String = "res://data/weapons"
const ROLES_PATH: String = "res://data/crew/roles.json"


func test_every_letter_code_has_one_colour_code_and_back() -> String:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 2702
	var codes: Array[String] = ["AAAAA", "YYYYY", "ACDEF"]
	for draw: int in 500:
		codes.append(RoomCodes.fresh(rng, {}))
	for code: String in codes:
		var picked: Array[int] = RoomColours.of_code(code)
		var seen: Dictionary = {}
		for index: int in picked:
			seen[index] = true
		if picked.size() != RoomColours.LENGTH or seen.size() != RoomColours.LENGTH:
			return "%s gave colours %s" % [code, picked]
		if picked.any(func(index: int) -> bool: return index < 0 or index >= RoomColours.COUNT):
			return "%s gave a colour off the palette: %s" % [code, picked]
		if RoomColours.code_of(picked) != code:
			return "%s went to %s and back to '%s'" % [code, picked, RoomColours.code_of(picked)]
	return ""


func test_a_colour_code_that_is_none_reads_as_nothing() -> String:
	var repeat: Array[int] = [0, 1, 2, 3, 4, 4]
	var short: Array[int] = [0, 1, 2]
	var past: Array[int] = [15, 14, 13, 12, 11, 10]  # The last ranking, past 17^5 letter codes.
	var off: Array[int] = [0, 1, 2, 3, 4, 16]
	for picked: Array[int] in [repeat, short, past, off]:
		if RoomColours.code_of(picked) != "":
			return "%s read as code %s" % [picked, RoomColours.code_of(picked)]
	return "" if RoomColours.of_code("ABCDE").is_empty() else "a code with B (not in the alphabet) gave colours"


func test_the_palette_is_sixteen_named_colours() -> String:
	var shipped: RoomColours = RoomColours.load_file()
	if shipped.error != "" or shipped.colours.size() != RoomColours.COUNT:
		return "the shipped palette: %s" % shipped.error
	var text: String = FileAccess.get_file_as_string(RoomColours.FILE)
	var data: Dictionary = JSON.parse_string(text)
	var symbols: Dictionary = {}
	for colour: Dictionary in shipped.colours:
		symbols[str(colour["symbol"])] = true
	if symbols.size() != RoomColours.COUNT:
		return "the 16 colours have %d different symbols" % symbols.size()
	var twin: Dictionary = data.duplicate(true)
	twin["colours"][1]["symbol"] = twin["colours"][0]["symbol"]
	if RoomColours.parse(JSON.stringify(twin)).error == "":
		return "a palette with two colours of one symbol was read"
	(data["colours"] as Array).pop_back()
	if RoomColours.parse(JSON.stringify(data)).error == "":
		return "a palette of 15 colours was read"
	return ""


func test_the_lobby_shows_four_slot_tiles_and_the_code_as_colours() -> String:
	var station: CoopStationRows = CoopStationRows.new()
	var lobby: CoopLobby = CoopLobby.new()
	lobby.my_id = lobby.join("Noa", _ship())
	lobby.join("Tal", _ship())
	lobby.set_ready(lobby.my_id, true)
	var drawn: Dictionary = station.drawing(CoopStationRows.LOBBY, null, lobby, true, "ACDEF", "")
	var slots: Array[Dictionary] = _items(drawn, "slot:")
	var code: Array[Dictionary] = _items(drawn, "code:")
	if slots.size() != CoopLobby.MAX_PLAYERS or code.size() != RoomColours.LENGTH:
		return "%d slot tiles and %d code tiles" % [slots.size(), code.size()]
	var lines: Array = slots.map(func(tile: Dictionary) -> Array: return tile["lines"])
	if lines != [["You", "Pulse Cannon", "ready", "Host", "at home"], ["Tal", "Pulse Cannon", "not ready", "Good link", "at home"],
			["Free"], ["Free"]]:
		return "the slots read %s" % [lines]
	var picked: Array[int] = RoomColours.of_code("ACDEF")
	for column: int in code.size():
		var colour: Dictionary = station.colours.colours[picked[column]]
		if code[column]["color"] != colour["color"] or code[column]["lines"] != [colour["symbol"]]:
			return "code tile %d is not the code's colour with its symbol" % column
	return _fits(drawn)


func test_the_pad_shows_what_was_typed_and_frames_the_selected_key() -> String:
	var station: CoopStationRows = CoopStationRows.new()
	var pad: CoopCodePad = CoopCodePad.new()
	pad.press("c7")
	var drawn: Dictionary = station.drawing(CoopStationRows.TYPING, pad, null, false, "", CoopStationRows.KEY + "c3")
	var typed: Array[Dictionary] = _items(drawn, "typed:")
	var keys: Array[Dictionary] = _items(drawn, "key:")
	if typed.size() != RoomColours.LENGTH or keys.size() != RoomColours.COUNT:
		return "%d typed tiles and %d keys" % [typed.size(), keys.size()]
	if typed[0]["color"] != station.colours.colours[7]["color"] or typed[1]["color"] != null \
			or typed[0]["lines"] != [station.colours.colours[7]["symbol"]] or not typed[1]["lines"].is_empty():
		return "the typed tiles do not show the one colour typed, with its symbol"
	var framed: Array = keys.filter(func(tile: Dictionary) -> bool: return tile["selected"])
	if framed.size() != 1 or framed[0]["color"] != station.colours.colours[3]["color"]:
		return "%d keys framed, not the selected one" % framed.size()
	return _fits(drawn)


func test_the_board_draws_the_tiles() -> String:
	var station: CoopStationRows = CoopStationRows.new()
	var lobby: CoopLobby = CoopLobby.new()
	lobby.my_id = lobby.join("Noa", _ship())
	var drawn: Dictionary = station.drawing(CoopStationRows.LOBBY, null, lobby, true, "ACDEF", "")
	var view: HubBoardView = HubBoardView.new(HubIcons.load_file(), HubScreenLook.load_file(), HubRoom.LAYER_BIT)
	view.show_drawing(drawn, [], 0, Vector2(0.34, 0.22))
	var result: String = ""
	if view.items.size() != CoopLobby.MAX_PLAYERS + RoomColours.LENGTH + 2:  # The two are the run's (#3211) and friendly fire's (#2744).
		result = "the board drew %d items" % view.items.size()
	elif view.item_texts("slot:0") != ["You", "Pulse Cannon", "not ready", "Host", "at home"] \
			or view.item_texts("slot:3") != ["Free"]:
		result = "the slot tiles read %s and %s" % [view.item_texts("slot:0"), view.item_texts("slot:3")]
	elif view.items["code:0"].find_child("Colour", true, false) == null:
		result = "a code tile has no colour"
	elif view.items["code:5"].position.x <= view.items["code:0"].position.x:
		result = "the code's colours are not laid left to right"
	view.free()
	return result


func test_the_hub_hands_the_station_tiles_to_the_screen() -> String:
	var hub: HubText = _hub()
	var coop: CoopStation = CoopStation.new(_ship)
	coop.beacon_address = "127.0.0.1"
	coop.beacon_port = 9
	hub.outside["coop"] = coop
	hub.choose_station("coop")
	var menu: Dictionary = hub.drawing()
	coop.press(CoopStationRows.HOST)
	var lobby: Dictionary = hub.drawing()
	coop.stop()
	if not menu.is_empty():
		return "the first screen drew %s" % [menu]
	if str(lobby.get("kind", "")) != "board" or _items(lobby, "slot:").size() != CoopLobby.MAX_PLAYERS:
		return "the lobby drew %s" % [lobby]
	return ""


## The items of `drawn` whose id starts with `prefix`, left to right.
static func _items(drawn: Dictionary, prefix: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for item: Dictionary in drawn.get("items", []):
		if str(item["id"]).begins_with(prefix):
			out.append(item)
	return out


## Why the tiles of `drawn` do not keep below its rows and on the station's
## face (0.22 m high), or "".
static func _fits(drawn: Dictionary) -> String:
	var floor_m: float = float(drawn["text_floor_m"])
	for item: Dictionary in drawn["items"]:
		var at: Vector2 = item["at"]
		var half: float = float(item["height_m"]) * 0.5
		if at.y + half > floor_m or at.y - half < -0.11:
			return "tile %s spans %.3f to %.3f m, rows stop at %.3f" % [item["id"], at.y - half, at.y + half, floor_m]
	return "" if floor_m < 0.05 else "the rows keep only above %.3f m" % floor_m


func _ship() -> String:
	var tuning: ShipTuning = ShipTuning.parse_json(FileAccess.get_file_as_string(SHIP_PATH))
	var loadout: ShipLoadout = ShipLoadout.from_data({"primary": ["pulse_cannon"]})
	loadout.resolve({"pulse_cannon": FileAccess.get_file_as_string("%s/pulse_cannon.json" % WEAPON_DIR)})
	return ReplayShipLines.ship_text(tuning, loadout)


static func _hub() -> HubText:
	return HubText.new(HubModel.create(HubConfig.load_shipped(), Profile.new(),
		CrewRoles.parse_json(FileAccess.get_file_as_string(ROLES_PATH)),
		ComponentList.parse(_texts(ComponentList.COMPONENTS_DIR)), UpgradeTree.parse(_texts(UpgradeTree.UPGRADES_DIR)),
		Fitting.new(), JSON.parse_string(FileAccess.get_file_as_string(SHIP_PATH))))


static func _texts(dir: String) -> Dictionary:
	var texts: Dictionary = {}
	for file: String in DirAccess.get_files_at(dir):
		if file.ends_with(".json"):
			texts[file] = FileAccess.get_file_as_string(dir.path_join(file))
	return texts
