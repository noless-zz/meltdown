extends RefCounted

## The Crew station opens with one line saying what it holds (#2530, CRW-1,
## CRW-2, DEV-7): rescued miners, their roles and that they give boosts,
## from the hub file's words, before the list of roles; it cannot be selected,
## so the stick still starts on the first role. On the shipped data files.

const Board: GDScript = preload("res://tests/test_hub_board.gd")
const Stations: GDScript = preload("res://tests/test_hub_stations.gd")


func test_the_crew_station_opens_with_what_it_holds() -> String:
	var hub: HubText = Board._at(Board._crewed(), HubBoard.CREW_STATION)
	var lines: Array[String] = hub.lines()
	var want: String = hub.model.config.words.row("crew_opening", {"count": 5, "roles": 4})
	if want != "Rescued 5, 4 roles, boosts":
		return "the hub file's crew_opening reads \"%s\"" % want
	if lines.size() < 3 or lines[1] != want:
		return "the Crew station's first line under its title is %s, not \"%s\"" % [
			("\"%s\"" % lines[1]) if lines.size() > 1 else "missing", want]
	var first: Dictionary = hub.rows()[0]
	if first["selectable"]:
		return "the opening line can be selected"
	if hub.selected_line() != 2:
		return "the selection starts on line %d, not the first role's (2)" % hub.selected_line()
	if not HubBoard.item_of(hub.selected_row()).begins_with(HubBoard.CREW_PREFIX):
		return "the first selected row is not a role: %s" % hub.selected_row()
	return ""


func test_one_role_and_no_crew_say_so_in_their_own_words() -> String:
	var one: Profile = Profile.new()
	for i: int in 3:
		one.crew.append({Profile.CREW_ID: "crew-%d" % i, Profile.CREW_ROLE: "surveyor"})
	var hub: HubText = Board._at(one, HubBoard.CREW_STATION)
	var want: String = hub.model.config.words.row("crew_opening_one_role", {"count": 3})
	if want != "Rescued 3, 1 role, boost" or hub.lines()[1] != want:
		return "with one role the line is \"%s\"" % hub.lines()[1]
	var none: HubText = Board._at(Profile.new(), HubBoard.CREW_STATION)
	var empty: String = none.model.config.words.row("crew_opening_none")
	if empty == "" or none.lines()[1] != empty:
		return "with no crew the line is \"%s\", not \"%s\"" % [none.lines()[1], empty]
	return ""


func test_only_the_crew_station_has_the_line() -> String:
	var profile: Profile = Board._crewed()
	var crew: String = HubTextCrew.opening(Stations._hub(profile).model)["text"]
	for station: String in HubStationPages.STATIONS:
		if station == HubBoard.CREW_STATION or HubStationPages.STATIONS[station].get("outside", false):
			continue
		var hub: HubText = Board._at(profile, station)
		if hub.lines().has(crew):
			return "station %s shows the Crew station's opening line" % station
	return ""
