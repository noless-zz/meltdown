extends RefCounted

## Opening a station builds and reads nothing in the frame it appears (#1863,
## PRF-1, PRF-2, CRW-2, ARC-3): the walk under the home base's arrival fade
## draws every station (`HubStationKeep`) and the hub text keeps every
## station's rows, the Workbench tree's layout and its pages
## (`HubTextKeep`), so the first opening of each station makes no node, mesh,
## material or texture and reads no rows afresh. The Workbench read its rows
## and pages again at every opening: about 10 ms of script on the desktop and
## a 57 ms frame on the headset. A press that changes the model still reads
## everything afresh; one that only changes the view does not.

const Stations: GDScript = preload("res://tests/test_hub_stations.gd")
const Keep: GDScript = preload("res://tests/test_hub_station_keep.gd")


## What the hub text keeps now: each set of rows, the tree's layout and the
## Workbench's pages, by the instance that holds them.
static func _kept(hub: HubText) -> Dictionary:
	var rows: Dictionary = {}
	for key: String in hub.keep._rows:
		rows[key] = hub.keep._rows[key]
	return {"rows": rows, "layout": hub.keep._layout, "pages": hub.keep._pages}


## Why `now` is not what `before` held, instance for instance, or "".
static func _changed(before: Dictionary, now: Dictionary) -> String:
	var rows_before: Dictionary = before["rows"]
	var rows_now: Dictionary = now["rows"]
	for key: String in rows_now:
		if not rows_before.has(key):
			return "rows for %s were read afresh" % key
		if not is_same(rows_before[key], rows_now[key]):
			return "rows for %s were read again" % key
	if rows_now.size() != rows_before.size():
		return "%d sets of rows were dropped" % (rows_before.size() - rows_now.size())
	if not is_same(before["layout"], now["layout"]):
		return "the tree's layout was read again"
	if not is_same(before["pages"], now["pages"]):
		return "the Workbench's pages were read again"
	return ""


func test_the_first_opening_of_each_station_makes_and_reads_nothing() -> String:
	var hub: HubText = Keep._hub()
	var stations: HubStations = Stations._open(hub)
	var room: Node = stations.get_parent()
	var built: Dictionary = HubCensus.take(room)
	var before: Dictionary = _kept(hub)
	var result: String = ""
	if (before["rows"] as Dictionary).size() < stations.ids.size() or (before["layout"] as Dictionary).is_empty() \
			or before["pages"] == null:
		result = "the walk kept only %s" % [(before["rows"] as Dictionary).keys()]
	for id: String in stations.ids:
		if result != "":
			break
		Stations._use(stations, id)
		if stations.in_use != id:
			result = "%s was not taken into use" % id
			break
		var made: Dictionary[String, int] = HubCensus.made(built, HubCensus.take(room))
		var changed: String = _changed(before, _kept(hub))
		if HubCensus.total(made) > 0:
			result = "opening %s made %s" % [id, made]
		elif changed != "":
			result = "opening %s: %s" % [id, changed]
	Stations._free(stations)
	return result


func test_leaving_and_opening_the_workbench_again_reads_nothing() -> String:
	var hub: HubText = Keep._hub()
	var stations: HubStations = Stations._open(hub)
	var before: Dictionary = _kept(hub)
	var result: String = ""
	for turn: int in 3:
		Stations._use(stations, HubLocker.STATION)
		Stations._tap(stations, DevMenuModel.RIGHT)  # A page on, as the stick flips it (#1771).
		Stations._use(stations, "fit")
		result = _changed(before, _kept(hub))
		if result != "":
			result = "round %d: %s" % [turn + 1, result]
			break
	Stations._free(stations)
	return result


func test_a_view_press_keeps_what_was_read_and_a_fit_reads_it_afresh() -> String:
	var hub: HubText = Keep._hub()
	var weapon: String = AcceptanceCraftAndFitCheck.first_weapon(hub.model)
	if weapon == "" or hub.model.craft(weapon) != "":
		return "the rich profile builds no weapon"
	hub.move(0)  # The model changed from outside.
	hub.choose_station(HubFitBay.STATION)
	hub.rows()
	var ship: Dictionary = _kept(hub)
	hub.move(-1000)
	while hub.selected().get("action", "") != HubFitBay.ACTION_SLOT and hub.selected_line() < hub.lines().size() - 1:
		hub.move(1)
	if hub.press() != "" or hub.fit_slot == "":
		return "no slot was taken: %s" % hub.selected()
	var after_slot: Dictionary = _kept(hub)
	for key: String in ship["rows"]:
		if not is_same((ship["rows"] as Dictionary)[key], (after_slot["rows"] as Dictionary).get(key)):
			return "taking a slot read the ship's rows again"
	if (after_slot["rows"] as Dictionary).size() != (ship["rows"] as Dictionary).size() + 1:
		return "taking a slot kept %s" % [(after_slot["rows"] as Dictionary).keys()]
	var slot: String = hub.fit_slot
	var fit: Dictionary = {"action": HubText.ACTION_FIT, "slot": slot, "id": weapon}
	hub.move(-1000)
	while hub.selected() != fit and hub.selected_line() < hub.lines().size() - 1:
		hub.move(1)
	if hub.selected() != fit:
		return "slot %s offers no %s" % [slot, weapon]
	var reason: String = hub.press()
	var fresh: Dictionary = _kept(hub)
	if reason != "":
		return "the fit was refused: %s" % reason
	for key: String in fresh["rows"]:
		if is_same((after_slot["rows"] as Dictionary).get(key), (fresh["rows"] as Dictionary)[key]):
			return "after a fit the rows for %s were kept from before it" % key
	return ""
