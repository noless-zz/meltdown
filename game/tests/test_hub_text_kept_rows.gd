extends RefCounted

## The hub text reads a station's rows once and keeps them between stick
## steps (#1537, PRF-1, CRF-3, CRF-4): what it shows is always what a hub text
## made afresh on the same model shows, through stepping, a craft, a fit, a
## face switch and a model changed from outside followed by `move(0)`; and a
## stick step no longer reads the rows again.

const Stations: GDScript = preload("res://tests/test_hub_stations.gd")
const MAX_ROWS: int = 80


## What a hub text shows now, for comparing two of them.
static func _shown(hub: HubText) -> Dictionary:
	return {"lines": hub.lines(), "line": hub.selected_line(), "note": hub.note(), "action": hub.selected(),
		"first": hub.first_shown(), "rows": hub.rows_shown(), "drawing": hub.drawing()}


## A hub text made now on `hub`'s model and brought to where `hub` stands.
static func _fresh(hub: HubText) -> HubText:
	var fresh: HubText = HubText.new(hub.model)
	fresh.page = hub.page
	fresh.station = hub.station
	fresh.fit_slot = hub.fit_slot
	fresh.face = hub.face
	fresh.row = hub.row
	fresh.top = hub.top
	return fresh


static func _differs(hub: HubText, when: String) -> String:
	var kept: Dictionary = _shown(hub)
	var fresh: Dictionary = _shown(_fresh(hub))
	for key: String in kept:
		if kept[key] != fresh[key]:
			return "%s: %s is %s, read afresh it is %s" % [when, key, kept[key], fresh[key]]
	return ""


## Moves down until the selected row does `want`; false when no row does.
static func _select(hub: HubText, want: Dictionary) -> bool:
	hub.move(-MAX_ROWS)
	for step: int in MAX_ROWS:
		var found: Dictionary = hub.selected()
		var matches: bool = true
		for key: String in want:
			matches = matches and found.get(key) == want[key]
		if matches:
			return true
		hub.move(1)
	return false


func test_kept_rows_always_match_rows_read_afresh() -> String:
	var hub: HubText = Stations._hub(Stations._rich_profile())
	hub.model.parts = HubPartInfo.load_shipped()
	for station: String in Stations.ORDER:
		hub.choose_station(station)
		for step: int in MAX_ROWS:
			var problem: String = _differs(hub, "%s row %d" % [station, step])
			if problem != "":
				return problem
			var line: int = hub.selected_line()
			hub.move(1)
			if hub.selected_line() == line:
				break
	hub.choose_station(HubCraftTree.STATION)
	if not _select(hub, {"action": HubText.ACTION_CRAFT, "id": "ember_coil"}) or hub.press() != "":
		return "the Workbench did not build ember_coil"
	var after_craft: String = _differs(hub, "after a craft")
	if after_craft != "":
		return after_craft
	if not _select(hub, {"action": HubText.ACTION_FACE}) or hub.press() != "":
		return "the Workbench has no face switch"
	var after_face: String = _differs(hub, "on the Parts Locker")
	if after_face != "":
		return after_face
	hub.choose_station(HubFitBay.STATION)
	if not _select(hub, {"action": HubFitBay.ACTION_SLOT, "slot": "primary[0]"}) or hub.press() != "":
		return "the Fitting Bay has no primary[0] slot"
	var in_slot: String = _differs(hub, "in a slot's items")
	if in_slot != "":
		return in_slot
	if not _select(hub, {"action": HubText.ACTION_FIT, "id": "ember_coil"}) or hub.press() != "":
		return "the slot does not offer ember_coil"
	return _differs(hub, "after a fit")


func test_move_zero_reads_a_model_changed_from_outside() -> String:
	var hub: HubText = Stations._hub(Stations._rich_profile())
	hub.choose_station(HubCraftTree.STATION)
	hub.lines()
	if hub.model.craft("ember_coil") != "":
		return "the model did not build ember_coil"
	hub.move(0)
	return _differs(hub, "after a craft from outside and move(0)")


func test_a_stick_step_does_not_read_the_rows_again() -> String:
	var hub: HubText = Stations._hub(Stations._rich_profile())
	hub.choose_station(HubCraftTree.STATION)
	var rows: Array[Dictionary] = _station_rows(hub)
	hub.move(1)
	hub.lines()
	hub.drawing()
	if not is_same(rows, _station_rows(hub)):
		return "a step down read the Workbench's rows again"
	hub.press()
	if is_same(rows, _station_rows(hub)):
		return "a press kept the rows it had"
	return ""


## The station's rows as the text keeps them (`HubTextRows.listed` reads them so).
static func _station_rows(hub: HubText) -> Array[Dictionary]:
	return hub.keep.rows(hub.model, hub.station, hub.fit_slot, hub.shows_locker())
