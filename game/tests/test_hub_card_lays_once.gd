extends RefCounted

## A Workbench step's card and drawing (#2405, PRF-2, CRW-2, ARC-3): a card
## the screen shows already is not laid again and sets no `Label3D` text; a
## new card is laid once, what it gives up measured first
## (`HubCardMeasure`), and lands where laying it line by line landed. The hub
## text keeps the tree's drawing and its node captions until the tree or the
## selection changes, and what it keeps matches a drawing made afresh.

const Stations: GDScript = preload("res://tests/test_hub_stations.gd")
const GiveUp: GDScript = preload("res://tests/test_hub_card_give_up.gd")


static func _view(template: Dictionary) -> HubItemCardView:
	return HubItemCardView.new(HubIcons.load_file(), HubScreenLook.load_file(), 1, template)


static func _short_box() -> Dictionary:
	var template: Dictionary = HubStationTemplate.load_file()
	template["card_bottom_m"] = float(template["card_top_m"]) - 0.1  # Room for about five lines.
	return template


## The cards the measure is held to: a tree caption, a fit card's words, one with nothing short.
static func _cards() -> Array[Dictionary]:
	var plain: Dictionary = GiveUp._card()
	plain["costs"] = [{"icon": {"group": "component", "id": "scrap_alloy"}, "have": 5, "need": 3, "short": false,
		"sources": []}]
	return [GiveUp._card(), plain, {"name": "Front gun", "numbers": [], "needs_text": "Slot: front gun",
		"have_text": "Fitted: Needle Gun, a long line of words that wraps across the card", "status": ""}]


static func _bottom(card: HubItemCardView) -> float:
	var rows: Array[Dictionary] = card.rows()
	return float(rows[-1]["bottom"]) if not rows.is_empty() else 0.0


func test_the_measure_ends_where_the_lay_ends() -> String:
	for template: Dictionary in [HubStationTemplate.load_file(), _short_box()]:
		for shown: Dictionary in _cards():
			var card: HubItemCardView = _view(template)
			card.show_card(shown)
			var measured: float = card.measure(shown)
			var laid: float = _bottom(card)
			card.free()
			if absf(measured - laid) > 0.00001:
				return "%s measures to %.5f but lays to %.5f" % [shown["name"], measured, laid]
	return ""


func test_a_card_that_gives_up_lines_is_laid_once_and_fits() -> String:
	var template: Dictionary = _short_box()
	var card: HubItemCardView = _view(template)
	card.show_card(GiveUp._card())
	var problem: String = ""
	var floor_m: float = HubStationTemplate.card_rect(template).position.y
	if card.lays != 1:
		problem = "the card was laid %d times" % card.lays
	elif card.sources_shown >= int(template["most_sources"]) and card.compare_shown == 2 and card.numbers_shown == 2:
		problem = "the short box gave up nothing"
	elif _bottom(card) < floor_m - 0.0001 and (card.sources_shown > 1 or card.numbers_shown > 0 or card.compare_shown > 0):
		problem = "the card ends at %.4f under the floor %.4f with lines left to give" % [_bottom(card), floor_m]
	card.free()
	return problem


func test_the_same_card_again_is_not_laid_and_sets_no_text() -> String:
	var card: HubItemCardView = _view(_short_box())
	card.show_card(GiveUp._card())
	var lays: int = card.lays
	var texts: int = HubCardWords.texts_set
	card.show_card(GiveUp._card().duplicate(true))  # Equal, not the same dictionary.
	var problem: String = ""
	if card.lays != lays or HubCardWords.texts_set != texts:
		problem = "an unchanged card was laid %d more times and set %d texts" % [card.lays - lays,
			HubCardWords.texts_set - texts]
	card.free()
	return problem


func test_a_changed_amount_sets_only_the_words_that_changed() -> String:
	var card: HubItemCardView = _view(HubStationTemplate.load_file())
	var shown: Dictionary = GiveUp._card()
	card.show_card(shown)
	var texts: int = HubCardWords.texts_set
	var changed: Dictionary = shown.duplicate(true)
	changed["costs"][0]["have"] = 1
	card.show_card(changed)
	var set_now: int = HubCardWords.texts_set - texts
	var problem: String = ""
	if card.lays != 2:
		problem = "a changed card was laid %d times in all" % card.lays
	elif set_now < 1 or set_now > 2:
		problem = "one held amount changing set %d texts" % set_now
	elif not card.have_marks()[0]["text"].begins_with("1"):
		problem = "the have row says %s" % card.have_marks()[0]["text"]
	card.free()
	return problem


static func _open_bench(profile: Profile) -> Array:
	var hub: HubText = Stations._hub(profile)
	var stations: HubStations = Stations._open(hub)
	Stations._use(stations, HubCraftTree.STATION)
	return [hub, stations]


static func _fresh(hub: HubText) -> Dictionary:
	return HubCraftTree.drawing(hub.model, hub.rows(), hub.selected_line() - 1, hub.window_on)


func test_a_workbench_step_lays_the_card_at_most_once() -> String:
	var opened: Array = _open_bench(Stations._rich_profile())
	var stations: HubStations = opened[1]
	var view: HubTreeView = stations._views.get(HubCraftTree.STATION) as HubTreeView
	var problem: String = "the Workbench drew no tree" if view == null or not view.picture.visible else ""
	for i: int in 12:
		if problem != "":
			break
		var lays: int = view.picture.card.lays
		Stations._tap(stations, DevMenuModel.DOWN if i < 8 else DevMenuModel.UP)
		if view.picture.card.lays - lays > 1:
			problem = "step %d laid the card %d times" % [i, view.picture.card.lays - lays]
	Stations._free(stations)
	return problem


func test_the_drawing_is_kept_until_the_selection_changes_and_matches_a_fresh_one() -> String:
	var opened: Array = _open_bench(Stations._rich_profile())
	var hub: HubText = opened[0]
	var problem: String = ""
	var first: Dictionary = hub.drawing()
	var made: int = hub.keep.drawings_made
	if not is_same(hub.drawing(), first) or hub.keep.drawings_made != made:
		problem = "asking again with nothing changed drew the tree again"
	elif first != _fresh(hub):
		problem = "the kept drawing differs from a fresh one"
	if problem == "":  # A step draws once, or only reselects the kept drawing when the window held (#2509).
		var reselected: int = hub.keep.reselects
		hub.move(1)
		if hub.drawing() != _fresh(hub) or hub.keep.drawings_made + hub.keep.reselects != made + reselected + 1:
			problem = "a step's drawing differs from a fresh one, or was not drawn once"
	Stations._free(opened[1])
	return problem


func test_a_caption_is_reused_until_the_tree_changes() -> String:
	var opened: Array = _open_bench(Stations._rich_profile())
	var hub: HubText = opened[0]
	var stations: HubStations = opened[1]
	var problem: String = ""
	var caption: Dictionary = hub.drawing()["caption"]
	hub.move(1)
	hub.drawing()
	hub.move(-1)
	if not is_same(hub.drawing()["caption"], caption):
		problem = "stepping back worked the caption out again"
	if problem == "":
		for i: int in 40:
			var at: Dictionary = hub.selected()
			if str(at.get("action", "")) == HubText.ACTION_CRAFT and HubCraftTree.state(hub.model, str(at["id"])) == HubCraftTree.READY:
				break
			hub.move(1)
		hub.drawing()
		var made: int = hub.keep.drawings_made
		if hub.press() != "":
			problem = "the build of %s was refused" % [hub.selected()]
		elif hub.drawing() != _fresh(hub) or hub.keep.drawings_made != made + 1:
			problem = "after a build the drawing differs from a fresh one, or was not drawn afresh"
	Stations._free(stations)
	return problem


func test_the_rows_listed_are_kept_while_the_selection_holds() -> String:
	var opened: Array = _open_bench(Stations._rich_profile())
	var hub: HubText = opened[0]
	var problem: String = ""
	if not is_same(hub.rows(), hub.rows()):
		problem = "the rows were listed again with nothing changed"
	hub.move(2)
	var kept: Array[Dictionary] = hub.rows()
	hub.keep._listed = [null, -1, null]  # Listed afresh.
	if problem == "" and kept != hub.rows():
		problem = "the kept rows differ from rows listed afresh"
	Stations._free(opened[1])
	return problem
