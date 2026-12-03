extends RefCounted

## The home base's station template (#1647, playtest #1641, CRW-2, CRF-3,
## ARC-4): the shipped file loads; a missing or wrong size is refused with its
## key named; the card's letters and icons are held to #1359's measured limits
## at the distance the station in use stands from the seat; and everything
## selectable on the Workbench's picture is at least the template's least
## angle from the seat, so the aim ray finds it.

const Stations: GDScript = preload("res://tests/test_hub_stations.gd")
const TreeView: GDScript = preload("res://tests/test_hub_tree_view.gd")


func test_the_shipped_template_loads() -> String:
	var parsed: Dictionary = HubStationTemplate.parse(FileAccess.get_file_as_string(HubStationTemplate.DEFAULT_FILE))
	if parsed.has("error"):
		return "the shipped template was refused: %s" % parsed["error"]
	if parsed.keys().size() != HubStationTemplate.fallback().keys().size():
		return "the shipped template has %s, the built-in one %s" % [parsed.keys(), HubStationTemplate.fallback().keys()]
	return ""


func test_a_bad_template_is_refused_naming_its_key() -> String:
	var good: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(HubStationTemplate.DEFAULT_FILE))
	var cases: Dictionary = {
		"card_font_size": 31.5,
		"card_icon_m": "big",
		"min_target_deg": 0.1,
		"number_join": 3,
		"max_numbers": true,
		"card_top_m": 0.0,  # Over the picture, which has the whole screen since #1709.
		"panel_margin_m": 0.03,
		"picture_right_m": -0.17,
		"card_bottom_m": 0.06,
		"card_right_m": -0.15,
	}
	for key: String in cases:
		var bad: Dictionary = good.duplicate(true)
		bad[key] = cases[key]
		var parsed: Dictionary = HubStationTemplate.parse(JSON.stringify(bad))
		if not parsed.has("error") or not str(parsed["error"]).contains(key):
			return "%s = %s gave %s" % [key, cases[key], parsed]
	for key: String in good:
		var missing: Dictionary = good.duplicate(true)
		missing.erase(key)
		if not str(HubStationTemplate.parse(JSON.stringify(missing)).get("error", "")).contains(key):
			return "a template without %s was accepted" % key
	var extra: Dictionary = good.duplicate(true)
	extra["glow"] = 1
	if not str(HubStationTemplate.parse(JSON.stringify(extra)).get("error", "")).contains("glow"):
		return "an unknown key was accepted"
	if HubStationTemplate.load_file("res://no_such_template.json") != HubStationTemplate.fallback():
		return "a missing file did not give the built-in template"
	return ""


func test_sizes_under_the_measured_limits_are_refused_naming_the_key() -> String:
	var opened: Array = TreeView._on_the_bench()
	var stations: HubStations = opened[1]
	stations.advance(HubStations.SETTLE_SECONDS)
	var card: HubItemCardView = stations.tree_view(HubCraftTree.STATION).picture.card
	var at: Transform3D = HubScreenMeasure.in_space_of(card, stations.get_parent())
	var distance: float = at.origin.length()
	var scale: float = at.basis.get_scale().y
	var screen: Dictionary = HubScreenLook.load_file()
	var shipped: Dictionary = HubStationTemplate.load_file()
	var problem: String = HubStationTemplate.problem(shipped, screen, distance, scale)
	if problem != "":
		return _done(stations, "the shipped template at %.3f m, %.2f×: %s" % [distance, scale, problem])
	var small_text: Dictionary = shipped.duplicate()
	small_text["card_font_size"] = 16.0
	var small_icon: Dictionary = shipped.duplicate()
	small_icon["card_icon_m"] = 0.01
	var small_source: Dictionary = shipped.duplicate()  # #1559: the from row's captions.
	small_source["source_font_size"] = 16.0
	var small_source_icon: Dictionary = shipped.duplicate()
	small_source_icon["source_icon_m"] = 0.006
	for each: Array in [[small_text, "card_font_size"], [small_icon, "card_icon_m"], [small_source, "source_font_size"],
			[small_source_icon, "source_icon_m"]]:
		problem = HubStationTemplate.problem(each[0], screen, distance, scale)
		if not problem.contains(each[1]):
			return _done(stations, "a small %s at %.3f m gave \"%s\"" % [each[1], distance, problem])
	return _done(stations, "")


func test_every_node_is_a_target_of_the_least_angle_from_the_seat() -> String:
	var opened: Array = TreeView._on_the_bench()
	var hub: HubText = opened[0]
	var stations: HubStations = opened[1]
	var view: HubTreeView = stations.tree_view(HubCraftTree.STATION)
	var room: Node = stations.get_parent()
	var least_deg: float = HubStationTemplate.load_file()["min_target_deg"]
	var across: float = hub.model.config.craft_tree.pick_radius_m * 2.0
	var seen: Dictionary = {}
	stations.advance(HubStations.SETTLE_SECONDS)
	for i: int in 12:  # Every page of the Workbench, the stick flipping them (#1771).
		if i > 0:
			Stations._tap(stations, DevMenuModel.RIGHT)
			stations.advance(HubStations.SETTLE_SECONDS)
		for id: String in view.nodes:
			var at: Transform3D = HubScreenMeasure.in_space_of(view.nodes[id], room)
			var deg: float = HubScreenMeasure.angle_deg(across * at.basis.get_scale().y, at.origin.length())
			if deg < least_deg:
				return _done(stations, "node %s is a %.2f° target from the seat, the template asks %.2f°" % [id, deg, least_deg])
			seen[id] = true
	if seen.size() != hub.model.tree.upgrades.size():
		return _done(stations, "the stick's pages showed %d of %d nodes" % [seen.size(), hub.model.tree.upgrades.size()])
	return _done(stations, "")


static func _done(stations: HubStations, problem: String) -> String:
	Stations._free(stations)
	return problem
