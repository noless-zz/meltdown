class_name HubTextAim
extends RefCounted

## What the aim points at on a station's drawing and what that drawing is, for
## `HubText` (CRW-2, CRF-4), split from it to keep that file short (#1818).
## Pointing at the Fitting Bay's ship picks a slot (#1366), at the Workbench
## tree a node (#1367, #1710), at a Parts Locker tile an item (#1771). It only
## moves the text's selection; the model is never changed here (MP-2).


## The slot at `at` (metres on the bay's drawn ship) while one is picked, or
## the Workbench tree's node there (#1367), or "".
static func slot_at(text: HubText, at: Vector2) -> String:
	if text.shows_tree():
		var window: String = str(text.window_on) if text.window_on != null else _selected_node(text)
		return HubCraftTree.node_at(text.model, window, at, text.keep.tree_layout(text.model))
	if text.station == HubFitBay.STATION and text.fit_slot == "":
		return HubFitBay.slot_at(text.model, at)
	return ""


## Pointing at `at` selects the slot or node there (`slot_at`), which it returns.
## On the tree the window stays where it was while the aim selects (#1710).
static func point_slot(text: HubText, at: Vector2) -> String:
	var slot: String = slot_at(text, at)
	if slot != "" and text.shows_tree():
		if text.window_on == null:
			text.window_on = _selected_node(text)
		text.row = HubCraftTree.selectable_index(text.rows(), slot)
		text.scroll()
	elif slot != "":
		text.select_slot("", slot)
	return slot


## Pointing at Locker item `id` (a tile) selects its row (#1771); "" elsewhere.
static func point_item(text: HubText, id: String) -> String:
	if not text.shows_locker() or HubBenchPages.selectable_index(text.rows(), id) < 0:
		return ""
	text.show_on(HubLocker.LOCKER, id)
	return id


## What the station in use draws besides its words (`HubFitBay.drawing`,
## `HubCraftTree.drawing`, `HubLocker.drawing`, `HubBoard.drawing`), or {}.
static func drawing(text: HubText) -> Dictionary:
	var model: HubModel = text.model
	var at: int = text.selected_line() - 1
	if HubOutside.is_outside(text.station):  # Its own tiles (#2702), from its object.
		var selected: Dictionary = text.rows()[at].get("action", {}) if at >= 0 and at < text.rows().size() else {}
		return HubOutside.drawing(text, str(selected.get("do", "")))
	if text.shows_locker():
		return HubLocker.drawing(model, text.rows(), at)
	if text.shows_tree():
		return text.keep.tree_drawing(model, text.rows(), at, text.window_on, text.row)
	if HubBoard.shows(model, text.station):
		return HubBoard.drawing(model, text.station, text.rows(), at)
	if text.station != HubFitBay.STATION:
		return {}
	return HubFitBay.drawing(model, text.fit_slot, text.rows(), at)


static func _selected_node(text: HubText) -> String:
	return HubCraftTree.selected_node(text.rows(), text.selected_line() - 1)
