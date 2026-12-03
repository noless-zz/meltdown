extends RefCounted

## Every item card's words keep inside the template's card box (#1713, CRW-2,
## DEV-1, DEV-7): on every station that shows a card (the Workbench's tree
## and its Parts Locker, the Fitting Bay's slots and each slot's items, Crew
## Quarters and the Logbook), each row is stepped onto and every shown line of
## its card is measured as its label draws it (`HubListMeasure`), with a
## profile that has built everything and one that has nothing, so both the
## "Built" and the longer "Needs ..." cards are met. Lines wrap at the card's
## width rather than shrink, so the card's font stays the template's (#1359).

const Stations: GDScript = preload("res://tests/test_hub_stations.gd")
const Bay: GDScript = preload("res://tests/test_hub_fit_bay.gd")
const MOST_ROWS: int = 300


## A hub with everything crafted, crew of every role and a flown logbook.
static func _full_hub() -> HubText:
	var hub: HubText = Bay._built_hub()
	var roles: Array = JSON.parse_string(FileAccess.get_file_as_string(Stations.ROLES_PATH)).get("roles", [])
	for role: Variant in roles:
		var id: String = str((role as Dictionary).get("id", "")) if role is Dictionary else str(role)
		hub.model.profile.crew.append({Profile.CREW_ID: "crew-%d" % hub.model.profile.crew.size(), Profile.CREW_ROLE: id})
	hub.model.profile.stats.runs_started = 12
	hub.model.profile.stats.runs_won = 3
	hub.model.profile.stats.deepest_level = 5
	hub.model.profile.stats.components_banked = 240
	hub.leave_station()
	return hub


## A hub on a new profile: nothing held, nothing crafted.
static func _bare_hub() -> HubText:
	var hub: HubText = Stations._hub(Profile.new())
	hub.model.parts = HubPartInfo.load_shipped()
	return hub


## Steps from the first row of the station in use to its last, measuring
## the cards shown on each; adds each problem to `problems`. How many cards
## were measured.
static func _walk(stations: HubStations, hub: HubText, where: String, problems: Array[String]) -> int:
	if hub.flips_pages():  # The Workbench: the aim selects each node or tile (#1771).
		var on_bench: int = 0
		for id: String in Stations._bench_items(hub):
			if HubStationSelect.point_at(stations, id):
				on_bench += _measure(stations, where, problems)
		return on_bench
	hub.move(-1000)
	stations.redraw()
	var measured: int = _measure(stations, where, problems)
	for i: int in MOST_ROWS:
		var before: int = hub.selected_line()
		Stations._tap(stations, DevMenuModel.DOWN)
		if hub.selected_line() == before:
			break
		measured += _measure(stations, where, problems)
	return measured


static func _measure(stations: HubStations, where: String, problems: Array[String]) -> int:
	var template: Dictionary = HubStationTemplate.load_file()
	var measured: int = 0
	for found: Node in stations.screen(stations.in_use).find_children("*", "HubItemCardView", true, false):
		var card: HubItemCardView = found as HubItemCardView
		if not card.is_visible_in_tree():
			continue
		measured += 1
		var problem: String = HubListMeasure.card_text_problem(card, template)
		if problem != "" and not problems.has("%s: %s" % [where, problem]):
			problems.append("%s: %s" % [where, problem])
	return measured


## The slot rows of the Fitting Bay in use, as `selected()` gives them.
static func _slot_rows(stations: HubStations, hub: HubText) -> Array[Dictionary]:
	var slots: Array[Dictionary] = []
	hub.move(-1000)
	for i: int in MOST_ROWS:
		var row: Dictionary = hub.selected()
		if str(row.get("action", "")) == HubFitBay.ACTION_SLOT and not slots.has(row):
			slots.append(row)
		var before: int = hub.selected_line()
		Stations._tap(stations, DevMenuModel.DOWN)
		if hub.selected_line() == before:
			break
	return slots


## Walks every card-showing station of `hub`; problems first, then a line
## per station giving how many cards it measured.
static func _walk_all(hub: HubText) -> Array[String]:
	var problems: Array[String] = []
	var counts: Array[String] = []
	var stations: HubStations = Stations._open(hub)
	Stations._use(stations, HubCraftTree.STATION)
	counts.append("tree %d" % _walk(stations, hub, "Workbench", problems))
	Stations._press(stations, hub, HubLocker.switch_row(hub.model, HubLocker.TREE)["action"])
	counts.append("locker %d" % _walk(stations, hub, "Parts Locker", problems))
	Stations._use(stations, HubFitBay.STATION)
	var on_slots: int = _walk(stations, hub, "Fitting Bay", problems)
	var on_items: int = 0
	for slot: Dictionary in _slot_rows(stations, hub):
		Stations._press(stations, hub, slot)
		on_items += _walk(stations, hub, "Fitting Bay, %s" % slot.get("slot", ""), problems)
		Stations._tap(stations, DevMenuModel.LEFT)  # Back to the ship's slots.
	counts.append("slots %d" % on_slots)
	counts.append("items %d" % on_items)
	Stations._use(stations, HubBoard.CREW_STATION)
	counts.append("crew %d" % _walk(stations, hub, "Crew Quarters", problems))
	Stations._use(stations, HubBoard.LOG_STATION)
	counts.append("logbook %d" % _walk(stations, hub, "Logbook", problems))
	Stations._free(stations)
	return problems + counts


static func _verdict(walked: Array[String], must_show: Array[String]) -> String:
	for line: String in walked:
		if line.contains(": "):
			return line
	for want: String in must_show:
		for line: String in walked:
			if line.begins_with(want + " ") and line.ends_with(" 0"):
				return "no card was measured on %s (%s)" % [want, walked]
	return ""


func test_every_card_line_keeps_inside_the_card_box_with_everything_built() -> String:
	return _verdict(_walk_all(_full_hub()), ["tree", "locker", "items", "crew"])


func test_every_card_line_keeps_inside_the_card_box_on_a_new_profile() -> String:
	return _verdict(_walk_all(_bare_hub()), ["tree"])


## The measure names the item and the line, and catches a word hung from its
## box's right edge (a word hung from its middle, as before #1713, still fits
## the wide card of #1709).
func test_the_measure_names_a_line_past_the_card_box() -> String:
	var card: HubItemCardView = HubItemCardView.new(HubIcons.load_file(), HubScreenLook.load_file(), 1)
	var template: Dictionary = HubStationTemplate.load_file()
	card.show_card({"name": "Ribbed Frame", "numbers": ["Shield +10%"], "costs": [], "needs_text": "Slot: Hull",
		"have_text": "Fitted: none", "status": "Built"})
	var result: String = HubListMeasure.card_text_problem(card, template)
	if result != "":
		result = "a card that fits was refused: %s" % result
	var name_label: Label3D = card.get_node("Name") as Label3D
	name_label.position.x += HubStationTemplate.card_rect(template).size.x
	var moved: String = HubListMeasure.card_text_problem(card, template)
	if result == "" and not (moved.contains("Ribbed Frame") and moved.contains("reaches")):
		result = "a name hung from the box's right edge was not caught: \"%s\"" % moved
	card.free()
	return result


## The from row's captions (#1559) are wrapped words too: a card with
## sources keeps them inside the box, and the measure reaches them, so a
## caption moved a box across is caught by its words.
func test_a_card_with_sources_keeps_them_inside_the_card_box() -> String:
	var card: HubItemCardView = HubItemCardView.new(HubIcons.load_file(), HubScreenLook.load_file(), 1)
	var template: Dictionary = HubStationTemplate.load_file()
	var source: Callable = func(id: String, caption: String) -> Dictionary:
		return {"icon": {"group": "source", "id": id}, "caption": caption, "missing": false}
	card.show_card({"name": "Ribbed Frame", "numbers": ["Shield +10%"], "needs_text": "x", "have_text": "y",
		"status": "1 more Cell Salts", "costs": [
			{"icon": {"group": "component", "id": "cell_salts"}, "have": 2, "need": 3, "short": true,
				"sources": [source.call("glider", "Glider, lv 1+"), source.call("hauler", "Hauler, lv 1+")]},
			{"icon": {"group": "component", "id": "core_glass"}, "have": 0, "need": 1, "short": true,
				"sources": [{"icon": {}, "caption": "No source", "missing": true}]}]})
	var labels: Array[Label3D] = card.sources.labels()
	var result: String = ""
	if labels.is_empty():
		result = "the card shows no source line to measure"
	if result == "":
		result = HubListMeasure.card_text_problem(card, template)
		if result != "":
			result = "a card with sources that fits was refused: %s" % result
	if result == "":
		var last: Label3D = labels[labels.size() - 1]
		last.position.x += HubStationTemplate.card_rect(template).size.x
		var moved: String = HubListMeasure.card_text_problem(card, template)
		if not moved.contains("\"%s\" reaches" % last.text):
			result = "a source caption moved past the card box was not caught: \"%s\"" % moved
	card.free()
	return result


## Wrapping, not shrinking: a long line takes more lines at the card's font.
func test_a_long_line_wraps_at_the_card_font() -> String:
	var card: HubItemCardView = HubItemCardView.new(HubIcons.load_file(), HubScreenLook.load_file(), 1)
	var template: Dictionary = HubStationTemplate.load_file()
	card.show_card({"name": "A very long item name that cannot fit on one line of the card", "numbers": [],
		"costs": [], "needs_text": "x", "have_text": "y", "status": "Needs Ember Coil and Circuit Shards"})
	var name_label: Label3D = card.get_node("Name") as Label3D
	var result: String = HubListMeasure.card_text_problem(card, template)
	if result == "" and name_label.font_size != int(template["card_font_size"]):
		result = "the name was drawn at %d, not the card's %d" % [name_label.font_size, template["card_font_size"]]
	var one_line: float = HubCardWords.line_m(HubScreenLook.load_file(), name_label.font_size)
	var rows: Array[Dictionary] = card.rows()
	if result == "" and float(rows[0]["top"]) - float(rows[0]["bottom"]) < one_line * 1.5:
		result = "the long name did not wrap onto a second line"
	card.free()
	return result
