extends RefCounted

## Playtest #1709 (gate #1304, CRW-2, CRF-3, CRF-4, ARC-3, ARC-4): the station
## template gives the picture the screen's whole width and moves the item
## card, with the confirm and back cues, onto an add-on panel under the screen;
## each row of costs says which number is needed and which is held, a short
## one how many more; and the tree's coloured bands carry their branch's name.

const Stations: GDScript = preload("res://tests/test_hub_stations.gd")
const TreeView: GDScript = preload("res://tests/test_hub_tree_view.gd")


static func _face() -> Vector2:
	var screen: HubStationScreen = HubStationScreen.new(HubPanelLook.load_file(), 1)
	var face: Vector2 = screen.face_size()
	screen.free()
	return face


func test_the_picture_spans_the_screens_width() -> String:
	var template: Dictionary = HubStationTemplate.load_file()
	var face: Vector2 = _face()
	var margin: float = HubStationScreen.MARGIN_M
	var picture: Vector2 = HubStationTemplate.picture_size(template, face)
	if float(template["picture_left_m"]) > -face.x * 0.5 + margin or float(template["picture_right_m"]) < face.x * 0.5 - margin:
		return "the picture spans %.3f..%.3f of a face %.3f wide; within %.3f of each edge was asked" % [
			template["picture_left_m"], template["picture_right_m"], face.x, margin]
	if absf(HubStationTemplate.picture_middle(template)) > 0.0001:
		return "the picture's middle stands %.4f off the face's" % HubStationTemplate.picture_middle(template)
	var hub: HubText = Stations._hub(Stations._rich_profile())
	var window: float = hub.model.config.craft_tree.window_m
	if absf(window - picture.x) > 0.0005:
		return "the tree's window is %.3f wide, the picture %.3f: the drawing would not fill it" % [window, picture.x]
	return ""


func test_the_card_and_cues_stand_on_a_panel_off_the_picture() -> String:
	var template: Dictionary = HubStationTemplate.load_file()
	var picture: Rect2 = HubStationTemplate.picture_rect(template)
	var card: Rect2 = HubStationTemplate.card_rect(template)
	var cues: Rect2 = HubStationTemplate.cue_rect(template)
	var panel: Rect2 = HubStationTemplate.panel_rect(template)
	if card.intersects(picture) or cues.intersects(picture) or panel.intersects(picture):
		return "the card %s, cues %s or panel %s lie over the picture %s" % [card, cues, panel, picture]
	if card.intersects(cues):
		return "the card %s and the cues %s overlap" % [card, cues]
	if not panel.encloses(card) or not panel.encloses(cues):
		return "the panel %s does not hold the card %s and cues %s" % [panel, card, cues]
	# The owner: "not over a third of the screen". The card is now wider than the old right third.
	if card.size.x < _face().x * 0.5:
		return "the card is %.3f wide, under half the face" % card.size.x
	return ""


## Whether station `id`'s panel shows: it and the cues it hangs on (the room
## is in no scene tree here, so `is_visible_in_tree` is not kept up to date).
static func _panel_shown(stations: HubStations, id: String) -> bool:
	var cues: HubStationCues = HubStationCues.of(stations.screen(id))
	var panel: HubCardPanel = HubCardPanel.of(cues)
	return panel != null and panel.visible and cues.visible and stations.screen(id).visible


func test_only_the_station_in_use_shows_its_panel() -> String:
	var stations: HubStations = Stations._open(Stations._hub(Stations._rich_profile()))
	var result: String = ""
	for id: String in stations.ids:
		Stations._use(stations, id)
		for other: String in stations.ids:
			var shown: bool = _panel_shown(stations, other)
			# The launch station's wall holds its own cards (#2753), the bay has no screen (#3089).
			if result == "" and shown != (other == stations.in_use and not other in [HubDoorPanel.STATION, HubFitBay.STATION]):
				result = "with %s in use, %s's panel shows: %s" % [stations.in_use, other, shown]
		if result == "" and stations.in_use != id:
			result = "the stick and A did not take %s into use" % id
	Stations._tap(stations, DevMenuModel.LEFT)
	for id: String in stations.ids:
		if result == "" and _panel_shown(stations, id):
			result = "%s's panel still shows with no station in use" % id
	Stations._free(stations)
	return result


func test_a_bad_panel_or_cost_word_is_refused_naming_its_key() -> String:
	var good: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(HubStationTemplate.DEFAULT_FILE))
	var cases: Dictionary = {
		"panel_margin_m": 0.03,  # Its top reaches the screen box.
		"short_text": "{have} short",  # Says nothing of how many more.
		"need_word": " ",
		"have_word": 4,
	}
	for key: String in cases:
		var bad: Dictionary = good.duplicate(true)
		bad[key] = cases[key]
		var parsed: Dictionary = HubStationTemplate.parse(JSON.stringify(bad))
		if not str(parsed.get("error", "")).contains(key):
			return "%s = %s gave %s" % [key, cases[key], parsed]
	return ""


## The rows' words are the template's (ARC-4), and the have row's columns are
## as wide as their words, so a long short line never runs into the next need.
func test_the_cost_words_come_from_the_template_and_keep_their_columns() -> String:
	var template: Dictionary = HubStationTemplate.load_file()
	template["need_word"] = "Required"
	template["have_word"] = "In hold"
	template["short_text"] = "{have} (+{more} to find)"
	var card: HubItemCardView = HubItemCardView.new(HubIcons.load_file(), HubScreenLook.load_file(), 1, template)
	card.show_card({"name": "Test Part", "numbers": [], "state": HubTreeView.LOCKED, "status": "", "can_craft": false,
		"costs": [{"icon": {"group": "component", "id": "cell_salts"}, "have": 1, "need": 3, "short": true},
			{"icon": {"group": "component", "id": "scrap_alloy"}, "have": 9, "need": 4, "short": false}]})
	var result: String = ""
	if card._cost_row.compact():
		result = "two costs did not fit the card's row with their long words: %s" % [card.words()]
	for word: String in ["Required", "In hold", "1 (+2 to find)", "9"]:
		if result == "" and not card.words().has(word):
			result = "the card's words %s lack \"%s\"" % [card.words(), word]
	var have: Label3D = card.get_node("Have0") as Label3D
	var right: float = have.position.x + card._width(have.text) * 0.5
	var next: HubIcon = card.cost_icons[1]
	if result == "" and right > next.position.x - next.size_m * 0.5:
		result = "the short line ends at %.4f, over the next need's icon at %.4f" % [right,
			next.position.x - next.size_m * 0.5]
	var word: Label3D = card.get_node("HaveWord") as Label3D
	if result == "" and word.position.x + card._width(word.text) * 0.5 > card.cost_icons[0].position.x - card.icon_m() * 0.5:
		result = "the have row's word runs into the first need's icon"
	if result == "":
		result = HubListMeasure.card_text_problem(card, template)
	card.free()
	return result


## Every branch of the tree carries its name on its band (the recordings on
## #1709: coloured columns with no legend), somewhere along the tree.
func test_every_branch_band_carries_its_name() -> String:
	var opened: Array = TreeView._on_the_bench()
	var hub: HubText = opened[0]
	var stations: HubStations = opened[1]
	var picture: HubTreePicture = stations.tree_view(HubCraftTree.STATION).picture
	var names: Dictionary = HubTreeLook.load_file()["legend_names"]
	var seen: Dictionary = {}
	var banded: Dictionary = {}
	var result: String = ""
	hub.move(-1000)
	for i: int in 60:
		var legend: Dictionary[String, Dictionary] = picture.legend()
		var rects: Array[Rect2] = []
		for band: Dictionary in hub.drawing().get("bands", []):
			var branch: String = band["branch"]
			banded[branch] = true
			if not legend.has(branch):
				continue
			seen[branch] = true
			var rect: Rect2 = legend[branch]["rect"]
			var span: Vector2 = Vector2(float(band["left"]), float(band["right"])) + Vector2.ONE * picture.offset_x
			if result == "" and legend[branch]["text"] != names[branch]:
				result = "the %s band reads \"%s\"" % [branch, legend[branch]["text"]]
			if result == "" and (rect.position.x < span.x - 0.0005 or rect.end.x > span.y + 0.0005):
				result = "the %s name %s leaves its band %s" % [branch, rect, span]
			for other: Rect2 in rects:
				if result == "" and other.intersects(rect):
					result = "two branch names overlap: %s and %s" % [other, rect]
			rects.append(rect)
		Stations._tap(stations, DevMenuModel.DOWN)
	for branch: String in banded:
		if result == "" and not seen.has(branch):
			result = "the %s band never carried its name" % branch
	if result == "" and banded.size() < 2:
		result = "the walk met %d branch bands; the test proves little" % banded.size()
	Stations._free(stations)
	return result


## Three short components cannot all say how many more on one row: the have
## row gives the amounts only, and every word stays in the card's box. (The
## shipped recipes need two components at most; the card has room for three.)
func test_a_crowded_cost_row_gives_amounts_only_and_keeps_to_the_card() -> String:
	var template: Dictionary = HubStationTemplate.load_file()
	var card: HubItemCardView = HubItemCardView.new(HubIcons.load_file(), HubScreenLook.load_file(), 1, template)
	var costs: Array = []
	for id: String in ["cell_salts", "scrap_alloy", "core_glass"]:
		costs.append({"icon": {"group": "component", "id": id}, "have": 1, "need": 13, "short": true})
	card.show_card({"name": "Test Part", "numbers": [], "state": HubTreeView.LOCKED, "status": "12 more Cell Salts",
		"can_craft": false, "costs": costs})
	var result: String = ""
	if not card._cost_row.compact():
		result = "three short lines were laid long: %s" % [card.words()]
	elif card.have_marks().any(func(mark: Dictionary) -> bool: return mark["text"] != "1" or not mark["ringed"]):
		result = "the compact have row reads %s" % [card.have_marks()]
	else:
		result = HubListMeasure.card_text_problem(card, template)
		var last: HubIcon = card.cost_icons.back()
		if result == "" and last.position.x + last.size_m * 0.5 > HubStationTemplate.card_rect(template).end.x:
			result = "the last need's icon ends at %.4f, past the card" % (last.position.x + last.size_m * 0.5)
	card.free()
	return result
