class_name HubTextChoose
extends RefCounted

## Where the hub text's selection lands when what it shows changes: a station
## taken into use or left, the Workbench's other face, a Fitting Bay slot, or a
## new page (#1992). Split from `HubText`, which calls these, to keep that file
## short. Choosing only changes view state, never the model (MP-2).


## Uses station `id`'s rows from now on and selects its first row; an unknown id
## goes back to the pages.
## The rows already read are kept (`HubTextKeep`): choosing changes no model.
static func station(text: HubText, id: String) -> void:
	if text.model.launch_asking:
		text.keep.forget()  # The Launch rows stop asking.
		text.model.first_mine.choose("")  # A card's pick only waits for the confirm: Launch flies the seed's (#2752).
	text.model.launch_asking = false  # Coming back to Launch asks again from the first step.
	text.station = id if HubStationPages.STATIONS.has(id) else ""
	text.fit_slot = ""
	text.face = HubLocker.TREE
	first_row(text)
	if text.shows_tree() and not text.keep.bench_pages(text.model).is_empty():
		HubBenchPages.turn_to(text, text.keep.bench_pages(text.model)[0])  # The first branch's page (#1771).
	elif HubLocker.shows(text.model, text.station):
		text.move(1)  # On the first upgrade; the face switch is one row up.


## Shows Workbench face `face` with node or Locker item `id` selected (else
## the first row), the tree's window on `window` (`HubCraftTree.drawing`) or following it.
static func show_face(text: HubText, face: String, id: String, window: Variant) -> void:
	text.face = face
	first_row(text)
	text.row = maxi(text.row, HubBenchPages.selectable_index(text.rows(), id))
	text.window_on = window
	text.scroll()


## Chooses bay slot `chosen` ("" for none) and selects slot `slot`'s row, or the first.
static func select_slot(text: HubText, chosen: String, slot: String) -> void:
	text.fit_slot = chosen
	first_row(text)
	var index: int = HubFitBay.selectable_index(text.rows(), slot)
	if index >= 0:
		text.row = index
		text.scroll()


## Stick left with a bay slot chosen: back to the ship, on that slot; false otherwise.
static func back(text: HubText) -> bool:
	if text.fit_slot == "":
		return false
	select_slot(text, "", text.fit_slot)
	return true


## Selects the first selectable row and shows the top of the rows.
static func first_row(text: HubText) -> void:
	text.window_on = null
	text.row = 0 if not HubTextRows.selectable(text.rows()).is_empty() else -1
	text.top = 0
	text.scroll()


## Selects `text`'s row that does `action` (the aim on a hangar door card,
## #2546); false, with the selection kept, when no selectable row does.
static func point_action(text: HubText, action: Dictionary) -> bool:
	var all: Array[Dictionary] = text.rows()
	var selectable: Array[int] = HubTextRows.selectable(all)
	for i: int in selectable.size():
		if all[selectable[i]].get("action", {}) == action:
			text.row = i
			text.move(0)
			return true
	return false


## Selects the row of `text`'s outside station (`HubOutside`) that does `action`; the
## selection stays where it is when none does.
static func outside_row(text: HubText, action: String) -> void:
	var all: Array[Dictionary] = text.rows()
	var selectable: Array[int] = HubTextRows.selectable(all)
	for i: int in selectable.size():
		if all[selectable[i]]["action"].get("do", "") == action:
			text.row = i
			text.scroll()
			return
