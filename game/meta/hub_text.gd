class_name HubText
extends RefCounted

## The hub as lines of text with a selected row (CRW-2, CRF-3, CRF-4, #1058), so
## a hub panel only draws lines: stick up and down calls `move`, left and right
## `turn_page`, A `press`. Every word comes from `data/hub/hub.json` through the
## model's `HubConfig` (ARC-4, NAM-3); names from other data files (upgrade,
## component, role and weapon names) are shown as those files give them, never
## their ids (#1317).
##
## `press` acts only through the `HubModel`, so it changes the profile and the
## fitting and nothing else (MP-2); saving them stays the caller's job.
##
## In the home base room (#1299) each station shows a part of the pages: while
## `station` names one, the rows are its pages' rows (`HubStationPages`) of its
## row group, so a station and the flat panel cannot disagree on what a row
## does. The Workbench has two faces, its tree and the Parts Locker (`face`, #1413).
##
## Fewer words on a screen (#1300): a screen shows at most `rows_shown()` rows,
## from `first_shown()`, scrolled so the selected row stays in view, and a row's
## longer explanation (`note()`) only while it is selected.

const ACTION_CRAFT: String = "craft"
const ACTION_FIT: String = "fit"
## Takes an upgrade fitted elsewhere into the row's slot (#1336).
const ACTION_MOVE: String = "move"
const ACTION_LAUNCH: String = "launch"
const ACTION_RESUME: String = "resume"
## Unmounts every fitted upgrade at once (#1357).
const ACTION_STRIP: String = "strip"
## Switches the Workbench between its tree and its Parts Locker (#1413).
const ACTION_FACE: String = "face"
## Upgrade kind that fits each slot kind; a kind not listed offers no upgrade.
## A part slot (#1094) takes only upgrades of its own kind.
const FITS: Dictionary[String, String] = {"primary": "weapon", "secondary": "secondary", "utility": "module",
	"shield": "shield", "hull": "hull", "engine": "engine"}

var model: HubModel
## Index into `model.pages()` of the page shown.
var page: int = 0
## Index among the current page's selectable rows; -1 when it has none.
var row: int = 0
## The station in use (a key of `HubStationPages.STATIONS`), or "" for the pages.
var station: String = ""
## The loadout section the last successful launch press gave; {} before one.
var launched: Dictionary = {}
## The action the last successful resume press gave (`{"resume": true}`); {} before one.
var resumed: Dictionary = {}
## Index into the rows (`lines()` without the title) of the first one shown.
var top: int = 0
## The Fitting Bay's chosen slot (`HubFitBay`, #1366), or "" while picking one.
var fit_slot: String = ""
## The Workbench's face (`HubLocker.TREE` or `LOCKER`); view state, never saved.
var face: String = HubLocker.TREE
## The station's rows as last read and what they were read for (#1537): a stick
## step asks for them a dozen times and the model has not changed in between.
var _kept_rows: Array[Dictionary] = []
var _kept_for: String = ""
## The node the Workbench tree's window stays on while the aim selects (#1710),
## or null to follow the selection: a window that scrolled to each node the aim
## reached slid the next node under the ray, and the selection with it.
var _window_on: Variant = null


func _init(p_model: HubModel) -> void:
	model = p_model
	_first_row()


## The current page's id.
func page_id() -> String:
	return model.pages()[page]


## Uses station `id`'s rows from now on and selects its first row; an unknown id
## goes back to the pages.
func choose_station(id: String) -> void:
	_kept_for = ""
	station = id if HubStationPages.STATIONS.has(id) else ""
	fit_slot = ""
	face = HubLocker.TREE
	_first_row()
	if HubLocker.shows(model, station):
		move(1)  # On the first upgrade; the face switch is one row up.


## Back from a station to the pages, on the page shown before.
func leave_station() -> void:
	choose_station("")


## The current page (or station): its title, then one line per row.
func lines() -> Array[String]:
	var title_page: String = page_id() if station == "" else str(HubStationPages.STATIONS[station]["pages"][0])
	var out: Array[String] = [model.page_title(title_page)]
	for entry: Dictionary in _rows():
		out.append(entry["text"])
	return out


## Index into `lines()` of the selected row; -1 when nothing can be selected.
func selected_line() -> int:
	var selectable: Array[int] = _selectable()
	if row < 0 or row >= selectable.size():
		return -1
	return selectable[row] + 1


## Moves the selection by `delta` rows, stopping at the first and last.
## `move(0)` reads the rows afresh, for a model changed from outside.
func move(delta: int) -> void:
	if delta == 0:
		_kept_for = ""
	else:
		_window_on = null  # The stick scrolls the tree to what it selects again.
	var count: int = _selectable().size()
	row = clampi(row + delta, 0, count - 1) if count > 0 else -1
	_scroll()


## Turns `delta` pages, wrapping, and selects the new page's first row.
func turn_page(delta: int) -> void:
	page = posmod(page + delta, model.pages().size())
	_first_row()


## Rows a screen shows at once (`HubStationPages.rows_shown`).
func rows_shown() -> int:
	return HubStationPages.rows_shown(model, station, fit_slot, _tree(), _locker())


## Index into the rows (`lines()` without the title) of the first one shown;
## the selected row is always among the `rows_shown()` from there.
func first_shown() -> int:
	_scroll()
	return top


## The selected row's one line of explanation, or "" when it has none.
func note() -> String:
	var line: int = selected_line()
	return str(_rows()[line - 1].get("note", "")) if line > 0 else ""


## What the selected row does: {"action": "craft", "id"}, {"action": "fit",
## "slot", "id"} ("" empties the slot), {"action": "move", "slot", "id"},
## {"action": "launch"}, {"action": "resume"}, {"action": "strip"}, or {} for a row
## that only shows information.
func selected() -> Dictionary:
	var line: int = selected_line()
	if line < 0:
		return {}
	return (_rows()[line - 1]["action"] as Dictionary).duplicate()


## Performs the selected row's action through the model. Returns the model's
## reason, or "" on success (and for an information row); a refused build gives
## the locked row's words instead of the tree's ids (#1317).
func press() -> String:
	var action: Dictionary = selected()
	var reason: String = ""
	match action.get("action", ""):
		HubFitBay.ACTION_SLOT:
			_select_slot(action["slot"], "")
		ACTION_CRAFT:
			reason = model.craft(action["id"])
			if reason != "" and HubCraftRows.reason(model, action["id"]) != "":
				reason = HubCraftRows.reason(model, action["id"])  # Words, not the tree's ids.
		ACTION_FIT:
			reason = model.fit(action["slot"], action["id"])
		ACTION_MOVE:
			reason = model.move(action["slot"], action["id"])
		ACTION_STRIP:
			reason = model.strip()
		ACTION_FACE:
			face = str(action["face"])
			_first_row()  # On the switch, so A switches back.
		ACTION_LAUNCH:
			reason = model.launch_check()
			if reason == "":
				launched = model.launch()
		ACTION_RESUME:
			var result: Variant = model.resume()
			if typeof(result) == TYPE_DICTIONARY:
				resumed = result
			else:
				reason = str(result)
	_kept_for = ""  # The press may have changed the model.
	if reason == "" and fit_slot != "" and action.get("action", "") in [ACTION_FIT, ACTION_MOVE]:
		_select_slot("", fit_slot)  # Fitted: back on the ship, on the slot just filled.
	move(0)  # The rows may have changed; keep the selection on one.
	return reason


## Stick left with a bay slot chosen: back to the ship, on that slot; false otherwise.
func back() -> bool:
	if fit_slot == "":
		return false
	_select_slot("", fit_slot)
	return true


## The slot at `at` (metres on the bay's drawn ship) while one is picked, or
## the Workbench tree's node there (#1367), or "".
func slot_at(at: Vector2) -> String:
	if _tree():
		return HubCraftTree.node_at(model, str(_window_on) if _window_on != null else HubCraftTree.selected_node(_rows(), selected_line() - 1), at)
	return HubFitBay.slot_at(model, at) if station == HubFitBay.STATION and fit_slot == "" else ""


## Pointing at `at` selects the slot or node there (`slot_at`), which it returns.
func point_slot(at: Vector2) -> String:
	var slot: String = slot_at(at)
	if slot != "" and _tree():
		if _window_on == null:
			_window_on = HubCraftTree.selected_node(_rows(), selected_line() - 1)
		row = HubCraftTree.selectable_index(_rows(), slot)
		_scroll()
	elif slot != "":
		_select_slot("", slot)
	return slot


## What the station in use draws besides its words (`HubFitBay.drawing`,
## `HubCraftTree.drawing`, `HubLocker.drawing`, `HubBoard.drawing`), or {}.
func drawing() -> Dictionary:
	if _locker():
		return HubLocker.drawing(model, _rows(), selected_line() - 1)
	if _tree():
		return HubCraftTree.drawing(model, _rows(), selected_line() - 1, _window_on)
	if HubBoard.shows(model, station):
		return HubBoard.drawing(model, station, _rows(), selected_line() - 1)
	if station != HubFitBay.STATION:
		return {}
	return HubFitBay.drawing(model, fit_slot, _rows(), selected_line() - 1)


## Chooses bay slot `chosen` ("" for none) and selects slot `slot`'s row, or the first.
func _select_slot(chosen: String, slot: String) -> void:
	fit_slot = chosen
	_first_row()
	var index: int = HubFitBay.selectable_index(_rows(), slot)
	if index >= 0:
		row = index
		_scroll()


## Every row of the current page or station: `text`, `action`, whether it is
## `selectable`, and on some Fitting Bay rows a `group`.
## A Workbench upgrade's detail rows (`detail_of`) show only under the selected
## upgrade (#1300); they cannot be selected, so hiding them moves no selection.
## A row with no action id may own detail rows by its `owns` key (#1357).
func _rows() -> Array[Dictionary]:
	var rows: Array[Dictionary] = _page_rows(page_id()) if station == "" else _station_rows()
	var owner: String = ""
	var selectable: int = 0
	for entry: Dictionary in rows:
		if entry["selectable"]:
			if selectable == row:
				owner = str(entry.get("owns", (entry["action"] as Dictionary).get("id", "")))
			selectable += 1
	return rows.filter(func(entry: Dictionary) -> bool: return str(entry.get("detail_of", owner)) == owner)


func _station_rows() -> Array[Dictionary]:
	var wanted: String = "%s|%s|%s" % [station, fit_slot, face]
	if _kept_for != wanted:
		if station == HubFitBay.STATION:
			_kept_rows = HubFitBay.rows(model, fit_slot)
		else:
			_kept_rows = HubLocker.rows(model) if _locker() else HubStationPages.rows(model, station)
		_kept_for = wanted
	return _kept_rows


## Whether the Workbench shows its tree (or its Parts Locker) now.
func _tree() -> bool:
	return face == HubLocker.TREE and HubCraftTree.shows(model, station)


func _locker() -> bool:
	return face == HubLocker.LOCKER and HubLocker.shows(model, station)


func _page_rows(id: String) -> Array[Dictionary]:
	return HubStationPages.page_rows(model, id)


## Indexes into `_rows()` of the selectable rows.
func _selectable() -> Array[int]:
	var out: Array[int] = []
	var rows: Array[Dictionary] = _rows()
	for i: int in rows.size():
		if rows[i]["selectable"]:
			out.append(i)
	return out


## Selects the first selectable row and shows the top of the rows.
func _first_row() -> void:
	_window_on = null
	row = 0 if not _selectable().is_empty() else -1
	top = 0
	_scroll()


## Index into the rows (`lines()` without the title) of the selection's last
## row: the selected row, or the last of the detail rows under it as far as a
## window can show them with it (#1357); -1 when nothing is selected.
func selection_end() -> int:
	return HubWindow.selection_end(_rows(), selected_line() - 1, rows_shown())


## Keeps the selected row in view and, as far as the window allows, the detail
## rows under it, so a fit's before and after is seen with it (#1357).
func _scroll() -> void:
	var selectable: Array[bool] = []
	for entry: Dictionary in _rows():
		selectable.append(bool(entry["selectable"]))
	top = HubWindow.scrolled(top, selected_line() - 1, selectable, rows_shown())
	var last: int = selection_end()
	if last >= top + rows_shown():
		top = last - rows_shown() + 1
