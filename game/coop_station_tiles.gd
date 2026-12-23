class_name CoopStationTiles
extends RefCounted

## The Co-op station's tiles under its rows (#2702, MP-4, CRW-2): in the lobby
## a tile for each of the four player slots (who is in it and ready or not, or
## free; slot 1 is the host's), and the host's room code as its colours; on the pad the
## colours typed so far and the sixteen colour keys, the selected one framed.
## Drawn by the base's board view (`HubBoardView`, "tile" items) below the
## rows, which keep above `text_floor_m`. The colours' names stay in the rows,
## so a colour-blind player reads them there.
##
## The layout is data (`data/coop/station.json`'s "tiles", ARC-4). It sits
## beside `main.gd` with `CoopStationRows` and writes nothing: not the lobby,
## not the simulation (MP-2, ARC-3).

const TILE: String = "tile"


## The board drawing for `screen`, or {} for a screen with no tiles.
## `selected` is the selected row's action.
static func drawing(screen: String, labels: Dictionary, colours: RoomColours, pad: CoopCodePad, lobby: CoopLobby,
		hosting: bool, room_code: String, selected: String) -> Dictionary:
	if colours.error != "" or not labels.get("tiles") is Dictionary:
		return {}
	var layout: Dictionary = labels["tiles"]
	var swatch: float = float(layout["swatch_height_m"])
	var lines: Array[Dictionary] = []
	match screen:
		CoopStationRows.LOBBY:
			if hosting and room_code != "":
				lines.append({"height": swatch,
					"items": _swatches("code", RoomColours.of_code(room_code), colours, RoomColours.LENGTH, "")})
			lines.append({"height": float(layout["slot_height_m"]),
				"items": _slots(labels, lobby if lobby != null else CoopLobby.new())})
		CoopStationRows.TYPING:
			var typed: Array[int] = pad.typed if pad != null else [] as Array[int]
			lines.append({"height": swatch, "items": _swatches("typed", typed, colours, RoomColours.LENGTH, "")})
			var keys: Array[int] = []
			for index: int in RoomColours.COUNT:
				keys.append(index)
			var columns: int = int(layout.get("key_columns", 8))
			for start: int in range(0, keys.size(), columns):
				lines.append({"height": swatch,
					"items": _swatches("key", keys.slice(start, start + columns), colours, columns, selected)})
		_:
			return {}
	return _laid(lines, layout)


## Stacks `lines` ({"height", "items"}) upward from the layout's bottom, the
## last line lowest, gives each tile its line's height and says where the rows
## stop.
static func _laid(lines: Array[Dictionary], layout: Dictionary) -> Dictionary:
	var gap: float = float(layout["gap_m"])
	var edge: float = float(layout["bottom_m"])
	var items: Array[Dictionary] = []
	for index: int in range(lines.size() - 1, -1, -1):
		var height: float = float(lines[index]["height"])
		for item: Dictionary in lines[index]["items"]:
			item["at"] = Vector2(0.0, edge + height * 0.5)
			item["height_m"] = height
			items.append(item)
		edge += height + gap
	return {"kind": "board", "text_floor_m": edge - gap * 0.5, "tile_height_m": float(layout["swatch_height_m"]),
		"items": items}


## One tile per colour of `picked` in `columns` columns, blank tiles after them;
## a key tile is framed when `selected` is its row's action.
static func _swatches(prefix: String, picked: Array[int], colours: RoomColours, columns: int,
		selected: String) -> Array:
	var out: Array = []
	for column: int in columns:
		var index: int = picked[column] if column < picked.size() else -1
		var id: String = "%s:%d" % [prefix, column]
		var tile: Dictionary = {"type": TILE, "id": id, "column": column, "columns": columns, "lines": [] as Array[String],
			"selected": false, "color": null, "dark_ink": true}
		if index >= 0:
			tile["color"] = colours.colours[index]["color"]
			tile["dark_ink"] = colours.colours[index]["dark_ink"]
			tile["selected"] = prefix == "key" and selected == CoopStationRows.KEY + CoopCodePad.COLOUR + str(index)
		out.append(tile)
	return out


## The four slot tiles: each player in the lobby's order (its ship order, the
## host first), then the free slots. Two lines each, as wide as a tile allows.
static func _slots(labels: Dictionary, lobby: CoopLobby) -> Array:
	var out: Array = []
	for slot: int in CoopLobby.MAX_PLAYERS:
		var lines: Array[String] = [_word(labels, "slot_free", {})]
		if slot < lobby.players.size():
			var player: CoopLobbyPlayer = lobby.players[slot]
			lines = [_word(labels, "you", {}) if player.id == lobby.my_id else player.name,
				_word(labels, "ready" if player.ready else "not_ready", {})]
		out.append({"type": TILE, "id": "slot:%d" % slot, "column": slot, "columns": CoopLobby.MAX_PLAYERS,
			"lines": lines, "selected": false, "color": null, "dark_ink": true})
	return out


static func _word(labels: Dictionary, key: String, values: Dictionary) -> String:
	return String(labels.get(key, key)).format(values)
