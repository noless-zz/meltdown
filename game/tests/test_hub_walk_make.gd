extends RefCounted

## The opening walk makes the Workbench's view as a step of its own, between
## taking the station into use and its first drawing, so that drawing only
## draws (#2470, PRF-1, PRF-2, CRW-2). No other station gets the step, so Crew
## is drawn as early in the walk as before.

const Stations: GDScript = preload("res://tests/test_hub_stations.gd")
const MAX_STEPS: int = 5000


## The kinds of every step of a spread walk on a fresh rich hub, one step a
## frame, and whether the Workbench's view stood made and hidden after its
## make step, its first page's nodes kept: {"kinds", "made_hidden"}.
static func _walk() -> Dictionary:
	var room: HubRoom = HubRoom.new()
	var stations: HubStations = HubStations.new(room)
	room.add_child(stations)
	stations.open(Stations._hub(Stations._rich_profile()), true)
	var kinds: Array[String] = []
	var made_hidden: bool = false
	for step: int in MAX_STEPS:
		var kind: String = stations.keep._next_kind()
		kinds.append(kind)
		var done: bool = stations.keep.walk(0)
		if kind == HubStationKeep.MAKE + "/" + HubCraftTree.STATION:
			var view: HubTreeView = stations.tree_view(HubCraftTree.STATION)
			made_hidden = view != null and not view.visible and view.nodes.is_empty() and view.kept_count() > 0
		if done:
			break
	room.free()
	return {"kinds": kinds, "made_hidden": made_hidden}


func test_the_workbench_view_is_made_before_its_first_drawing() -> String:
	var walked: Dictionary = _walk()
	var kinds: Array[String] = walked["kinds"]
	var make: int = kinds.find(HubStationKeep.MAKE + "/" + HubCraftTree.STATION)
	if make < 0:
		return "the walk made no Workbench view as a step: %s" % [kinds]
	if kinds[make - 1] != HubStationKeep.ENTER or kinds[make + 1] != HubStationKeep.FIRST + "/" + HubCraftTree.STATION:
		return "the make step comes between %s and %s" % [kinds[make - 1], kinds[make + 1]]
	if not walked["made_hidden"]:
		return "after its make step the Workbench's view was not made, hidden, with nodes kept"
	return ""


func test_no_other_station_gets_a_make_step() -> String:
	var kinds: Array[String] = _walk()["kinds"]
	for kind: String in kinds:
		if kind.begins_with(HubStationKeep.MAKE + "/") and kind != HubStationKeep.MAKE + "/" + HubCraftTree.STATION:
			return "the walk has a step %s" % kind
	if kinds.count(HubStationKeep.MAKE + "/" + HubCraftTree.STATION) != 1:
		return "the Workbench's view was made %d times" % kinds.count(HubStationKeep.MAKE + "/" + HubCraftTree.STATION)
	return ""
