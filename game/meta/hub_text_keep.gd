class_name HubTextKeep
extends RefCounted

## What the hub text keeps between stick steps (PRF-1, CRW-2): each station's
## rows (#1537), the Workbench tree's layout (#1568, `HubCraftTree.layout_of`)
## and the Workbench's pages (#1771, `HubBenchPages.pages`).
## A step asks for them many times and the model has not changed in between, so
## they are read again only after `forget`: a press that may change the model,
## or `move(0)` for a model changed from outside.
##
## The rows of every station, bay slot and Workbench face are kept side by
## side, not only the last ones: the home base's walk under its arrival fade
## reads them all (`HubStationKeep`), and opening a station afterwards only
## shows them. Reading the Workbench's afresh at its opening took 7 to 10 ms
## of script on the desktop and a 57 ms frame on the headset (#1863).

## Each set of rows by station, bay slot and face; the values are `Array[Dictionary]`,
## kept untyped here so they are handed out as they were made, not copied.
var _rows: Dictionary = {}
var _layout: Dictionary = {}
## The Workbench's pages (`HubBenchPages.pages`), or null before they are read.
var _pages: Variant = null


## Reads everything afresh on the next ask.
func forget() -> void:
	_rows.clear()
	_layout = {}
	_pages = null


## Station `station`'s rows for bay slot `fit_slot`; the Parts Locker's with
## `locker` (the Workbench's other face).
func rows(model: HubModel, station: String, fit_slot: String, locker: bool) -> Array[Dictionary]:
	var wanted: String = "%s|%s|%s" % [station, fit_slot, locker]
	if not _rows.has(wanted):
		if station == HubFitBay.STATION:
			_rows[wanted] = HubFitBay.rows(model, fit_slot)
		else:
			_rows[wanted] = HubLocker.rows(model) if locker else HubStationPages.rows(model, station)
	return _rows[wanted]


## The Workbench tree's layout as of the last `forget`.
func tree_layout(model: HubModel) -> Dictionary:
	if _layout.is_empty():
		_layout = HubCraftTree.layout_of(model)
	return _layout


## The Workbench's pages (`HubBenchPages.pages`) as of the last `forget`; a
## stick flip asks for them several times.
func bench_pages(model: HubModel) -> Array[Dictionary]:
	if _pages == null:
		_pages = HubBenchPages.pages(model)
	return _pages


## How many sets of rows are kept now.
func kept_rows() -> int:
	return _rows.size()
