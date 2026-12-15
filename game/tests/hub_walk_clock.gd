extends RefCounted

## A hub text on a fake clock, for `test_hub_station_keep_budget.gd` (#2440):
## it answers the opening walk as the real hub text does and moves the clock
## on by a set cost for each call that does work, and `draw` moves it on as a
## station's drawing would. Every cost is above half the walk's 4 ms budget
## for a drawing, as a Workbench row is on the headset, so the walk before
## #2440 drew one row a frame.

const READ_USEC: int = 300
const CHOOSE_USEC: int = 450
const PRESS_USEC: int = 300
const FIRST_USEC: int = 3200
const WORKBENCH_ROW_USEC: int = 2600
const ROW_USEC: int = 2100

var now: int = 0
## Calls to `read_ahead`, the last of each station's included.
var reads: int = 0
var hub: HubText
var stations: HubStations
var keep: HubStationKeep


func _init(p_hub: HubText) -> void:
	hub = p_hub


func ticks() -> int:
	return now


## The walk's `redraw`: a station's first drawing, or a later row.
func draw() -> void:
	if keep._first:
		now += FIRST_USEC
	elif stations.in_use == HubCraftTree.STATION:
		now += WORKBENCH_ROW_USEC
	else:
		now += ROW_USEC


func read_ahead(id: String) -> bool:
	now += READ_USEC
	reads += 1
	return hub.read_ahead(id)


func choose_station(id: String) -> void:
	now += CHOOSE_USEC
	hub.choose_station(id)


func press() -> String:
	now += PRESS_USEC
	return hub.press()


func move(delta: int) -> void:
	hub.move(delta)


func selected() -> Dictionary:
	return hub.selected()


func selected_line() -> int:
	return hub.selected_line()


func leave_station() -> void:
	hub.leave_station()


func flip(delta: int) -> bool:
	return hub.flip(delta)


func page_shown() -> int:
	return hub.page_shown()

