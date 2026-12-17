extends RefCounted

## The Crew Quarters as figures on the station template (#1557, part of
## playtest #1539, CRW-2, ARC-3, ARC-4): each role held is a figure with a
## large role icon and its benefit as an icon and a number, a role nobody holds
## is an empty outline, only the selected role is said in words (on the
## template card), the picture covers its share of the picture side, no
## caption is taller than its icon, and the redrawn screen does what the bare
## page model does for the same presses.

const Stations: GDScript = preload("res://tests/test_hub_stations.gd")
const Board: GDScript = preload("res://tests/test_hub_board.gd")
const ROW_STEPS: Dictionary = {DevMenuModel.DOWN: 1, DevMenuModel.UP: -1}


## Two shield technicians and a surveyor: two roles of the four held.
static func _two_roles() -> Profile:
	var profile: Profile = Profile.new()
	for role: String in ["shield_tech", "shield_tech", "surveyor"]:
		profile.crew.append({Profile.CREW_ID: "crew-%d" % profile.crew.size(), Profile.CREW_ROLE: role})
	return profile


static func _on_crew(profile: Profile) -> Array:
	var hub: HubText = Stations._hub(profile)
	hub.model.parts = HubPartInfo.load_shipped()
	var stations: HubStations = Stations._open(hub)
	Stations._use(stations, HubBoard.CREW_STATION)
	return [hub, stations]


static func _labels(spot: Node) -> Array[String]:
	var out: Array[String] = []
	for found: Node in spot.find_children("*", "Label3D", true, false):
		out.append((found as Label3D).text)
	return out


func test_held_roles_are_figures_and_the_rest_empty_outlines() -> String:
	var opened: Array = _on_crew(_two_roles())
	var stations: HubStations = opened[1]
	var view: HubBoardView = stations.board_view(HubBoard.CREW_STATION)
	var picture: HubCrewPicture = HubCrewPicture.of(view)
	var result: String = ""
	var empties: Array[String] = ["empty:cargo_rigger", "empty:reactor_hand"]
	if picture == null or not picture.filled:
		result = "the Crew Quarters' figures do not fill the picture side"
	elif view.items.keys() != ["crew:shield_tech", "crew:surveyor"] + empties:
		result = "drew %s" % [view.items.keys()]
	else:
		var shield: Node3D = view.items["crew:shield_tech"]
		var role: HubIcon = shield.get_node_or_null(HubCrewFigure.ROLE_ICON) as HubIcon
		var benefit: HubIcon = shield.get_node_or_null(HubCrewFigure.BENEFIT_ICON) as HubIcon
		if role == null or benefit == null or role.size_m < benefit.size_m * 1.5:
			result = "the shield technicians' role icon is not the large thing: %s against %s" % [role, benefit]
		elif _labels(shield) != ["×2", "+10"]:
			result = "the figure reads %s" % [_labels(shield)]
		elif shield.get_node_or_null(HubCrewFigure.SELECTED) == null:
			result = "the selected figure is not framed"
		for id: String in empties:
			var empty: Node3D = view.items[id]
			if result == "" and (empty.get_node_or_null(HubCrewFigure.OUTLINE) == null \
					or not empty.find_children("*", "HubIcon", true, false).is_empty() or not _labels(empty).is_empty()):
				result = "the empty place %s is not a bare outline: %s" % [id, empty.get_children()]
	Stations._free(stations)
	return result


func test_only_the_selected_role_is_in_words_on_the_card() -> String:
	var opened: Array = _on_crew(Board._crewed())
	var hub: HubText = opened[0]
	var stations: HubStations = opened[1]
	var view: HubBoardView = stations.board_view(HubBoard.CREW_STATION)
	var picture: HubCrewPicture = HubCrewPicture.of(view)
	var words: HubWords = hub.model.config.words
	var result: String = ""
	for step: int in 4:
		var group: Dictionary = hub.model.crew_groups()[step]
		var said: Array[String] = [words.row("crew_row", {"role": group["role_name"], "count": group["count"]}),
			words.row("crew_note", {"amount": group["total"], "stat": words.stat_name(group["stat"])})]
		if view.selected_item != "crew:" + str(group["role"]) or picture.card.words() != said:
			result = "on %s the card reads %s, expected %s" % [view.selected_item, picture.card.words(), said]
		elif stations.texts().size() != 2:  # The title and the opening line (#2530).
			result = "the screen still shows rows of words: %s" % [stations.texts()]
		for id: String in view.items:
			for text: String in _labels(view.items[id]):
				if result == "" and not (text.begins_with("×") or text.begins_with("+")):
					result = "\"%s\" is written on figure %s; words belong on the card" % [text, id]
		if result != "":
			break
		Stations._tap(stations, DevMenuModel.DOWN)
	Stations._free(stations)
	return result


func test_the_picture_share_and_caption_sizes_are_checked() -> String:
	var opened: Array = _on_crew(_two_roles())
	var stations: HubStations = opened[1]
	var view: HubBoardView = stations.board_view(HubBoard.CREW_STATION)
	var picture: HubCrewPicture = HubCrewPicture.of(view)
	var result: String = picture.problem(view)
	if result == "" and picture.picture_share < 0.6:
		result = "the figures cover %.2f of the picture side" % picture.picture_share
	var look: Dictionary = HubCrewLook.load_file()
	if result == "" and look["min_picture_share"] != 0.6:
		result = "the look file asks %.2f, the issue starts at 0.6" % look["min_picture_share"]
	var greedy: Dictionary = look.duplicate()
	greedy["min_picture_share"] = 0.99
	var big: Dictionary = look.duplicate()
	big["caption_font_size"] = 120.0
	for case: Array in [[greedy, "cover"], [big, "over its"]]:
		var other: HubCrewPicture = HubCrewPicture.new(HubIcons.load_file(), HubScreenLook.load_file(), 1, case[0])
		other.name = HubCrewPicture.NODE_NAME
		picture.name = "Old"
		view.add_child(other)
		Stations._tap(stations, DevMenuModel.DOWN)
		Stations._tap(stations, DevMenuModel.UP)
		var said: String = other.problem(view)
		if result == "" and not said.contains(case[1]):
			result = "a look of %s gave \"%s\"" % [case[0], said]
		view.remove_child(other)
		other.free()
		picture.name = HubCrewPicture.NODE_NAME
	Stations._free(stations)
	return result


func test_with_no_crew_every_place_is_empty_and_the_card_says_so() -> String:
	var opened: Array = _on_crew(Profile.new())
	var hub: HubText = opened[0]
	var stations: HubStations = opened[1]
	var view: HubBoardView = stations.board_view(HubBoard.CREW_STATION)
	var picture: HubCrewPicture = HubCrewPicture.of(view)
	var result: String = ""
	var said: Array[String] = [hub.model.config.empty_crew, hub.model.config.words.row("empty_crew_note")]
	if view.items.size() != hub.model.roles.ids.size() or view.items.keys().any(func(id: String) -> bool: return not id.begins_with(HubCrewFigures.EMPTY_PREFIX)):
		result = "with no crew the board drew %s" % [view.items.keys()]
	elif picture.card.words() != said:
		result = "the card reads %s" % [picture.card.words()]
	Stations._free(stations)
	return result


## The bars on a ship number's row are #1357's, with the rows back on the screen.
func test_the_ship_numbers_bring_the_bars_and_rows_back() -> String:
	var opened: Array = _on_crew(Board._crewed())
	var stations: HubStations = opened[1]
	var view: HubBoardView = stations.board_view(HubBoard.CREW_STATION)
	var result: String = "the stick never reached a ship number"
	for i: int in 40:
		if view.selected_item.begins_with(HubSummaryRows.OWNS_PREFIX):
			var picture: HubCrewPicture = HubCrewPicture.of(view)
			result = ""
			if picture.filled or picture.card.visible or view.fills.is_empty():
				result = "on %s the picture is %s, the card %s, bars %s" % [view.selected_item, picture.filled,
					picture.card.visible, view.fills]
			elif stations.texts().size() < 2:
				result = "the ship number's row is not on the screen: %s" % [stations.texts()]
			break
		Stations._tap(stations, DevMenuModel.DOWN)
	Stations._free(stations)
	return result


## The redrawn screen and the bare page model, given the same presses, select
## the same row, say the same note and give the same press results (ARC-3).
func test_the_redrawn_screen_does_what_the_bare_page_does() -> String:
	var opened: Array = _on_crew(Board._crewed())
	var hub: HubText = opened[0]
	var stations: HubStations = opened[1]
	var bare: HubText = Stations._hub(Board._crewed())
	bare.model.parts = HubPartInfo.load_shipped()
	bare.choose_station(HubBoard.CREW_STATION)
	var presses: Array[String] = [DevMenuModel.CONFIRM, DevMenuModel.DOWN, DevMenuModel.DOWN, DevMenuModel.CONFIRM,
		DevMenuModel.UP, DevMenuModel.DOWN, DevMenuModel.DOWN, DevMenuModel.DOWN, DevMenuModel.CONFIRM,
		DevMenuModel.DOWN, DevMenuModel.DOWN, DevMenuModel.UP, DevMenuModel.UP, DevMenuModel.UP, DevMenuModel.CONFIRM]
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
		var view: HubBoardView = stations.board_view(HubBoard.CREW_STATION)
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


func test_the_look_file_is_checked_and_named() -> String:
	var good: Dictionary = HubCrewLook.FALLBACK.duplicate()
	if HubCrewLook.parse(JSON.stringify(good)).has("error"):
		return "the fallback look is refused: %s" % HubCrewLook.parse(JSON.stringify(good))
	for case: Array in [[{"nope": 1}, "unknown key"], [{"columns": 1.5}, "columns"], [{"gap_m": 0.5}, "gap_m"],
			[{"min_picture_share": true}, "min_picture_share"]]:
		var data: Dictionary = good.duplicate()
		data.merge(case[0], true)
		var said: Dictionary = HubCrewLook.parse(JSON.stringify(data))
		if not str(said.get("error", "")).contains(case[1]):
			return "%s gave %s" % [case[0], said]
	var missing: Dictionary = good.duplicate()
	missing.erase("columns")
	if not str(HubCrewLook.parse(JSON.stringify(missing)).get("error", "")).contains("columns"):
		return "a missing key is not named"
	return ""
