extends RefCounted

## The opening walk draws a Workbench row as only what that row adds (#2463,
## PRF-1, PRF-2, CRW-2): the Workbench's rows, words and drawing, once a step,
## not the room's shared pictures nor the other stations, which a Workbench
## row does not change. A Fitting Bay row moves the cradle ship's selected
## mount, so its step still draws the shared pictures. That the walk still
## makes what the one-go walk makes, and ten rounds after it make nothing, is
## `test_hub_station_keep_spread.gd`'s.

const Keep: GDScript = preload("res://tests/test_hub_station_keep.gd")
const Counting: GDScript = preload("res://tests/hub_counting_text.gd")
const MAX_STEPS: int = 5000


## Walks a spread opening on a counting hub text one step a frame; per step,
## its kind and what it asked the hub text to draw: [{"kind", "drawings", "shared"}].
static func _steps() -> Array[Dictionary]:
	var hub: HubText = Counting.new(Keep._hub().model)
	var room: HubRoom = HubRoom.new()
	var stations: HubStations = HubStations.new(room)
	room.add_child(stations)
	stations.open(hub, true)
	var steps: Array[Dictionary] = []
	for step: int in MAX_STEPS:
		var kind: String = stations.keep._next_kind()
		var drawings: int = hub.get("drawings")
		var shared: int = hub.get("shared")
		var done: bool = stations.keep.walk(0)
		steps.append({"kind": kind, "drawings": int(hub.get("drawings")) - drawings,
			"shared": int(hub.get("shared")) - shared})
		if done:
			break
	room.free()
	return steps


static func _of(steps: Array[Dictionary], kind: String) -> Array[Dictionary]:
	return steps.filter(func(step: Dictionary) -> bool: return step["kind"] == kind)


func test_a_workbench_row_step_draws_the_workbench_once_and_nothing_shared() -> String:
	var steps: Array[Dictionary] = _steps()
	var rows: Array[Dictionary] = _of(steps, HubStationKeep.ROW + "/" + HubCraftTree.STATION)
	if rows.size() < 10:
		return "the walk took %d Workbench row steps, fewer than the rich hub's rows" % rows.size()
	for index: int in rows.size():
		if rows[index]["drawings"] != 1:
			return "Workbench row step %d drew the station %d times" % [index + 1, rows[index]["drawings"]]
		if rows[index]["shared"] != 0:
			return "Workbench row step %d drew the room's shared pictures again (%d reads)" % [
				index + 1, rows[index]["shared"]]
	return ""


func test_first_drawings_and_bay_rows_still_draw_the_shared_pictures() -> String:
	var steps: Array[Dictionary] = _steps()
	for kind: String in [HubStationKeep.FIRST + "/" + HubCraftTree.STATION, HubStationKeep.ROW + "/" + HubFitBay.STATION]:
		var found: Array[Dictionary] = _of(steps, kind)
		if found.is_empty():
			return "the walk took no %s step" % kind
		for step: Dictionary in found:
			if step["shared"] < 3:
				return "a %s step drew %d of the 3 shared pictures" % [kind, step["shared"]]
	return ""
