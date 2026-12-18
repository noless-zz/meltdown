extends RefCounted

## The selected item's card on the station template (#1647, playtest #1641,
## CRW-2, CRF-3, ARC-3, ARC-4, MP-2): four rows in the same order for every
## item (what it does, what it needs, what is held, whether it can be made
## now), short and enough told apart by a ring as well as colour, the card in
## one place whatever node is selected, its letters within #1359's limits from
## the seat, only the selected node described in words, and every word on a
## plate of the screen.

const Stations: GDScript = preload("res://tests/test_hub_stations.gd")
const TreeView: GDScript = preload("res://tests/test_hub_tree_view.gd")


## A Workbench with part of the bank spent, so some costs are short.
static func _thin_bench() -> Array:
	var profile: Profile = Profile.new()
	profile.bank({"scrap_alloy": 4, "cell_salts": 2, "circuit_shards": 1})
	var hub: HubText = Stations._hub(profile)
	hub.model.parts = HubPartInfo.load_shipped()
	var stations: HubStations = Stations._open(hub)
	Stations._use(stations, HubCraftTree.STATION)
	return [hub, stations]


## The first upgrade in the tree's order whose caption `keep` accepts; "".
static func _find(model: HubModel, keep: Callable) -> String:
	for id: String in HubCraftTree.order(model):
		if keep.call(HubTreeCaption.of(model, id)):
			return id
	return ""


func test_the_card_has_four_rows_in_order_for_craftable_short_and_crafted() -> String:
	var opened: Array = TreeView._on_the_bench()
	var hub: HubText = opened[0]
	var stations: HubStations = opened[1]
	var view: HubTreeView = stations.tree_view(HubCraftTree.STATION)
	var card: HubItemCardView = view.picture.card
	var model: HubModel = hub.model
	var craftable: String = _find(model, func(c: Dictionary) -> bool: return c["can_craft"] and not (c["costs"] as Array).is_empty())
	var crafted: String = _find(model, func(c: Dictionary) -> bool: return c["state"] == HubCraftTree.BUILT)
	var thin: Array = _thin_bench()
	var short: String = _find((thin[0] as HubText).model, func(c: Dictionary) -> bool:
		return (c["costs"] as Array).any(func(cost: Dictionary) -> bool: return cost["short"]))
	if craftable == "" or crafted == "" or short == "":
		Stations._free(thin[1])
		return _done(stations, "no craftable (%s), crafted (%s) or short (%s) upgrade found" % [craftable, crafted, short])
	var box: Rect2 = HubStationTemplate.card_rect(HubStationTemplate.load_file())
	var cases: Array = [[model, craftable, model.config.words.row("card_ready")],
		[model, crafted, model.config.words.row("built_header")],
		[(thin[0] as HubText).model, short, HubCraftRows.reason((thin[0] as HubText).model, short)]]
	var problem: String = ""
	for each: Array in cases:
		var caption: Dictionary = HubTreeCaption.of(each[0], each[1])
		card.show_card(caption)
		var rows: Array[Dictionary] = card.rows()
		var kinds: Array[String] = []
		for row: Dictionary in rows:
			kinds.append(row["kind"])
		if kinds != HubItemCardView.ROWS:
			problem = "%s's card rows are %s" % [each[1], kinds]
		elif card.words().is_empty() or card.words()[0] != str(caption["name"]):
			problem = "%s's card starts with %s" % [each[1], card.words()]
		elif card.status() != str(each[2]) or str(each[2]) == "":
			problem = "%s's status row reads \"%s\", not \"%s\"" % [each[1], card.status(), each[2]]
		for i: int in rows.size():
			var row: Dictionary = rows[i]
			if problem == "" and (float(row["top"]) > box.end.y + 0.0001 or float(row["bottom"]) < box.position.y - 0.0001):
				problem = "%s's %s row (%s) leaves the card box %s" % [each[1], row["kind"], row, box]
			if problem == "" and i > 0 and float(row["top"]) > float(rows[i - 1]["bottom"]) + 0.0001:
				problem = "%s's %s row is over the row before it" % [each[1], row["kind"]]
		var at: int = HubItemCardView.ROWS.find("needs")
		var needs: float = float(rows[at]["top"]) - float(rows[at]["bottom"]) if rows.size() > at else 0.0
		if problem == "" and ((caption["costs"] as Array).is_empty() != (needs == 0.0)):
			problem = "%s has %d costs and a needs row %.4f m tall" % [each[1], (caption["costs"] as Array).size(), needs]
		if problem != "":
			break
	Stations._free(thin[1])
	return _done(stations, problem)


func test_short_and_enough_are_told_apart_by_a_ring_and_colour() -> String:
	var opened: Array = TreeView._on_the_bench()
	var stations: HubStations = opened[1]
	var view: HubTreeView = stations.tree_view(HubCraftTree.STATION)
	var card: HubItemCardView = view.picture.card
	card.show_card({"name": "Test Part", "numbers": [], "state": HubCraftTree.LOCKED, "status": "1 more Cell Salts",
		"can_craft": false, "costs": [
			{"icon": {"group": "component", "id": "cell_salts"}, "have": 2, "need": 3, "short": true},
			{"icon": {"group": "component", "id": "scrap_alloy"}, "have": 9, "need": 4, "short": false}]})
	var marks: Array[Dictionary] = card.have_marks()
	if marks.size() != 2 or card.counts() != ["2/3", "9/4"]:
		return _done(stations, "the card shows %s for two costs" % [card.counts()])
	if not marks[0]["ringed"] or marks[1]["ringed"]:
		return _done(stations, "short ringed %s, enough ringed %s" % [marks[0]["ringed"], marks[1]["ringed"]])
	if marks[0]["color"] == marks[1]["color"] or marks[0]["color"] != view._screen["reason_color"]:
		return _done(stations, "short drawn %s, enough %s" % [marks[0]["color"], marks[1]["color"]])
	# #1709: each row says which number is which, and the short one how many more.
	for word: String in ["Need", "×3", "×4", "Have", "2, 1 more", "9"]:
		if not card.words().has(word):
			return _done(stations, "the card's words %s lack \"%s\"" % [card.words(), word])
	if card.words().find("Need") > card.words().find("×3") or card.words().find("Have") > card.words().find("9"):
		return _done(stations, "the row words do not lead their rows: %s" % [card.words()])
	if marks[0]["text"] != "2, 1 more" or marks[1]["text"] != "9":
		return _done(stations, "short says \"%s\", enough \"%s\"" % [marks[0]["text"], marks[1]["text"]])
	# What is held stands under what is needed: same left edge, a row lower.
	for i: int in 2:
		var icon: HubIcon = card.cost_icons[i]
		var have: Label3D = card.get_node("Have%d" % i) as Label3D
		var left: float = have.position.x - card._width(have.text) * 0.5
		if absf(left - (icon.position.x - icon.size_m * 0.5)) > 0.0005 or have.position.y >= icon.position.y:
			return _done(stations, "have %d stands at %s, its need's icon at %s" % [i, have.position, icon.position])
	return _done(stations, "")


func test_the_card_stands_in_one_place_on_every_node() -> String:
	var opened: Array = TreeView._on_the_bench()
	var hub: HubText = opened[0]
	var stations: HubStations = opened[1]
	var card: HubItemCardView = stations.tree_view(HubCraftTree.STATION).picture.card
	var top: float = HubStationTemplate.load_file()["card_top_m"]
	var name_x: float = NAN
	hub.move(-1000)
	for i: int in 40:
		Stations._tap(stations, DevMenuModel.DOWN)
		if not card.visible:
			continue
		var at: float = (card.get_node("Name") as Label3D).position.x
		if is_nan(name_x):
			name_x = at
		if not is_equal_approx(at, name_x) or not is_equal_approx(float(card.rows()[0]["top"]), top):
			return _done(stations, "on %s the card's name is at x %.4f, top %.4f; first at %.4f, top %.4f" % [
				stations.tree_view(HubCraftTree.STATION).selected_node, at, card.rows()[0]["top"], name_x, top])
	return _done(stations, "" if not is_nan(name_x) else "the card never showed")


func test_the_cards_letters_read_within_1359_from_the_seat() -> String:
	var opened: Array = _thin_bench()
	var stations: HubStations = opened[1]
	var view: HubTreeView = stations.tree_view(HubCraftTree.STATION)
	var screen: Dictionary = view._screen
	stations.advance(HubStations.SETTLE_SECONDS)
	var room: Node = stations.get_parent()
	for i: int in 10:
		Stations._tap(stations, DevMenuModel.DOWN)
		stations.advance(HubStations.SETTLE_SECONDS)
		var card: HubItemCardView = view.picture.card
		if card.line_m() > card.icon_m():
			return _done(stations, "a card line is %.4f m, over the %.4f m icon" % [card.line_m(), card.icon_m()])
		for size: Dictionary in HubScreenMeasure.label_sizes(card, room, screen["cap_height_ratio"],
				screen["vertical_fov_deg"], screen["eye_height_px"]):
			if float(size["deg"]) < float(screen["min_text_deg"]) or float(size["px"]) < float(screen["min_text_px"]):
				return _done(stations, "\"%s\" reads %.2f° and %.1f px" % [size["text"], size["deg"], size["px"]])
	return _done(stations, "")


func test_only_the_selected_node_is_described_in_words() -> String:
	var opened: Array = TreeView._on_the_bench()
	var hub: HubText = opened[0]
	var stations: HubStations = opened[1]
	Stations._tap(stations, DevMenuModel.DOWN)
	var view: HubTreeView = stations.tree_view(HubCraftTree.STATION)
	var card: HubItemCardView = view.picture.card
	var upgrade: UpgradeDef = hub.model.tree.get_upgrade(view.selected_node)
	var problem: String = ""
	if stations.texts() != [hub.lines()[0]]:
		problem = "the screen still shows rows of words: %s" % [stations.texts()]
	elif card.words().is_empty() or card.words()[0] != upgrade.display_name:
		problem = "the card reads %s, the selected node is %s" % [card.words(), upgrade.display_name]
	# Short of room the plain numbers go before the comparison, which carries them as its "after" (#1744).
	elif HubTreeCaption.of(hub.model, upgrade.id)["numbers"].size() > 0 and card.numbers_shown == 0 \
			and card.compared().is_empty():
		problem = "the card gives none of %s's numbers, alone or compared" % upgrade.display_name
	for found: Node in view.find_children("*", "Label3D", true, false):
		var label: Label3D = found as Label3D
		if problem == "" and HubScreenMeasure.shown_under(label, view) and label.text.strip_edges() != "" \
				and not card.is_ancestor_of(label) and not view.picture.legends.values().has(label):  # #1709's legend.
			problem = "\"%s\" is written on the tree outside the card" % label.text
	return _done(stations, problem)


func test_a_cost_reads_back_as_the_cost_rows_and_short_is_marked() -> String:
	var opened: Array = _thin_bench()
	var hub: HubText = opened[0]
	var stations: HubStations = opened[1]
	var view: HubTreeView = stations.tree_view(HubCraftTree.STATION)
	var card: HubItemCardView = view.picture.card
	var problem: String = "no node with a short cost was reached"
	for i: int in 40:
		Stations._tap(stations, DevMenuModel.DOWN)
		var words: Dictionary = HubTreeCaption.of(hub.model, view.selected_node)
		if words.is_empty() or (words["costs"] as Array).is_empty():
			continue
		var costs: Array = words["costs"]
		var short: int = costs.filter(func(cost: Dictionary) -> bool: return cost["short"]).size()
		if card.cost_icons.size() != costs.size():
			return _done(stations, "%s shows %d need icons for %d components" % [view.selected_node, card.cost_icons.size(), costs.size()])
		for j: int in costs.size():
			if (card.cost_icons[j].get_meta(&"icon", {}) as Dictionary) != costs[j]["icon"]:
				return _done(stations, "%s: cost %s is not drawn as its icon" % [view.selected_node, costs[j]])
		if card.short_marks() != short:
			return _done(stations, "%s is short of %d components and %d are ringed" % [view.selected_node, short, card.short_marks()])
		var compared: String = "\n".join(PackedStringArray(card.compared()))  # #1744's labels are no cost.
		for line: String in card.words():
			if line != compared and (line.begins_with("Cost") or line.contains(":")):
				return _done(stations, "the card still writes a sentence: %s" % line)
		var read_back: Array[String] = AcceptanceWorkbenchCosts.caption_lines(hub.model, card)
		if read_back != HubCraftRows.texts(HubCraftRows.cost_lines(hub.model, view.selected_node)):
			return _done(stations, "the need icons read back as %s" % [read_back])
		if short > 0:
			problem = ""
			break
	return _done(stations, problem)


func test_every_card_word_stands_on_a_plate_of_the_screen() -> String:
	var opened: Array = _thin_bench()
	var stations: HubStations = opened[1]
	var view: HubTreeView = stations.tree_view(HubCraftTree.STATION)
	var screen_color: Color = view._screen["screen_color"]
	for i: int in 12:
		Stations._tap(stations, DevMenuModel.DOWN)
		var card: HubItemCardView = view.picture.card
		for found: Node in card.find_children("*", "Label3D", false, false):
			var label: Label3D = found as Label3D
			if not label.visible:
				continue
			var plate: MeshInstance3D = label.get_node_or_null("Plate") as MeshInstance3D
			if plate == null or not plate.is_visible_in_tree() or plate.material_override == null \
					or (plate.material_override as StandardMaterial3D).albedo_color != screen_color:
				return _done(stations, "\"%s\" stands on no plate of the screen's colour" % label.text)
			var wide: float = minf(card._width(label.text), HubStationTemplate.card_rect(card._template).size.x)
			if plate.scale.x < wide or plate.scale.y < card.line_m():
				return _done(stations, "\"%s\"'s plate is %s, smaller than the word" % [label.text, plate.scale])
	return _done(stations, "")


## `hub_card_lay.gd` lays the card's rows since #2489, so it is scanned with the card (#2534).
const CARD_FILES: Array[String] = ["res://xr/hub_item_card_view.gd", "res://xr/hub_card_lay.gd"]


func test_the_card_writes_nothing_and_names_no_meta_class() -> String:
	return _card_scan(_sources(CARD_FILES))


func test_the_card_scan_catches_a_banned_word_in_the_lay_file() -> String:
	var sources: Dictionary = _sources(CARD_FILES)
	sources["res://xr/hub_card_lay.gd"] += "\nvar slipped: Variant = Profile\n"
	if not _card_scan(sources).contains("hub_card_lay.gd names Profile"):
		return "a lay file naming Profile passed the scan: \"%s\"" % _card_scan(sources)
	return ""


static func _sources(paths: Array[String]) -> Dictionary:
	var sources: Dictionary = {}
	for path: String in paths:
		sources[path] = FileAccess.get_file_as_string(path)
	return sources


static func _card_scan(sources: Dictionary) -> String:
	for path: String in sources:
		var source: String = sources[path]
		for banned: String in ["Profile", "Fitting.", "ComfortSettings", "Input.", "HubModel", "HubCraftTree", "HubText"]:
			if source.find(banned) >= 0:
				return "%s names %s" % [path.get_file(), banned]
	return ""


static func _done(stations: HubStations, problem: String) -> String:
	Stations._free(stations)
	return problem
