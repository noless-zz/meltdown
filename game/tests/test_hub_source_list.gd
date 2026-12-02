extends RefCounted

## Where a short component comes from, as the Workbench's card is told it
## (#1559, CRF-1, CRF-3, CRF-7, ARC-4): `HubSourceList.of` words the sources
## `ComponentSources` (#1540) reads from the data, shallowest first, each as its
## robot's or the reactor's icon and "Name, lv N+"; a kind no source gives is
## one "No source" line; the caption gives sources to short costs only, from
## the model's sources; and every source the shipped data names has an icon.

const Sources: GDScript = preload("res://tests/test_component_sources.gd")
const Caption: GDScript = preload("res://tests/test_hub_tree_caption.gd")


static func _words() -> HubWords:
	return HubConfig.load_shipped().words


static func _sources(first_levels: Dictionary[String, int]) -> ComponentSources:
	var robots: Array[RobotDef] = [RobotDef.parse_json(Sources.WARDEN), RobotDef.parse_json(Sources.HAULER)]
	return ComponentSources.build(robots, first_levels, ComponentPickup.parse_json(Sources.GRANT).reactor_grant)


func test_robot_sources_are_their_icon_and_name_from_their_first_level() -> String:
	var words: HubWords = _words()
	var listed: Array[Dictionary] = HubSourceList.of(_sources({"hauler": 1, "warden": 2}), words, "circuit_shards")
	var want: Array[Dictionary] = [
		{"icon": {"group": "source", "id": "hauler"}, "caption": words.row("card_source", {"name": "Hauler", "level": 1}),
			"missing": false},
		{"icon": {"group": "source", "id": "warden"}, "caption": words.row("card_source", {"name": "Warden", "level": 2}),
			"missing": false}]
	if listed != want:
		return "circuit_shards lists %s, expected %s" % [listed, want]
	if not str(listed[0]["caption"]).contains("Hauler") or not str(listed[0]["caption"]).contains("1"):
		return "the caption \"%s\" names neither the robot nor its level" % listed[0]["caption"]
	return ""


func test_a_deeper_robot_lists_after_a_shallower_one() -> String:
	var listed: Array[Dictionary] = HubSourceList.of(_sources({"hauler": 3, "warden": 2}), _words(), "circuit_shards")
	if listed.size() != 2 or listed[0]["icon"]["id"] != "warden" or listed[1]["icon"]["id"] != "hauler":
		return "the order is %s" % [listed.map(func(each: Dictionary) -> String: return each["icon"]["id"])]
	return ""


func test_the_reactor_is_its_own_icon_and_word() -> String:
	var words: HubWords = _words()
	var listed: Array[Dictionary] = HubSourceList.of(_sources({"hauler": 1}), words, "core_glass")
	var want: Dictionary = {"icon": {"group": "source", "id": HubSourceList.REACTOR_ICON},
		"caption": words.row("card_source", {"name": words.row("card_reactor"), "level": 2}), "missing": false}
	if listed != [want]:
		return "core_glass lists %s, expected %s" % [listed, [want]]
	if words.row("card_reactor") == "":
		return "the hub file has no word for the reactor"
	return ""


func test_a_kind_with_no_source_says_so_once() -> String:
	var words: HubWords = _words()
	var listed: Array[Dictionary] = HubSourceList.of(_sources({"warden": 2}), words, "scrap_alloy")
	if listed != [{"icon": {}, "caption": words.row("card_no_source"), "missing": true}]:
		return "scrap_alloy, which no placed robot drops, lists %s" % [listed]
	if words.row("card_no_source") == "":
		return "the hub file has no words for no source"
	return ""


func test_a_robot_file_without_a_name_is_called_by_its_id() -> String:
	var source: ComponentSource = ComponentSource.new()
	source.robot_id = "crawler"
	if HubSourceList.name(source, _words()) != "crawler":
		return "a nameless robot is called \"%s\"" % HubSourceList.name(source, _words())
	return ""


func test_the_caption_gives_sources_to_short_costs_only() -> String:
	var model: HubModel = Caption._model({"scrap_alloy": 1, "cell_salts": 9})
	model.parts.sources = _sources({"hauler": 1, "warden": 2})
	var caption: Dictionary = HubTreeCaption.of(model, "ember_coil")
	var short: int = 0
	for cost: Dictionary in caption["costs"]:
		var id: String = cost["icon"]["id"]
		var want: Array[Dictionary] = []
		if cost["short"]:
			want = HubSourceList.of(model.parts.sources, model.config.words, id)
		if (cost["sources"] as Array) != want:
			return "%s (short %s) has sources %s, expected %s" % [id, cost["short"], cost["sources"], want]
		short += 1 if cost["short"] else 0
	if short == 0:
		return "ember_coil is short of nothing with one Scrap Alloy; the test proves nothing"
	return ""


func test_every_shipped_source_has_its_own_icon() -> String:
	var loaded: ComponentSourcesFiles = ComponentSourcesFiles.load_shipped()
	if loaded.error != "":
		return loaded.error
	var icons: HubIcons = HubIcons.load_file()
	var words: HubWords = _words()
	var seen: int = 0
	for kind: String in loaded.sources.kinds():
		for listed: Dictionary in HubSourceList.of(loaded.sources, words, kind):
			var icon: Dictionary = listed["icon"]
			if not icons.has_icon(str(icon["group"]), str(icon["id"])):
				return "%s's source %s has no icon in the base's set" % [kind, icon]
			seen += 1
	if not icons.has_icon(HubSourceList.ICON_GROUP, HubSourceList.REACTOR_ICON):
		return "the reactor has no icon"
	return "" if seen > 0 else "the shipped data lists no source"
