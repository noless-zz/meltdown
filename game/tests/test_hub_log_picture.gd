extends RefCounted

## The Logbook as gauges on the station template (#1558, part of playtest
## #1539, CRW-2, ARC-3, ARC-4): each counter is its icon with the number beside
## it and one short caption, a part of a whole also a bar, the grid of words is
## gone, only the selected counter is said in words (on the template card), the
## picture covers its share of the picture side, no caption is taller than its
## icon, and the redrawn screen does what the bare page model does for the
## same presses.

const Stations: GDScript = preload("res://tests/test_hub_stations.gd")
const ROW_STEPS: Dictionary = {DevMenuModel.DOWN: 1, DevMenuModel.UP: -1}


## Eight runs, two won and six lost, three levels deep.
static func _flown() -> Profile:
	var profile: Profile = Profile.new()
	profile.stats.runs_started = 8
	profile.stats.runs_won = 2
	profile.stats.runs_lost = 6
	profile.stats.levels_escaped = 11
	profile.stats.deepest_level = 3
	profile.stats.miners_rescued = 4
	profile.stats.components_banked = 37
	return profile


static func _on_log(profile: Profile) -> Array:
	var hub: HubText = Stations._hub(profile)
	var stations: HubStations = Stations._open(hub)
	Stations._use(stations, HubBoard.LOG_STATION)
	return [hub, stations]


static func _labels(spot: Node) -> Array[String]:
	var out: Array[String] = []
	for found: Node in spot.find_children("*", "Label3D", true, false):
		out.append((found as Label3D).text)
	return out


func test_every_counter_is_a_gauge_with_its_icon_number_and_one_caption() -> String:
	var opened: Array = _on_log(_flown())
	var hub: HubText = opened[0]
	var stations: HubStations = opened[1]
	var view: HubBoardView = stations.board_view(HubBoard.LOG_STATION)
	var picture: HubLogPicture = HubLogPicture.of(view)
	var captions: Dictionary[String, String] = hub.model.config.boards.log_captions
	var counts: Dictionary = hub.model.stats()
	var icons: HubIcons = HubIcons.load_file()
	var result: String = ""
	if picture == null or not picture.filled:
		result = "the Logbook's gauges do not fill the picture side"
	elif view.items.size() != ProfileStats.KEYS.size():
		result = "drew %s" % [view.items.keys()]
	for key: String in ProfileStats.KEYS:
		if result != "":
			break
		var spot: Node3D = view.items.get(HubBoard.STATS_PREFIX + key)
		var icon: HubIcon = spot.get_node_or_null(HubLogFigure.ICON) as HubIcon if spot != null else null
		var said: Array[String] = [str(counts[key]), captions[key]]
		if icon == null or not icons.has_icon(HubLogFigures.ICON_GROUP, key):
			result = "%s has no icon of its own" % key
		elif _labels(spot) != said:
			result = "%s reads %s, expected %s" % [key, _labels(spot), said]
		elif icon.size_m < HubCardWords.line_m(HubScreenLook.load_file(), int(HubLogLook.load_file()["caption_font_size"])):
			result = "%s's icon of %.4f m is smaller than its words" % [key, icon.size_m]
	if result == "" and view.items["stats:runs_started"].get_node_or_null(HubLogFigure.SELECTED) == null:
		result = "the selected gauge is not framed"
	elif result == "" and view.items["stats:runs_won"].get_node_or_null(HubLogFigure.SELECTED) != null:
		result = "an unselected gauge is framed"
	elif result == "" and (view.items["stats:runs_won"].get_node_or_null("Track") == null \
			or view.items["stats:deepest_level"].get_node_or_null("Track") != null):
		result = "only a part of a whole gets a bar: won %s, deepest %s" % [view.items["stats:runs_won"].get_children(),
			view.items["stats:deepest_level"].get_children()]
	elif result == "" and not is_equal_approx(view.fills.get("stats:runs_won", -1.0), 0.25):
		result = "the won bar is %s" % view.fills
	elif result == "" and stations.texts().size() != 1:
		result = "the grid of words is still on the screen: %s" % [stations.texts()]
	Stations._free(stations)
	return result


func test_only_the_selected_counter_is_in_words_on_the_card() -> String:
	var opened: Array = _on_log(_flown())
	var hub: HubText = opened[0]
	var stations: HubStations = opened[1]
	var view: HubBoardView = stations.board_view(HubBoard.LOG_STATION)
	var picture: HubLogPicture = HubLogPicture.of(view)
	var words: HubWords = hub.model.config.words
	var counts: Dictionary = hub.model.stats()
	var result: String = ""
	for step: int in ProfileStats.KEYS.size():
		var key: String = ProfileStats.KEYS[step]
		var said: Array[String] = [words.row(HubWords.STATS_ROW_PREFIX + key, {"count": counts[key]})]
		if key in ["runs_won", "runs_lost"]:
			said.append(words.row("stats_part", {"count": counts[key], "amount": counts["runs_started"]}))
		if view.selected_item != HubBoard.STATS_PREFIX + key or picture.card.words() != said:
			result = "on %s the card reads %s, expected %s" % [view.selected_item, picture.card.words(), said]
			break
		Stations._tap(stations, DevMenuModel.DOWN)
	if result == "" and picture.card.words()[0] != words.row("stats_components_banked", {"count": 37}):
		result = "the stick ran past the last counter: %s" % [picture.card.words()]
	Stations._free(stations)
	return result


func test_an_empty_logbook_says_how_to_fill_it_on_the_card() -> String:
	var opened: Array = _on_log(Profile.new())
	var hub: HubText = opened[0]
	var stations: HubStations = opened[1]
	var view: HubBoardView = stations.board_view(HubBoard.LOG_STATION)
	var picture: HubLogPicture = HubLogPicture.of(view)
	var words: HubWords = hub.model.config.words
	var result: String = ""
	if view.items.size() != ProfileStats.KEYS.size() or _labels(view.items["stats:deepest_level"])[0] != "0":
		result = "an empty logbook drew %s" % [view.items.keys()]
	elif picture.card.words() != [words.row("stats_runs_started", {"count": 0}), words.row("stats_empty")]:
		result = "the card reads %s" % [picture.card.words()]
	elif not is_equal_approx(view.fills.get("stats:runs_won", -1.0), 0.0):
		result = "with no runs the won bar is %s" % view.fills
	Stations._free(stations)
	return result


func test_the_picture_share_and_caption_sizes_are_checked() -> String:
	var opened: Array = _on_log(_flown())
	var stations: HubStations = opened[1]
	var view: HubBoardView = stations.board_view(HubBoard.LOG_STATION)
	var picture: HubLogPicture = HubLogPicture.of(view)
	var result: String = picture.problem(view)
	if result == "" and picture.picture_share < 0.6:
		result = "the gauges cover %.2f of the picture side" % picture.picture_share
	var look: Dictionary = HubLogLook.load_file()
	if result == "" and look["min_picture_share"] != 0.6:
		result = "the look file asks %.2f, the issue starts at 0.6" % look["min_picture_share"]
	var greedy: Dictionary = look.duplicate()
	greedy["min_picture_share"] = 0.99
	var big: Dictionary = look.duplicate()
	big["caption_font_size"] = 120.0
	var big_number: Dictionary = look.duplicate()
	big_number["figure_font_size"] = 120.0
	for case: Array in [[greedy, "cover"], [big, "over its"], [big_number, "over its"]]:
		var other: HubLogPicture = HubLogPicture.new(HubIcons.load_file(), HubScreenLook.load_file(), 1, case[0])
		other.name = HubLogPicture.NODE_NAME
		picture.name = "Old"
		view.add_child(other)
		Stations._tap(stations, DevMenuModel.DOWN)
		Stations._tap(stations, DevMenuModel.UP)
		var said: String = other.problem(view)
		if result == "" and not said.contains(case[1]):
			result = "a look of %s gave \"%s\"" % [case[0], said]
		view.remove_child(other)
		other.free()
		picture.name = HubLogPicture.NODE_NAME
	Stations._free(stations)
	return result


## The gauges stay inside the picture side, their words inside their plates,
## and a short last line's gauges share its width.
func test_the_gauges_keep_to_the_picture_side() -> String:
	var opened: Array = _on_log(_flown())
	var stations: HubStations = opened[1]
	var view: HubBoardView = stations.board_view(HubBoard.LOG_STATION)
	var template: Dictionary = HubStationTemplate.load_file()
	var screen: Dictionary = HubScreenLook.load_file()
	var half: Vector2 = stations.screen(HubBoard.LOG_STATION).face_size() * 0.5
	var result: String = ""
	var widest: float = 0.0
	for id: String in view.items:
		var spot: Node3D = view.items[id]
		var plate: Vector2 = HubLogFigure.plate_size(spot)
		var low: float = spot.position.x - plate.x * 0.5
		widest = maxf(widest, plate.x)
		if low < float(template["picture_left_m"]) - 0.0001 or low + plate.x > float(template["picture_right_m"]) + 0.0001 \
				or absf(spot.position.y) + plate.y * 0.5 > half.y:
			result = "%s at %s (%s) leaves the picture side" % [id, spot.position, plate]
			break
		for found: Node in spot.find_children("*", "Label3D", true, false):
			var label: Label3D = found
			var across: float = HubCardWords.width(label.text, screen, label.font_size) * 0.5
			var tall: float = HubCardWords.line_m(screen, label.font_size) * 0.5
			if absf(label.position.x) + across > plate.x * 0.5 or absf(label.position.y) + tall > plate.y * 0.5 + 0.0001:
				result = "\"%s\" on %s runs past its %s plate" % [label.text, id, plate]
		if result != "":
			break
	var last: Vector2 = HubLogFigure.plate_size(view.items["stats:components_banked"])
	if result == "" and not is_equal_approx(last.x, widest):
		result = "the last gauge is %.3f m wide, the widest %.3f m" % [last.x, widest]
	Stations._free(stations)
	return result


## The redrawn screen and the bare page model, given the same presses, select
## the same row, say the same note and give the same press results (ARC-3).
func test_the_redrawn_screen_does_what_the_bare_page_does() -> String:
	var opened: Array = _on_log(_flown())
	var hub: HubText = opened[0]
	var stations: HubStations = opened[1]
	var bare: HubText = Stations._hub(_flown())
	bare.choose_station(HubBoard.LOG_STATION)
	var presses: Array[String] = [DevMenuModel.CONFIRM, DevMenuModel.DOWN, DevMenuModel.DOWN, DevMenuModel.CONFIRM,
		DevMenuModel.UP, DevMenuModel.DOWN, DevMenuModel.DOWN, DevMenuModel.DOWN, DevMenuModel.CONFIRM,
		DevMenuModel.DOWN, DevMenuModel.DOWN, DevMenuModel.DOWN, DevMenuModel.DOWN, DevMenuModel.UP, DevMenuModel.UP,
		DevMenuModel.UP, DevMenuModel.CONFIRM]
	var before: String = hub.model.profile.to_json()
	var result: String = ""
	for press: String in presses:
		var drawn: Dictionary = Stations._tap(stations, press)
		var plain: Dictionary = {}
		if ROW_STEPS.has(press):
			bare.move(ROW_STEPS[press])
		else:
			var picked: Dictionary = bare.selected()
			plain = {"pressed": picked, "reason": bare.press()}
		var view: HubBoardView = stations.board_view(HubBoard.LOG_STATION)
		var chosen: String = HubBoard.item_of(bare.selected())
		if drawn != plain or hub.selected_line() != bare.selected_line() or hub.note() != bare.note() \
				or (chosen != "" and view.selected_item != chosen):
			result = "after %s the screen gave %s on line %d (%s), the bare page %s on line %d (%s)" % [press, drawn,
				hub.selected_line(), view.selected_item, plain, bare.selected_line(), chosen]
			break
	if result == "" and hub.model.profile.to_json() != before:
		result = "the presses changed the profile"
	Stations._free(stations)
	return result


func test_the_card_is_built_from_the_model_alone() -> String:
	var hub: HubText = Stations._hub(_flown())
	var words: HubWords = hub.model.config.words
	var won: Dictionary = HubLogFigures.card(hub.model, "stats:runs_won")
	if won.get("name", "") != words.row("stats_runs_won", {"count": 2}) \
			or won.get("numbers", []) != [words.row("stats_part", {"count": 2, "amount": 8})]:
		return "the won card is %s" % won
	if HubLogFigures.card(hub.model, "stats:deepest_level").get("numbers", ["x"]) != []:
		return "a counter that is no part has numbers on its card"
	for nothing: String in ["", "stats:nope", "crew:surveyor"]:
		if not HubLogFigures.card(hub.model, nothing).is_empty():
			return "\"%s\" gave a card" % nothing
	if words.row("stats_part", {"count": 2, "amount": 8}) != "2 of 8 runs":
		return "the shipped words say \"%s\"" % words.row("stats_part", {"count": 2, "amount": 8})
	return ""


func test_the_look_file_is_checked_and_named() -> String:
	var good: Dictionary = HubLogLook.FALLBACK.duplicate()
	if HubLogLook.parse(JSON.stringify(good)).has("error"):
		return "the fallback look is refused: %s" % HubLogLook.parse(JSON.stringify(good))
	if HubLogLook.parse(FileAccess.get_file_as_string(HubLogLook.DEFAULT_FILE)).has("error"):
		return "the shipped look is refused"
	for case: Array in [[{"nope": 1}, "unknown key"], [{"columns": 1.5}, "columns"], [{"gap_m": 0.5}, "gap_m"],
			[{"min_picture_share": true}, "min_picture_share"], [{"figure_font_size": 20.5}, "figure_font_size"]]:
		var data: Dictionary = good.duplicate()
		data.merge(case[0], true)
		var said: Dictionary = HubLogLook.parse(JSON.stringify(data))
		if not str(said.get("error", "")).contains(case[1]):
			return "%s gave %s" % [case[0], said]
	var missing: Dictionary = good.duplicate()
	missing.erase("icon_share")
	if not str(HubLogLook.parse(JSON.stringify(missing)).get("error", "")).contains("icon_share"):
		return "a missing key is not named"
	return ""
