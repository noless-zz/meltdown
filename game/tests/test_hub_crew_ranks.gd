extends RefCounted

## The Crew station's card shows the selected role's ranks (#2715, CRW-1,
## CRW-2, CRW-4, ARC-4): one mark a rank held, lowest first, in the tavern's
## colours with as many bars as the rank, and its count; nothing for a rank
## nobody holds. With all four ranks it stays inside the card, in letters no
## smaller than the card's, which the template holds to #1359.

const Stations: GDScript = preload("res://tests/test_hub_stations.gd")
const Picture: GDScript = preload("res://tests/test_hub_crew_picture.gd")


## Surveyors of ranks 1, 3 and 3 and a shield technician of each rank, eleven times over.
static func _ranked(times: int = 1) -> Profile:
	var profile: Profile = Profile.new()
	for round: int in times:
		for rank: int in [1, 3, 3]:
			profile.crew.append({Profile.CREW_ID: "crew-%d" % profile.crew.size(), Profile.CREW_ROLE: "surveyor",
				Profile.CREW_RANK: rank})
		for rank: int in [1, 2, 3, 4]:
			profile.crew.append({Profile.CREW_ID: "crew-%d" % profile.crew.size(), Profile.CREW_ROLE: "shield_tech",
				Profile.CREW_RANK: rank})
	return profile


static func _ranks_on(stations: HubStations) -> HubCrewRanks:
	var picture: HubCrewPicture = HubCrewPicture.of(stations.board_view(HubBoard.CREW_STATION))
	return picture.ranks if picture != null else null


static func _select(stations: HubStations, id: String) -> bool:
	var view: HubBoardView = stations.board_view(HubBoard.CREW_STATION)
	for step: int in 8:
		if view.selected_item == id:
			return true
		Stations._tap(stations, DevMenuModel.DOWN)
	return view.selected_item == id


func test_held_ranks_show_lowest_first_in_the_taverns_colours() -> String:
	var opened: Array = Picture._on_crew(_ranked())
	var stations: HubStations = opened[1]
	var ranks: HubCrewRanks = _ranks_on(stations)
	var crowd: HubTavernCrowdSpec = HubTavernCrowdSpec.load_shipped()
	var result: String = ""
	if ranks == null or not _select(stations, "crew:surveyor"):
		result = "the surveyors cannot be selected"
	else:
		var shown: Array = ranks.placed().map(func(entry: Dictionary) -> Array: return [entry["rank"], entry["text"]])
		if shown != [[1, "×1"], [3, "×2"]]:
			result = "the surveyors' card shows ranks %s; expected rank 1 ×1 and rank 3 ×2, none for rank 2" % [shown]
		elif ranks.bar_colors(3) != [crowd.ranks.colours[2], crowd.ranks.colours[2], crowd.ranks.colours[2]]:
			result = "rank 3's mark has bars %s, the tavern paints three in %s" % [ranks.bar_colors(3), crowd.ranks.colours[2]]
		elif ranks.bar_colors(1) != [crowd.ranks.colours[0]]:
			result = "rank 1's mark has bars %s" % [ranks.bar_colors(1)]
		elif ranks.bar_colors(2) != []:
			result = "a rank nobody holds shows bars %s" % [ranks.bar_colors(2)]
		elif ranks.placed()[0]["rect"].position.x >= ranks.placed()[1]["rect"].position.x \
				and ranks.placed()[0]["rect"].position.y <= ranks.placed()[1]["rect"].position.y:
			result = "rank 1 is not first: %s" % [ranks.placed()]
	Stations._free(stations)
	return result


func test_all_four_ranks_stay_inside_the_card_in_the_cards_letters() -> String:
	var opened: Array = Picture._on_crew(_ranked(11))
	var stations: HubStations = opened[1]
	var ranks: HubCrewRanks = _ranks_on(stations)
	var result: String = ""
	if ranks == null or not _select(stations, "crew:shield_tech"):
		result = "the shield technicians cannot be selected"
	else:
		var picture: HubCrewPicture = HubCrewPicture.of(stations.board_view(HubBoard.CREW_STATION))
		var box: Rect2 = HubStationTemplate.card_rect(HubStationTemplate.load_file()).grow(0.0001)
		var shown: Array = ranks.placed().map(func(entry: Dictionary) -> String: return entry["text"])
		if shown != ["×11", "×11", "×11", "×11"]:
			result = "the card shows %s" % [shown]
		elif picture.problem(stations.board_view(HubBoard.CREW_STATION)) != "":
			result = picture.problem(stations.board_view(HubBoard.CREW_STATION))
		for entry: Dictionary in ranks.placed():
			for key: String in ["rect", "count_rect"]:
				if result == "" and not box.encloses(entry[key]):
					result = "rank %d's %s %s leaves the card box %s" % [entry["rank"], key, entry[key], box]
			if result == "" and entry["rect"].end.y > picture.ranks_top() + 0.0001:
				result = "rank %d's mark overlaps the card's rows" % entry["rank"]
			var count: Label3D = ranks.get_node("%s%d" % [HubCrewRanks.COUNT_PREFIX, entry["rank"]]) as Label3D
			if result == "" and count.font_size < int(HubStationTemplate.load_file()["card_font_size"]):
				result = "rank %d's count is %d px, under the card's" % [entry["rank"], count.font_size]
		if result == "":
			result = _reads_from_its_place(stations, ranks)
	Stations._free(stations)
	return result


## "" when each count's letters, from the board's own place (#3065) with the
## board as large as it is there, are at least #1359's `min_text_deg` and
## `min_text_px` (`hub_screen.json`).
static func _reads_from_its_place(stations: HubStations, ranks: HubCrewRanks) -> String:
	stations.advance(HubStations.SETTLE_SECONDS)
	var screen: Dictionary = HubPlaces.screen_look()
	var places: HubPlaces = HubPlaces.load_for(stations.room().spec)
	var eye: Vector3 = places.eye(places.index_of(HubBoard.CREW_STATION)).origin
	for entry: Dictionary in ranks.placed():
		var count: Label3D = ranks.get_node("%s%d" % [HubCrewRanks.COUNT_PREFIX, entry["rank"]]) as Label3D
		var at: Transform3D = HubScreenMeasure.in_space_of(count, stations.get_parent())
		var cap: float = HubScreenMeasure.cap_height_m(count.font_size, screen["pixel_size"], screen["cap_height_ratio"],
			float(screen["focus_scale"]))
		var deg: float = HubScreenMeasure.angle_deg(cap, at.origin.distance_to(eye))
		var px: float = HubScreenMeasure.pixels(cap, at.origin.distance_to(eye), screen["vertical_fov_deg"], screen["eye_height_px"])
		if deg < float(screen["min_text_deg"]) or px < float(screen["min_text_px"]):
			return "rank %d's count reads %.2f° and %.1f px from its place; #1359 asks %.2f° and %d px" % [
				entry["rank"], deg, px, screen["min_text_deg"], int(screen["min_text_px"])]
	return ""


func test_a_mark_too_wide_for_the_card_is_reported() -> String:
	var template: Dictionary = HubStationTemplate.load_file().duplicate()
	template["card_icon_m"] = 0.15
	var ranks: HubCrewRanks = HubCrewRanks.new(HubScreenLook.load_file(), 1, template)
	ranks.show_ranks([{"rank": 1, "text": "×1"}, {"rank": 4, "text": "×12"}], -0.16)
	var said: String = ranks.problem()
	ranks.free()
	return "" if said.contains("leaves the card box") else "a 15 cm mark gave \"%s\"" % said


func test_the_empty_crew_and_another_station_show_no_ranks() -> String:
	var opened: Array = Picture._on_crew(Profile.new())
	var stations: HubStations = opened[1]
	var ranks: HubCrewRanks = _ranks_on(stations)
	var result: String = "" if ranks != null and ranks.placed().is_empty() else "the empty crew shows ranks"
	Stations._free(stations)
	return result
