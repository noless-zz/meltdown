extends RefCounted

## What a Workbench row step's card and rows are worked out from (#2509, PRF-1,
## PRF-2, CRW-2): what a card gives up (`HubCardMeasure.fitted`) is what giving
## up line by line against `bottom` gives, the heights told from the letters'
## widths are the font's, few words are shaped for it, and the rows listed from
## the owners worked out once are the ones a full look at every row lists.

const Stations: GDScript = preload("res://tests/test_hub_stations.gd")
const GiveUp: GDScript = preload("res://tests/test_hub_card_give_up.gd")
const Keep: GDScript = preload("res://tests/test_hub_station_keep.gd")


## Every Workbench caption of a new and a rich profile, and a card in words.
static func _cards() -> Array[Dictionary]:
	var out: Array[Dictionary] = [GiveUp._card(), {"name": "Front gun", "numbers": [], "needs_text": "Slot: front gun",
		"have_text": "Fitted: Needle Gun, a long line of words that wraps across the card", "status": ""}]
	for hub: HubText in [Keep._hub(), Stations._hub(Stations._rich_profile())]:
		for id: String in HubCraftTree.order(hub.model):
			out.append(HubTreeCaption.of(hub.model, id))
	return out


## The shipped card box and one with room for about five lines.
static func _templates() -> Array[Dictionary]:
	var low: Dictionary = HubStationTemplate.load_file()
	low["card_bottom_m"] = float(low["card_top_m"]) - 0.1
	return [HubStationTemplate.load_file(), low]


func test_a_card_gives_up_what_measuring_every_line_gives_up() -> String:
	var screen: Dictionary = HubScreenLook.load_file()
	for template: Dictionary in _templates():
		var sources: HubCardSources = HubCardSources.new(HubIcons.load_file(), screen, 1, template)
		var floor_m: float = HubStationTemplate.card_rect(template).position.y - HubCardMeasure.SLACK_M
		var problem: String = ""
		for card: Dictionary in _cards():
			var want: Vector3i = Vector3i(mini((card["numbers"] as Array).size(), int(template["max_numbers"])),
				(card.get("compare", []) as Array).size(), int(template["most_sources"]))
			while HubCardMeasure.bottom(card, template, screen, sources, want) < floor_m:
				var next: Vector3i = HubCardMeasure.given_up(want, template["give_up"])
				if next == want:
					break
				want = next
			var got: Vector3i = HubCardMeasure.fitted(card, template, screen, sources)
			if got != want:
				problem = "%s shows %s, giving up line by line leaves %s" % [card["name"], got, want]
				break
		sources.free()
		if problem != "":
			return problem
	return ""


func test_every_card_lines_height_is_the_fonts() -> String:
	var screen: Dictionary = {"pixel_size": 0.001}
	var texts: Dictionary[String, bool] = {"": true, "One\nTwo\n": true, "One\n\nTwo": true, "Unbreakablewordlongerthantheline": true}
	for card: Dictionary in _cards():
		texts[str(card["name"])] = true
		texts[str(card["status"])] = true
		texts[HubCardMeasure.compare_text(card, 9)] = true
		texts["  ".join(PackedStringArray(card["numbers"]))] = true
	for size: int in [20, 27, 32]:
		for width: float in [0.12, 0.2, 0.3, 0.4, 0.508, 0.7]:
			var across: float = Vector2(width / 0.001, 0.0).x
			for text: String in texts:
				var font: float = 0.001 * maxf(ThemeDB.fallback_font.get_multiline_string_size(text,
					HORIZONTAL_ALIGNMENT_LEFT, across, size, -1, HubCardWords.WRAP_FLAGS).y, ThemeDB.fallback_font.get_height(size))
				var got: float = HubCardWords.height_of(text, width, screen, size)
				if not is_equal_approx(got, font):
					return "'%s' at size %d, %.3f wide, is %f tall, the font's %f" % [text.c_escape(), size, width, got, font]
				if HubCardWords.least_height_of(text, width, screen, size) > got + 0.00001:
					return "'%s' at size %d, %.3f wide, takes less than its least height" % [text.c_escape(), size, width]
	return ""


func test_fitting_the_cards_shapes_few_words() -> String:
	var template: Dictionary = HubStationTemplate.load_file()
	var screen: Dictionary = HubScreenLook.load_file()
	var sources: HubCardSources = HubCardSources.new(HubIcons.load_file(), screen, 1, template)
	var cards: Array[Dictionary] = _cards()
	HubCardWords._heights.clear()
	var before: int = HubCardWords.texts_shaped
	for card: Dictionary in cards:
		HubCardMeasure.fitted(card, template, screen, sources)
	var shaped: int = HubCardWords.texts_shaped - before
	sources.free()
	# Before #2509 each card shaped five to seven texts.
	return "" if shaped * 2 < cards.size() else "fitting %d cards shaped %d texts" % [cards.size(), shaped]


## The rows as `HubTextRows.listed` picked them before #2509: asking each row whose detail it is.
static func _picked(all: Array[Dictionary], row: int) -> Array[Dictionary]:
	var owner: String = ""
	var index: int = 0
	for entry: Dictionary in all:
		if entry["selectable"]:
			if index == row:
				owner = str(entry.get("owns", (entry["action"] as Dictionary).get("id", "")))
			index += 1
	return all.filter(func(entry: Dictionary) -> bool: return str(entry.get("detail_of", owner)) == owner)


func test_the_owners_worked_out_once_list_the_same_rows() -> String:
	var hub: HubText = Stations._hub(Stations._rich_profile())
	for station: String in HubStationPages.STATIONS:
		if HubOutside.is_outside(station):
			continue
		var all: Array[Dictionary] = hub.keep.rows(hub.model, station, "", false)
		var owners: HubRowOwners = hub.keep.owners_of(all)
		if not is_same(owners, hub.keep.owners_of(all)):
			return "%s's owners were worked out twice for the same rows" % station
		for row: int in range(-1, HubTextRows.selectable(all).size() + 1):
			if owners.listed(row) != _picked(all, row):
				return "%s lists other rows with row %d selected" % [station, row]
	return ""


func test_the_layouts_branch_reach_gives_the_bands_of_its_nodes() -> String:
	var hub: HubText = Stations._hub(Stations._rich_profile())
	var half: float = hub.model.config.craft_tree.window_m * 0.5
	for id: String in HubCraftTree.order(hub.model):
		hub.station = HubCraftTree.STATION
		var rows: Array[Dictionary] = hub.keep.rows(hub.model, HubCraftTree.STATION, "", false)
		var drawn: Dictionary = HubCraftTree.drawing(hub.model, rows, 0, id)
		if drawn["bands"] != HubTreeCaption.bands(hub.model, HubCraftTree.on_face(hub.model, id), half):
			return "with the window on %s the bands differ from the nodes'" % id
	return ""
