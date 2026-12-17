extends RefCounted

## The Workbench and the Fitting Bay on the one station template (#1649, part 2
## of playtest #1641, CRW-2, CRF-4, ARC-4): both build from the template's data
## (the same card box, letters and icon size), their cards' rows come in the
## template's order, the template's code has no branch for either station,
## and a card that costs nothing (the bay's) says its needs and have rows in words.

const Stations: GDScript = preload("res://tests/test_hub_stations.gd")
const TreeView: GDScript = preload("res://tests/test_hub_tree_view.gd")
const View: GDScript = preload("res://tests/test_hub_fitting_view.gd")
const TEMPLATE_FILES: Array[String] = ["res://xr/hub_station_template.gd", "res://xr/hub_item_card_view.gd",
	"res://xr/hub_card_words.gd", "res://xr/hub_station_list.gd", "res://xr/hub_list_measure.gd",
	"res://xr/hub_card_costs.gd", "res://xr/hub_card_panel.gd", "res://xr/hub_card_lay.gd"]


static func _kinds(card: HubItemCardView) -> Array[String]:
	var kinds: Array[String] = []
	for row: Dictionary in card.rows():
		kinds.append(row["kind"])
	return kinds


func test_the_workbench_and_the_bay_cards_stand_in_one_box_with_one_order() -> String:
	var bench: Array = TreeView._on_the_bench()
	var bay: Array = View._on_the_bay()
	var tree_card: HubItemCardView = (bench[1] as HubStations).tree_view(HubCraftTree.STATION).picture.card
	var bay_picture: HubFittingPicture = HubFittingPicture.of((bay[1] as HubStations).view(HubFitBay.STATION))
	var result: String = ""
	if bay_picture == null or not bay_picture.filled:
		result = "the bay's picture does not fill on its first slot"
	else:
		var fit_card: HubItemCardView = bay_picture.card
		var template: Dictionary = HubStationTemplate.load_file()
		var box: Rect2 = HubStationTemplate.card_rect(template).grow(0.0001)
		for card: HubItemCardView in [tree_card, fit_card]:
			if result != "":
				break
			if not card.visible or _kinds(card) != HubItemCardView.ROWS:
				result = "a card shows %s rows %s, not %s" % [card.visible, _kinds(card), HubItemCardView.ROWS]
			elif card.font_size() != int(template["card_font_size"]) or card.icon_m() != float(template["card_icon_m"]):
				result = "a card has letters %d and icons %.3f, not the template's" % [card.font_size(), card.icon_m()]
			for row: Dictionary in card.rows():
				if result == "" and (float(row["top"]) > box.end.y or float(row["bottom"]) < box.position.y):
					result = "the %s row of %s leaves the template's card box" % [row["kind"], card.words()]
		if result == "" and absf(tree_card.position.x - fit_card.position.x) > 0.0001:
			result = "the two cards stand %.4f and %.4f across the face" % [tree_card.position.x, fit_card.position.x]
	Stations._free(bench[1])
	Stations._free(bay[1])
	return result


func test_a_card_without_costs_says_its_needs_and_have_rows_in_words() -> String:
	var card: HubItemCardView = HubItemCardView.new(HubIcons.load_file(), HubScreenLook.load_file(), 1)
	card.show_card({"name": "Pulse Cannon", "numbers": ["Damage 30", "Rate 4"], "costs": [],
		"needs_text": "Slot: Primary 1", "have_text": "Fitted now: Pulse Cannon", "status": "", "can_craft": false})
	var result: String = ""
	var rows: Array[Dictionary] = card.rows()
	if _kinds(card) != HubItemCardView.ROWS:
		result = "the rows are %s" % [_kinds(card)]
	elif card.words() != ["Pulse Cannon", "Damage 30  Rate 4", "Slot: Primary 1", "Fitted now: Pulse Cannon"]:
		result = "the card reads %s" % [card.words()]
	elif not card.cost_icons.is_empty() or card.short_marks() != 0:
		result = "a card without costs draws %d need icons" % card.cost_icons.size()
	else:
		# does, needs and have each take room, top down; compare (nothing to compare) and status have none.
		var tall: Array = rows.filter(func(row: Dictionary) -> bool: return row["kind"] in ["does", "needs", "have"])
		for i: int in 3:
			var next: Dictionary = tall[i + 1] if i < 2 else rows[rows.size() - 1]
			if float(tall[i]["bottom"]) >= float(tall[i]["top"]) or float(next["top"]) > float(tall[i]["bottom"]) + 0.0001:
				result = "the %s row is %s, the next %s" % [tall[i]["kind"], tall[i], next]
				break
	if result == "":
		card.show_card({"name": "Primary 2", "numbers": [], "costs": [], "needs_text": "Slot: Primary 2",
			"have_text": "", "status": "", "can_craft": false})
		var have: Dictionary = card.rows()[HubItemCardView.ROWS.find("have")]
		if card.words() != ["Primary 2", "Slot: Primary 2"] or float(have["top"]) != float(have["bottom"]):
			result = "an empty slot's card reads %s with have row %s" % [card.words(), have]
	card.free()
	return result


## "Nothing new in the template's code for one station: differences are data."
func test_the_template_code_names_no_station() -> String:
	return _station_scan(_sources(TEMPLATE_FILES))


## #2534: the scan reads the files it is given, so a station name slipped into
## the card's lay file (split out by #2489) must fail it.
func test_the_station_scan_catches_a_station_named_in_the_lay_file() -> String:
	var sources: Dictionary = _sources(TEMPLATE_FILES)
	sources["res://xr/hub_card_lay.gd"] += "\nvar slipped: Variant = HubCraftTree\n"
	if not _station_scan(sources).contains("hub_card_lay.gd names HubCraft"):
		return "a lay file naming HubCraftTree passed the scan: \"%s\"" % _station_scan(sources)
	return ""


static func _sources(paths: Array[String]) -> Dictionary:
	var sources: Dictionary = {}
	for path: String in paths:
		sources[path] = FileAccess.get_file_as_string(path)
	return sources


static func _station_scan(sources: Dictionary) -> String:
	for path: String in sources:
		var code: PackedStringArray = PackedStringArray()
		for line: String in str(sources[path]).split("\n"):
			if not line.strip_edges().begins_with("#"):  # Comments may say which station came first.
				code.append(line)
		var source: String = "\n".join(code)
		for banned: String in ["HubFit", "HubCraft", "HubLocker", "\"fit\"", "\"craft\"", "Fitting", "Workbench ="]:
			if source.find(banned) >= 0:
				return "%s names %s" % [path, banned]
	return ""


## The bay's slots are picked by the aim (`HubFitBay.slot_at`) within the hub
## file's pick radius in the ship's own metres; on the filled picture that
## radius must still subtend the template's least target angle from the seat.
func test_every_slots_pick_target_meets_the_templates_least_angle() -> String:
	var opened: Array = View._on_the_bay()
	var hub: HubText = opened[0]
	var stations: HubStations = opened[1]
	stations.advance(HubStations.SETTLE_SECONDS)
	var view: HubFittingView = stations.view(HubFitBay.STATION)
	var check: GDScript = load("res://acceptance/checks/fitting_look_check.gd")
	var across: float = hub.model.config.fit_layout.pick_radius_m * 2.0
	var target: float = check.target_deg(view, stations.get_parent(), across)
	var wanted: float = HubStationTemplate.load_file()["min_target_deg"]
	var tiny: float = check.target_deg(view, stations.get_parent(), 0.001)
	Stations._free(stations)
	if target < wanted:
		return "a slot's pick target is %.2f° from the seat, the template asks %.2f°" % [target, wanted]
	if tiny >= wanted:
		return "a 1 mm target reads %.2f°, so the measure proves nothing" % tiny
	return ""
