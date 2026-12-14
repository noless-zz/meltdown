class_name HubText
extends HubTextState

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
## Fewer words on a screen (#1300): see `HubTextRows`. Pointing at a station's
## drawing: see `HubTextAim`. The view state and the actions' names:
## `HubTextState`. Where the selection lands on a change: `HubTextChoose`.


func _init(p_model: HubModel) -> void:
	model = p_model
	_first_row()


## The current page's id.
func page_id() -> String:
	return model.pages()[page]


## Uses station `id`'s rows from now on and selects its first row; an unknown id
## goes back to the pages.
func choose_station(id: String) -> void:
	HubTextChoose.station(self, id)


## Reads ahead one piece of what choosing station `id` asks for
## (`HubTextKeep.read_ahead`, #2236); false, reading nothing, once all of it
## is kept. Changes no selection and no model.
func read_ahead(id: String) -> bool:
	return false if HubOutside.is_outside(id) else keep.read_ahead(model, id)


## After an outside station's rows changed from outside (`HubOutside`, #2297):
## keeps the selection on a row, or the first row when the object shows
## another screen than `screen_before`. Reads no model, so nothing kept is lost.
func outside_changed(screen_before: String) -> void:
	var from: Object = HubOutside.provider(self)
	if from != null and str(from.call("screen")) != screen_before:
		_first_row()
	else:
		_reselect(0)


## Back from a station to the pages, on the page shown before.
func leave_station() -> void:
	choose_station("")


## The current page (or station): its title, then one line per row. For a
## few frames after a build, a Workbench row out of any window's reach may
## still read as before it (#1993); every row a window can show is fresh.
func lines() -> Array[String]:
	var out: Array[String] = []
	if HubOutside.is_outside(station):
		out.append(HubOutside.title(self))
	else:
		var title_page: String = page_id() if station == "" else str(HubStationPages.STATIONS[station]["pages"][0])
		out.append(model.page_title(title_page))
	for entry: Dictionary in rows():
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
		keep.forget()
	else:
		window_on = null  # The stick scrolls the tree to what it selects again.
	_reselect(delta)


## Moves the selection by `delta` rows on the rows kept, keeping it on one.
func _reselect(delta: int) -> void:
	var count: int = _selectable().size()
	row = clampi(row + delta, 0, count - 1) if count > 0 else -1
	scroll()


## Turns `delta` pages, wrapping, and selects the new page's first row.
func turn_page(delta: int) -> void:
	page = posmod(page + delta, model.pages().size())
	_first_row()


## Rows a screen shows at once (`HubStationPages.rows_shown`).
func rows_shown() -> int:
	return HubStationPages.rows_shown(model, station, fit_slot, shows_tree(), shows_locker())


## Index into the rows (`lines()` without the title) of the first one shown;
## the selected row is always among the `rows_shown()` from there.
func first_shown() -> int:
	scroll()
	return top


## The selected row's one line of explanation, or "" when it has none.
func note() -> String:
	var line: int = selected_line()
	return str(rows()[line - 1].get("note", "")) if line > 0 else ""


## What the selected row does: {"action": "craft", "id"}, {"action": "fit",
## "slot", "id"} ("" empties the slot), {"action": "move", "slot", "id"},
## {"action": "launch"}, {"action": "resume"}, {"action": "strip"}, or {} for a row
## that only shows information.
func selected() -> Dictionary:
	var line: int = selected_line()
	if line < 0:
		return {}
	return (rows()[line - 1]["action"] as Dictionary).duplicate()


## Performs the selected row's action (`HubPress`); the model's reason, or "".
func press() -> String:
	var action: Dictionary = selected()
	var reason: String = HubPress.act(self, action)
	if VIEW_ACTIONS.has(str(action.get("action", ""))):
		_reselect(0)  # Only the view changed: the rows kept still hold (#1863).
		return reason
	if reason == "" and action.get("action", "") == ACTION_CRAFT and shows_tree() \
			and keep.after_build(model, str(action["id"])):
		_reselect(0)  # Only the page shown was read again; the rest over later frames (#1993).
		return reason
	keep.forget()  # The press may have changed the model.
	if reason == "" and fit_slot != "" and action.get("action", "") in [ACTION_FIT, ACTION_MOVE]:
		select_slot("", fit_slot)  # Fitted: back on the ship, on the slot just filled.
	move(0)  # The rows may have changed; keep the selection on one.
	return reason


## Reads one set a build left stale (`HubTextKeep.renew_next`, #1993); the
## stations call it on a frame with no press. What it read, or "".
func renew_next() -> String:
	return keep.renew_next(model)


## Whether the stick flips pages here and only the aim selects (#1771): the
## Workbench's tree and Locker (`HubBenchPages`).
func flips_pages() -> bool:
	return shows_tree() or shows_locker()


## Flips `delta` Workbench pages (`HubBenchPages.flip`); false before the first.
func flip(delta: int) -> bool:
	return HubBenchPages.flip(self, delta)


## Index of the Workbench page shown (`HubBenchPages`); -1 where the stick does not flip pages.
func page_shown() -> int:
	return HubBenchPages.shown(self) if flips_pages() else -1


## Shows Workbench face `p_face` with node or Locker item `id` selected (else
## the first row), the tree's window on `window` (`HubCraftTree.drawing`) or following it.
func show_on(p_face: String, id: String, window: Variant = null) -> void:
	HubTextChoose.show_face(self, p_face, id, window)


## Pointing at Locker item `id` (a tile) selects its row (`HubTextAim.point_item`).
func point_item(id: String) -> String:
	return HubTextAim.point_item(self, id)


## The selected row, or {}.
func selected_row() -> Dictionary:
	var line: int = selected_line()
	return rows()[line - 1] if line > 0 else {}


## Stick left with a bay slot chosen: back to the ship, on that slot; false otherwise.
func back() -> bool:
	return HubTextChoose.back(self)


## The bay slot or tree node at `at`, or "" (`HubTextAim.slot_at`).
func slot_at(at: Vector2) -> String:
	return HubTextAim.slot_at(self, at)


## Pointing at `at` selects the slot or node there (`HubTextAim.point_slot`).
func point_slot(at: Vector2) -> String:
	return HubTextAim.point_slot(self, at)


## What the station in use draws besides its words (`HubTextAim.drawing`), or {}.
func drawing() -> Dictionary:
	return HubTextAim.drawing(self)


## The fitting slots as mounts on the ship in the room (`HubFitMounts`, #1776).
func ship_mounts() -> Dictionary:
	return HubFitMounts.drawing(self)


## Pointing at the mount of `slot` selects its row at the bay (`HubFitMounts.point`).
func point_mount(slot: String) -> String:
	return HubFitMounts.point(self, slot)


## The Logbook's billboard on the base's wall (`HubLogFigures.billboard`,
## #1773): drawn whatever station is in use, so it needs none chosen.
func log_board() -> Dictionary:
	return HubLogFigures.billboard(model)


## The hangar door's buttons (`HubDoor`, #1775), drawn whatever station is in
## use; the one selected at a door station shows selected.
func door() -> Array[Dictionary]:
	return HubDoor.buttons(model, selected() if HubDoor.STATIONS.has(station) else {})


## Chooses bay slot `chosen` ("" for none) and selects slot `slot`'s row, or the first.
func select_slot(chosen: String, slot: String) -> void:
	HubTextChoose.select_slot(self, chosen, slot)


## Every row of the current page or station (`HubTextRows.listed`).
func rows() -> Array[Dictionary]:
	return HubTextRows.listed(self)


## Whether the Workbench shows its tree (or its Parts Locker) now.
func shows_tree() -> bool:
	return face == HubLocker.TREE and HubCraftTree.shows(model, station)


func shows_locker() -> bool:
	return face == HubLocker.LOCKER and HubLocker.shows(model, station)


## Indexes into `rows()` of the selectable rows.
func _selectable() -> Array[int]:
	return HubTextRows.selectable(rows())


## Selects the first selectable row and shows the top of the rows.
func _first_row() -> void:
	HubTextChoose.first_row(self)


## Index into the rows (`lines()` without the title) of the selection's last
## row: the selected row, or the last of the detail rows under it as far as a
## window can show them with it (#1357); -1 when nothing is selected.
func selection_end() -> int:
	return HubWindow.selection_end(rows(), selected_line() - 1, rows_shown())


## Keeps the selected row in view, with the detail rows under it (`HubTextRows.scrolled_top`).
func scroll() -> void:
	top = HubTextRows.scrolled_top(self)
