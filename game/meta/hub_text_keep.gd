class_name HubTextKeep
extends RefCounted

## What the hub text keeps between stick steps (PRF-1, CRW-2): a station's rows
## (#1537) and the Workbench tree's layout (#1568, `HubCraftTree.layout_of`). A
## step asks for both many times and the model has not changed in between, so
## they are read again only after `forget`: a press, `move(0)` for a model
## changed from outside, or a new station.

var _rows: Array[Dictionary] = []
var _rows_for: String = ""
var _layout: Dictionary = {}


## Reads everything afresh on the next ask.
func forget() -> void:
	_rows_for = ""
	_layout = {}


## Station `station`'s rows for bay slot `fit_slot`; the Parts Locker's with
## `locker` (the Workbench's other face).
func rows(model: HubModel, station: String, fit_slot: String, locker: bool) -> Array[Dictionary]:
	var wanted: String = "%s|%s|%s" % [station, fit_slot, locker]
	if _rows_for != wanted:
		if station == HubFitBay.STATION:
			_rows = HubFitBay.rows(model, fit_slot)
		else:
			_rows = HubLocker.rows(model) if locker else HubStationPages.rows(model, station)
		_rows_for = wanted
	return _rows


## The Workbench tree's layout as of the last `forget`.
func tree_layout(model: HubModel) -> Dictionary:
	if _layout.is_empty():
		_layout = HubCraftTree.layout_of(model)
	return _layout
