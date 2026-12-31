class_name CoopStationTiles
extends RefCounted

## The Co-op station's tiles under its rows (#2702, MP-4, CRW-2): in the lobby
## a tile for each of the four player slots (who is in it, the guns their ship
## carries, ready or not, how well they are connected and whose base they are in
## (#3321, COOP-7), or free; slot 1 is the host's), which run will be launched (#3211), how friendly fire is set
## (#2744), and the host's room code as
## its colours; on the pad the
## colours typed so far and the sixteen colour keys, the selected one framed.
## Every colour tile carries its colour's symbol, so a colour-blind player
## reads the code off the tiles. Drawn by the base's board view
## (`HubBoardView`, "tile" items) below the rows, which keep above
## `text_floor_m`.
##
## The layout is data (`data/coop/station.json`'s "tiles", ARC-4). It sits
## beside `main.gd` with `CoopStationRows` and writes nothing: not the lobby,
## not the simulation (MP-2, ARC-3).

const TILE: String = "tile"
const WEAPON_DIR: String = "res://data/weapons/"

## Weapon id to its name, read once from the weapon files.
static var _gun_names: Dictionary[String, String] = {}


## The board drawing for `screen`, or {} for a screen with no tiles.
## `selected` is the selected row's action.
static func drawing(screen: String, labels: Dictionary, colours: RoomColours, pad: CoopCodePad, lobby: CoopLobby,
		hosting: bool, room_code: String, selected: String) -> Dictionary:
	if colours.error != "" or not labels.get("tiles") is Dictionary:
		return {}
	var layout: Dictionary = labels["tiles"]
	var swatch: float = float(layout["swatch_height_m"])
	var font: int = int(layout["swatch_font_size"])
	var lines: Array[Dictionary] = []
	match screen:
		CoopStationRows.LOBBY:
			var shared: bool = hosting and room_code != ""
			var words: int = int(layout["stacked_font_size" if shared else "rule_font_size"])
			var run: Dictionary = _words_tile("run", _run_words(labels, lobby, shared), words)
			var rule: Dictionary = _words_tile("friendly_fire", _word(labels,
				"friendly_fire_on" if lobby != null and lobby.friendly_fire else "friendly_fire_off", {}), words)
			if shared:
				# The code, the run and the rule share a line, so the rows keep their room above.
				var columns: int = int(layout["code_columns"])
				var items: Array = _swatches("code", RoomColours.of_code(room_code), colours, columns, "", font)
				for tile: Dictionary in [run, rule]:
					tile["columns"] = int(layout["rule_columns"])
					tile["column"] = int(layout["rule_columns"]) - 1
				run["half"] = 1.0
				rule["half"] = -1.0
				lines.append({"height": swatch, "items": items.slice(0, RoomColours.LENGTH) + [run, rule]})
			else:
				run["columns"] = 2
				rule["columns"] = 2
				rule["column"] = 1
				lines.append({"height": float(layout["rule_height_m"]), "items": [run, rule]})
			lines.append({"height": float(layout["slot_height_m"]),
				"items": _slots(labels, lobby if lobby != null else CoopLobby.new(), int(layout["slot_font_size"]))})
		CoopStationRows.TYPING:
			var typed: Array[int] = pad.typed if pad != null else [] as Array[int]
			lines.append({"height": swatch, "items": _swatches("typed", typed, colours, RoomColours.LENGTH, "", font)})
			var keys: Array[int] = []
			for index: int in RoomColours.COUNT:
				keys.append(index)
			var columns: int = int(layout.get("key_columns", 8))
			for start: int in range(0, keys.size(), columns):
				lines.append({"height": swatch,
					"items": _swatches("key", keys.slice(start, start + columns), colours, columns, selected, font, start)})
		_:
			return {}
	return _laid(lines, layout)


## Stacks `lines` ({"height", "items"}) upward from the layout's bottom, the
## last line lowest, gives each tile its line's height, or the upper or lower
## half of it ("half" 1 or -1), and says where the rows stop.
static func _laid(lines: Array[Dictionary], layout: Dictionary) -> Dictionary:
	var gap: float = float(layout["gap_m"])
	var edge: float = float(layout["bottom_m"])
	var items: Array[Dictionary] = []
	for index: int in range(lines.size() - 1, -1, -1):
		var height: float = float(lines[index]["height"])
		for item: Dictionary in lines[index]["items"]:
			var half: float = float(item.get("half", 0.0))
			item["at"] = Vector2(0.0, edge + height * (0.5 + 0.25 * half))
			item["height_m"] = height if half == 0.0 else height * 0.5
			items.append(item)
		edge += height + gap
	return {"kind": "board", "text_floor_m": edge - gap * 0.5, "tile_height_m": float(layout["swatch_height_m"]),
		"items": items}


## One tile per colour of `picked` in `columns` columns, each with its
## colour's symbol, blank tiles after them; a key tile is framed when
## `selected` is its row's action. Ids count on from `first`, so a second
## line of keys does not reuse the first line's.
static func _swatches(prefix: String, picked: Array[int], colours: RoomColours, columns: int,
		selected: String, font: int, first: int = 0) -> Array:
	var out: Array = []
	for column: int in columns:
		var index: int = picked[column] if column < picked.size() else -1
		var id: String = "%s:%d" % [prefix, first + column]
		var tile: Dictionary = {"type": TILE, "id": id, "column": column, "columns": columns, "lines": [] as Array[String],
			"selected": false, "color": null, "dark_ink": true, "font_size": font}
		if index >= 0:
			tile["lines"] = [str(colours.colours[index]["symbol"])] as Array[String]
			tile["color"] = colours.colours[index]["color"]
			tile["dark_ink"] = colours.colours[index]["dark_ink"]
			tile["selected"] = prefix == "key" and selected == CoopStationRows.KEY + CoopCodePad.COLOUR + str(index)
		out.append(tile)
	return out


## A tile of one line that tells every player, not only the host whose row changes
## it, what was chosen: the run to launch (#3211) or friendly fire (#2744). It is as
## wide as the face unless the caller gives it a column.
static func _words_tile(id: String, words: String, font: int) -> Dictionary:
	return {"type": TILE, "id": id, "column": 0, "columns": 1, "lines": [words] as Array[String], "selected": false,
		"color": null, "dark_ink": true, "font_size": font}


## Which run the host will launch: a new one, or the kept one with its next level.
static func _run_words(labels: Dictionary, lobby: CoopLobby, short: bool) -> String:
	if lobby == null or lobby.kept_level == 0:
		return _word(labels, "new_run", {})
	return _word(labels, "kept_run_short" if short else "kept_run", {"level": lobby.kept_level, "levels": lobby.kept_levels})


## The four slot tiles: each player in the lobby's order (its ship order, the
## host first), then the free slots. A player's tile has five lines: who, the
## guns, ready or not, the link, where they are.
static func _slots(labels: Dictionary, lobby: CoopLobby, font: int) -> Array:
	var out: Array = []
	for slot: int in CoopLobby.MAX_PLAYERS:
		var lines: Array[String] = [_word(labels, "slot_free", {})]
		if slot < lobby.players.size():
			var player: CoopLobbyPlayer = lobby.players[slot]
			lines = [_word(labels, "you", {}) if player.id == lobby.my_id else player.name, _guns(labels, player.guns),
				_word(labels, "ready" if player.ready else "not_ready", {}), _word(labels, LINK_WORDS[clampi(player.link, 0, LINK_WORDS.size() - 1)], {}),
				_where(labels, lobby, player)]
		out.append({"type": TILE, "id": "slot:%d" % slot, "column": slot, "columns": CoopLobby.MAX_PLAYERS,
			"lines": lines, "selected": false, "color": null, "dark_ink": true, "font_size": font})
	return out


## Where `player` is by what the lobby says of them (`CoopLobbyPlayer.base`): at
## home, at the base of whoever reads this, or at another's by the name on that tile.
static func _where(labels: Dictionary, lobby: CoopLobby, player: CoopLobbyPlayer) -> String:
	var host: CoopLobbyPlayer = lobby.find(player.base)
	if host == null or host == player:
		return _word(labels, "at_home", {})
	return _word(labels, "at_your_base" if host.id == lobby.my_id else "at_base_of", {"name": host.name})


## The name of the first weapon id in `guns` (`CoopLobbyPlayer.guns`) and how
## many others there are ("Needle Gun +1", so it fits a quarter of the face),
## or the word for none; an id with no weapon file is shown as it is.
static func _guns(labels: Dictionary, guns: String) -> String:
	var names: PackedStringArray = PackedStringArray()
	for id: String in guns.split(",", false):
		if not _gun_names.has(id):
			var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(WEAPON_DIR + id + ".json")) \
				if id.is_valid_filename() and FileAccess.file_exists(WEAPON_DIR + id + ".json") else null
			_gun_names[id] = str(data.get("name", id)) if data is Dictionary else id
		names.append(_gun_names[id])
	if names.is_empty():
		return _word(labels, "slot_no_guns", {})
	return names[0] if names.size() == 1 else "%s +%d" % [names[0], names.size() - 1]


## Each `CoopLobbyPlayer` link's word in the labels.
const LINK_WORDS: Array[String] = ["link_host", "link_good", "link_slow"]


static func _word(labels: Dictionary, key: String, values: Dictionary) -> String:
	return String(labels.get(key, key)).format(values)
