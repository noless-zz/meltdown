class_name HubWalkRows
extends RefCounted

## How `HubStationKeep`'s opening walk moves through the station in use
## (#1537, #1771, PRF-1, CRW-2): it draws a row, steps one row down, presses a
## row whose press only changes what the station shows and walks the rows
## behind it, and at the Workbench flips through its pages as its stick does.
## Rows that craft, fit, launch or resume are never pressed (MP-2). Split from
## `HubStationKeep` to keep that file short (#2716); the code moved as it was,
## `self` become `keep`. It calls the hub text by method name: no meta class.


## Draws the walk's next row and moves on to the one after it.
static func draw_next(keep: HubStationKeep) -> void:
	var hub: Object = keep._stations.hub
	(keep._redraw if keep._first else keep._redraw_row).call()
	keep._first = false
	keep.drawn += 1
	if keep._inner:
		keep._inner_step += 1
		if moved_on(hub) and keep._inner_step < HubStationKeep.MAX_ROWS:
			return
		keep._inner = false
		hub.call("choose_station", keep._stations.in_use)  # Back out, onto the row it was on.
		hub.call("move", -HubStationKeep.MAX_ROWS)
		if keep._step != 0:  # `move(0)` would read every station's rows afresh (#1863).
			hub.call("move", keep._step)
	elif not keep._paging and HubStationKeep.VIEW_ACTIONS.has(str((hub.call("selected") as Dictionary).get("action", ""))):
		hub.call("press")
		hub.call("move", -HubStationKeep.MAX_ROWS)
		keep._inner = true
		keep._inner_step = 0
		return
	keep._step += 1
	if not keep._paging and moved_on(hub) and keep._step < HubStationKeep.MAX_ROWS:
		return
	if paged_on(keep, hub):
		return
	keep._entered = false
	keep._read = false
	keep._station += 1
	if keep._station >= keep._stations.ids.size():
		keep.stop()


## Moves the selection one row down; false when it was already on the last.
static func moved_on(hub: Object) -> bool:
	var line: int = hub.call("selected_line")
	hub.call("move", 1)
	return int(hub.call("selected_line")) != line


## After a station's rows, where its stick flips pages (the Workbench, #1771):
## onto its first page, then each next one, as the stick shows them, since a
## page holds the tree's window on a whole branch. False once the last page
## was drawn, or for a station without pages.
static func paged_on(keep: HubStationKeep, hub: Object) -> bool:
	if not hub.has_method("page_shown"):
		return false
	if not keep._paging:
		hub.call("choose_station", keep._stations.in_use)  # Its first page, as the station opens.
		keep._paging = int(hub.call("page_shown")) >= 0
		return keep._paging
	var page: int = hub.call("page_shown")
	hub.call("flip", 1)
	return int(hub.call("page_shown")) != page
