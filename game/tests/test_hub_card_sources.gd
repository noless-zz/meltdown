extends RefCounted

## The card's from row (#1559, CRF-1, CRF-3, CRF-7, CRW-2, ARC-3): under what
## is held, each short component's sources as their icons and captions, at most
## the template's `most_sources` each; "No source" in the refusal colour with
## no icon; nothing for a component held in full; the row in its place among
## the card's rows and inside the box; a crowded card gives up sources before
## numbers; the source letters held to #1359's limits; the view only draws.

const Stations: GDScript = preload("res://tests/test_hub_stations.gd")
const TreeView: GDScript = preload("res://tests/test_hub_tree_view.gd")


static func _source(id: String, caption: String) -> Dictionary:
	return {"icon": {"group": "source", "id": id}, "caption": caption, "missing": false}


static func _card(status: String = "1 more Cell Salts") -> Dictionary:
	return {"name": "Test Part", "numbers": ["Damage 12", "4 shots/s"], "state": HubTreeView.LOCKED,
		"status": status, "can_craft": false, "costs": [
			{"icon": {"group": "component", "id": "cell_salts"}, "have": 2, "need": 3, "short": true,
				"sources": [_source("glider", "Glider, lv 1+"), _source("hauler", "Hauler, lv 1+"),
					_source("warden", "Warden, lv 2+")]},
			{"icon": {"group": "component", "id": "scrap_alloy"}, "have": 9, "need": 4, "short": false,
				"sources": []},
			{"icon": {"group": "component", "id": "core_glass"}, "have": 0, "need": 1, "short": true,
				"sources": [{"icon": {}, "caption": "No source", "missing": true}]}]}


static func _row(card: HubItemCardView, kind: String) -> Dictionary:
	for row: Dictionary in card.rows():
		if row["kind"] == kind:
			return row
	return {}


func test_each_short_component_shows_its_sources_under_what_is_held() -> String:
	var opened: Array = TreeView._on_the_bench()
	var stations: HubStations = opened[1]
	var view: HubTreeView = stations.tree_view(HubCraftTree.STATION)
	var card: HubItemCardView = view.picture.card
	card.show_card(_card())
	var each: int = card.sources_shown
	var shown: Array[Dictionary] = card.sources.shown()
	var captions: Array = shown.map(func(line: Dictionary) -> String: return line["caption"])
	var want: Array = ["Glider, lv 1+", "Hauler, lv 1+", "Warden, lv 2+"].slice(0, each) + ["No source"]
	if captions != want:
		return _done(stations, "the from row reads %s, expected %s" % [captions, want])
	var kinds: Array[String] = []
	for row: Dictionary in card.rows():
		kinds.append(row["kind"])
	if kinds != HubItemCardView.ROWS:
		return _done(stations, "the card's rows are %s" % [kinds])
	var from: Dictionary = _row(card, "from")
	var have: Dictionary = _row(card, "have")
	if float(from["top"]) > float(have["bottom"]) + 0.0001 or float(from["top"]) - float(from["bottom"]) <= 0.0:
		return _done(stations, "the from row %s does not stand under the have row %s" % [from, have])
	var box: Rect2 = HubStationTemplate.card_rect(card._template).grow(0.0001)
	for label: Label3D in card.sources.labels():
		var plate: Node3D = label.get_node("Plate") as Node3D
		# A wrapped caption hangs from its left edge with its plate under it
		# (#1713), so the plate's middle, not the label's origin, is the line's.
		var middle: float = label.position.x + plate.position.x
		var left: float = middle - plate.scale.x * 0.5
		var right: float = middle + plate.scale.x * 0.5
		if left < box.position.x - HubCardWords.PLATE_PAD_M or right > box.end.x + HubCardWords.PLATE_PAD_M \
				or label.position.y > float(from["top"]) + 0.0001 or label.position.y < float(from["bottom"]):
			return _done(stations, "\"%s\" stands outside the from row in the card box" % label.text)
	return _done(stations, "")


func test_sources_are_drawn_as_their_icons_and_no_source_as_a_warning() -> String:
	var opened: Array = TreeView._on_the_bench()
	var stations: HubStations = opened[1]
	var view: HubTreeView = stations.tree_view(HubCraftTree.STATION)
	var card: HubItemCardView = view.picture.card
	card.show_card(_card())
	var drawn: Array = []
	for found: Node in card.sources.get_children():
		if found is HubIcon and (found as HubIcon).visible:
			drawn.append(((found as HubIcon).get_meta(&"icon", {}) as Dictionary)["id"])
	drawn.sort()
	var want: Array = ["glider", "hauler", "warden"].slice(0, card.sources_shown)
	if drawn != want:
		return _done(stations, "the from row draws icons %s, expected %s" % [drawn, want])
	var labels: Array[Label3D] = card.sources.labels()
	var last: Label3D = labels[labels.size() - 1]
	if last.text != "No source" or last.modulate != view._screen["reason_color"]:
		return _done(stations, "the last line reads \"%s\" in %s" % [last.text, last.modulate])
	if labels[0].modulate != view._screen["text_color"]:
		return _done(stations, "a source caption is drawn in %s" % labels[0].modulate)
	return _done(stations, "")


func test_nothing_short_leaves_the_from_row_empty() -> String:
	var opened: Array = TreeView._on_the_bench()
	var stations: HubStations = opened[1]
	var card: HubItemCardView = stations.tree_view(HubCraftTree.STATION).picture.card
	var full: Dictionary = _card()
	for cost: Dictionary in full["costs"]:
		cost["short"] = false
	card.show_card(full)
	var from: Dictionary = _row(card, "from")
	if not card.sources.shown().is_empty() or float(from["top"]) != float(from["bottom"]):
		return _done(stations, "with nothing short the from row shows %s" % [card.sources.shown()])
	card.show_card({})
	if not card.sources.shown().is_empty():
		return _done(stations, "an empty card still shows %s" % [card.sources.shown()])
	return _done(stations, "")


func test_a_crowded_card_gives_up_sources_before_numbers() -> String:
	var opened: Array = TreeView._on_the_bench()
	var stations: HubStations = opened[1]
	var card: HubItemCardView = stations.tree_view(HubCraftTree.STATION).picture.card
	var box: Rect2 = HubStationTemplate.card_rect(card._template).grow(0.0001)
	var most: int = int(card._template["most_sources"])
	var problem: String = ""
	var crowded: bool = false
	var roomy: Dictionary = _card()
	(roomy["costs"] as Array).pop_back()  # One short component only.
	roomy["numbers"] = []
	for each: Dictionary in [roomy, _card(), _card("longer status words that wrap"), _card("a much longer status that " +
			"wraps over several lines of the card")]:
		card.show_card(each)
		var settled: bool = card.numbers_shown > 0 or card.sources_shown > 1
		for row: Dictionary in card.rows():
			if problem == "" and settled and (float(row["top"]) > box.end.y or float(row["bottom"]) < box.position.y):
				problem = "with status \"%s\" the %s row leaves the card box" % [each["status"], row["kind"]]
		if problem == "" and card.numbers_shown < (each["numbers"] as Array).size() and card.sources_shown > 1:
			problem = "the card gave up numbers (%d shown) before sources (%d each)" % [card.numbers_shown,
				card.sources_shown]
		crowded = crowded or card.sources_shown < most
	if problem == "" and card.sources_shown != 1:
		problem = "the longest status still leaves %d sources each" % card.sources_shown
	card.show_card(roomy)
	if problem == "" and card.sources.shown().size() != mini(most, 3):
		problem = "one short component with room shows %d of its 3 sources, the template allows %d" % [
			card.sources.shown().size(), most]
	if problem == "" and not crowded:
		problem = "no card was crowded; the test proves nothing"
	return _done(stations, problem)


func test_the_template_must_size_the_from_row() -> String:
	# Its letters and icon against #1359 from the seat are `test_hub_station_template`'s.
	var template: Dictionary = HubStationTemplate.load_file()
	for key: String in ["source_font_size", "source_icon_m", "most_sources"]:
		var without: Dictionary = template.duplicate()
		without.erase(key)
		if not str(HubStationTemplate.parse(JSON.stringify(without)).get("error", "")).contains(key):
			return "a template without \"%s\" is read" % key
	return ""


func test_the_sources_view_writes_nothing_and_names_no_meta_class() -> String:
	var source: String = FileAccess.get_file_as_string("res://xr/hub_card_sources.gd")
	for banned: String in ["Profile", "Fitting.", "ComfortSettings", "Input.", "HubModel", "HubCraftTree", "HubText",
			"ComponentSources."]:
		if source.find(banned) >= 0:
			return "the sources view names %s" % banned
	if source.split("\n").size() > 300:
		return "the sources view is over 300 lines"
	return ""


static func _done(stations: HubStations, problem: String) -> String:
	Stations._free(stations)
	return problem


func test_the_acceptance_part_fails_a_short_card_with_no_source() -> String:
	var opened: Array = TreeView._on_the_bench()
	var stations: HubStations = opened[1]
	var card: HubItemCardView = stations.tree_view(HubCraftTree.STATION).picture.card
	var measured: Dictionary = {}
	card.show_card(_card())
	var with_sources: String = AcceptanceWorkbenchSources._short_problem(card, "test_part", measured)
	var gap: Dictionary = _card()
	(gap["costs"] as Array).pop_front()
	card.show_card(gap)
	var without: String = AcceptanceWorkbenchSources._short_problem(card, "test_part", {})
	if with_sources != "" or without == "" or (measured.get("sources", []) as Array).is_empty():
		return _done(stations, "the check said \"%s\" with sources (measured %s) and \"%s\" with none" % [
			with_sources, measured, without])
	return _done(stations, "")
