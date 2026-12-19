class_name HubText
extends HubTextDrawing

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
## Fewer words on a screen (#1300): see `HubTextRows`. What a station draws,
## pointing at it and the Workbench's faces: `HubTextDrawing`, which this
## extends (#2444). The view state and the actions' names: `HubTextState`.
## Where the selection lands on a change: `HubTextChoose`.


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


## The current page (or station): its title, then one line per row. Just after a
## build a Workbench row out of any window's reach may read as before it (#1993).
func lines() -> Array[String]:
	var out: Array[String] = []
	HubTextRows.renew(self, rows_shown() - 1)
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
## `move(0)` reads the rows and the crew afresh, for a model changed from outside.
func move(delta: int) -> void:
	if delta == 0:
		model.forget_crew()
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
			and HubKeepRenew.after_build(keep, model, str(action["id"])):
		_reselect(0)  # Only the built node was read again; the rest over later frames (#1993).
		return reason
	keep.forget()  # The press may have changed the model.
	if reason == "" and fit_slot != "" and action.get("action", "") in [ACTION_FIT, ACTION_MOVE]:
		select_slot("", fit_slot)  # Fitted: back on the ship, on the slot just filled.
	_reselect(0)  # Not `move(0)`: no press changes the crew, so its count holds (#2649).
	return reason


## Reads one set a build left stale (`HubKeepRenew.renew_next`, #1993); the
## stations call it on a frame with no press. What it read, or "".
func renew_next() -> String:
	return HubKeepRenew.renew_next(keep, model)


## The selected row, or {}.
func selected_row() -> Dictionary:
	var line: int = selected_line()
	return rows()[line - 1] if line > 0 else {}


## The hangar door's buttons (`HubDoor`, #1775), drawn at every station; the one selected at the Launch station shows so.
func door() -> Array[Dictionary]:
	return HubDoor.buttons(model, selected() if station == HubDoor.STATION else {})


## Every row of the current page or station (`HubTextRows.listed`).
func rows() -> Array[Dictionary]:
	return HubTextRows.listed(self)


## Indexes into `rows()` of the selectable rows (`HubTextKeep.selectable`).
func _selectable() -> Array[int]:
	return keep.selectable(rows())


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
