extends RefCounted

## The Crew station opens with one line saying what it holds (#2530, CRW-1,
## CRW-2, DEV-7): rescued miners, their roles and that they give boosts,
## from the hub file's words, before the list of roles; it cannot be selected,
## so the stick still starts on the first role. On the shipped data files.

const Board: GDScript = preload("res://tests/test_hub_board.gd")
const Stations: GDScript = preload("res://tests/test_hub_stations.gd")
const Picture: GDScript = preload("res://tests/test_hub_crew_picture.gd")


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


## The figures hide the Crew Quarters' rows (`HubStationDraw.rows_for`), so
## the line is drawn beside the title: read here from the drawn screen, not
## the hub text, on every role the stick walks to; inside the face, clear of
## the title and above the figures (Reviewer on #2570).
func test_the_drawn_crew_screen_shows_the_line() -> String:
	var opened: Array = Picture._on_crew(Board._crewed())
	var hub: HubText = opened[0]
	var stations: HubStations = opened[1]
	var want: String = HubTextCrew.opening(hub.model)["text"]
	var view: HubBoardView = stations.board_view(HubBoard.CREW_STATION)
	var screen: HubStationScreen = view.get_parent() as HubStationScreen if view != null else null
	var result: String = "the Crew Quarters has no drawn screen" if screen == null else _fits(screen, view, want)
	var shown: Array[String] = [stations._labels[HubBoard.CREW_STATION], want]
	for step: int in hub.model.crew_groups().size():
		if result != "":
			break
		if not HubCrewPicture.of(view).filled:
			result = "on %s the figures do not fill the picture side" % view.selected_item
		elif stations.texts() != shown:
			result = "on %s the screen reads %s, not %s" % [view.selected_item, stations.texts(), shown]
		Stations._tap(stations, DevMenuModel.DOWN)
	Stations._free(stations)
	return result


## What is wrong with where `text`'s line sits on `screen`, or "".
static func _fits(screen: HubStationScreen, view: HubBoardView, text: String) -> String:
	var title: Label3D = screen.get_node_or_null("Title") as Label3D
	var line: Label3D = screen.get_node_or_null("Heading") as Label3D
	if title == null or line == null or not line.visible or line.text != text:
		return "the heading label does not hold the line"
	var half: float = screen.face_size().x * 0.5 - HubStationScreen.MARGIN_M
	var look: Dictionary = HubScreenLook.load_file()
	var title_w: float = HubScreenWords.width_m(look, title.text, title.font_size)
	var line_w: float = HubScreenWords.width_m(look, text, line.font_size)
	if title.position.x - title_w * 0.5 < -half or line.position.x + line_w * 0.5 > half:
		return "the title and the line run off the face: %.3f m to %.3f m on ±%.3f m" % [
			title.position.x - title_w * 0.5, line.position.x + line_w * 0.5, half]
	if title.position.x + title_w * 0.5 > line.position.x - line_w * 0.5:
		return "the line overlaps the title"
	var line_h: float = HubScreenWords.font().get_height(line.font_size) * line.pixel_size
	var bottom: float = line.position.y - line_h * 0.5
	if absf(line.position.y - title.position.y) > line_h * 0.5:
		return "the line at %.3f m is not on the title's line at %.3f m" % [line.position.y, title.position.y]
	for id: String in view.items:
		var figure: Node3D = view.items[id]
		var top: float = view.position.y + figure.position.y + HubCrewFigure.plate_size(figure).y * 0.5
		if top > bottom + 0.0001:
			return "figure %s reaches %.3f m, over the line's bottom %.3f m" % [id, top, bottom]
	return ""
