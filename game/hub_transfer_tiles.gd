class_name HubTransferTiles
extends RefCounted

## The transfer terminal's picture under its rows (#3337, COOP-8, CRW-2): what the pilot
## gives on the left and what they get on the right, each kind as its icon with how many,
## a miner with the rank mark they wear in the tavern, and over each side whether its
## pilot has approved, in words and in colour. Without a list it shows what an earlier
## deal has set aside.
##
## Pictures first (#1539): the names of the kinds are in the rows. The picture stands on the
## card under the screen, where the Workbench has its own, so that it can be large and the
## screen keeps its five rows. Drawn by the base's
## board view (`HubBoardView`). The sizes are data (`HubTransferWords`). Reads the
## terminal and changes nothing (MP-2).

const TILE: String = "tile"
const GOODS: String = "goods"


## The drawing for the screen shown, or {}; `selected` is the selected row's action.
static func drawing(terminal: HubTransfer, selected: String) -> Dictionary:
	var words: HubTransferWords = terminal.words
	if words.error != "" or terminal.stock == null or terminal.screen() == HubTransfer.NEWS:
		return {}
	var deal: CoopLobbyDeal = terminal.list()
	if deal == null:
		return _aside(terminal)
	var framed: String = selected.trim_prefix(HubTransfer.KIND) if selected.begins_with(HubTransfer.KIND) else ""
	if terminal.screen() == HubTransfer.AMOUNT:
		framed = terminal.kind
	var rows: int = int(words.tiles["rows"])
	var items: Array[Dictionary] = []
	items.append_array(_side(words, 0, 2, rows, [words.say("you_give"), _state(words, deal.own_approved,
		terminal.approvals.own_undone)], deal.own_approved, terminal.given(), framed))
	items.append_array(_side(words, 1, 2, rows, [words.say("they_give", {"name": terminal.partner}), _state(words,
		deal.other_approved, terminal.approvals.other_undone)], deal.other_approved,
		DealStock.counts_of(deal.others.components, deal.others.miners)))
	return _laid(words, items, rows)


## What is set aside, across the whole face in one line.
static func _aside(terminal: HubTransfer) -> Dictionary:
	var counts: Dictionary[String, int] = {}
	for kind: Dictionary in terminal.stock.kinds:
		if kind["aside"] > 0:
			counts[kind["key"]] = kind["aside"]
	if counts.is_empty():
		return {}
	return _laid(terminal.words, _side(terminal.words, 0, 1, 1, [terminal.words.say("aside_title")], false, counts), 1)


static func _state(words: HubTransferWords, approved: bool, undone: String) -> String:
	if approved:
		return words.say("approved")
	return words.say(undone if undone != "" else "not_approved")


## Side `side` of `sides` across the face: its heading, a plate and a cell for each of
## `counts` on it. The kind `framed` has a cell also while there is none of it on the list.
static func _side(words: HubTransferWords, side: int, sides: int, rows: int, heading: Array[String], approved: bool,
		counts: Dictionary[String, int], framed: String = "") -> Array[Dictionary]:
	var sizes: Dictionary = words.tiles
	var gap: float = sizes["gap_m"]
	var cell: float = sizes["cell_height_m"]
	var plate: float = cell * rows
	var floor_m: float = sizes["bottom_m"]
	var header: float = sizes["header_height_m"]
	var columns: int = int(sizes["columns"]) * 2
	var first: int = side * int(sizes["columns"])
	var across: int = columns / sides
	var shown: Dictionary[String, int] = counts.duplicate()
	if framed != "" and not shown.has(framed) and shown.size() < across * rows:
		shown[framed] = 0
	var out: Array[Dictionary] = [
		{"type": TILE, "id": "side:%d" % side, "column": side, "columns": sides, "lines": heading, "selected": false,
			"color": words.approved_color if approved else null, "dark_ink": true, "font_size": int(sizes["header_font_size"]),
			"height_m": header, "at": Vector2(0.0, floor_m + plate + gap + header * 0.5)},
		{"type": TILE, "id": "plate:%d" % side, "column": side, "columns": sides,
			"lines": [words.say("nothing_here")] if shown.is_empty() else [], "selected": false, "color": null,
			"font_size": int(sizes["header_font_size"]), "height_m": plate / HubBoardStrips.BACK_FILL, "at": Vector2(0.0, floor_m + plate * 0.5)}]
	var place: int = 0
	for key: String in shown:
		if place == across * rows:
			break  # Of another build's list; `HubTransferPress` refuses to approve it.
		var rank: int = int(key.get_slice(":", 1))
		out.append({"type": GOODS, "id": "goods:%d:%s" % [side, key], "column": first + place % across, "columns": columns,
			"icon": {"group": DealStock.COMPONENT if rank == 0 else DealStock.CREW, "id": key.get_slice(":", 0)},
			"rank": rank, "count": str(shown[key]), "selected": key == framed, "icon_m": float(sizes["icon_m"]),
			"rank_m": float(sizes["rank_height_m"]), "font_size": int(sizes["count_font_size"]), "height_m": cell,
			"at": Vector2(0.0, floor_m + plate - cell * (float(place / across) + 0.5))})
		place += 1
	return out


static func _laid(words: HubTransferWords, items: Array[Dictionary], rows: int) -> Dictionary:
	var sizes: Dictionary = words.tiles
	var top: float = float(sizes["bottom_m"]) + float(sizes["cell_height_m"]) * rows + float(sizes["gap_m"]) * 1.5 \
		+ float(sizes["header_height_m"])
	return {"kind": "board", "text_floor_m": top, "tile_height_m": float(sizes["cell_height_m"]), "items": items}
