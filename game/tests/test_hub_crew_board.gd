extends RefCounted

## The Crew's board on the tavern's bar (#3065, CRW-1, CRW-2, CMF-3, ARC-4):
## its console is gone, the board shows each role's picture, count and benefit
## with nothing pressed, taking it into use marks a role and leaving puts the
## whole board back, its words read from the place before it, and the pilot
## still arrives in the main room. The miners keep clear of that place
## (`test_hub_tavern_keep_clear.gd`), and the board is seen from the seat
## (`test_hub_crew_sign.gd`).

const Places: GDScript = preload("res://tests/test_hub_places.gd")
const Stations: GDScript = preload("res://tests/test_hub_stations.gd")
const Board: GDScript = preload("res://tests/test_hub_board.gd")
const STATION: String = "crew"
const PROP: String = "tavern_board"
## The stick's circle before the board moved.
const CIRCLE: Array[String] = ["crew", "craft", "fit", "launch", "coop"]


static func _marked(view: HubBoardView) -> int:
	return view.find_children(HubCrewFigure.SELECTED, "Node3D", true, false).filter(
		func(node: Node) -> bool: return HubScreenMeasure.shown_under(node as Node3D, view)).size()


func test_the_board_stands_on_the_bar_with_no_console() -> String:
	var opened: Array = Places._open_placed()
	var room: HubRoom = opened[0]
	var hop: HubHop = opened[2]
	var pieces: Dictionary[String, Dictionary] = {}
	for prop: Dictionary in room.spec.props:
		pieces[str(prop["id"])] = prop
	var board: Dictionary = pieces.get(PROP, {})
	var bar: Dictionary = pieces["tavern_bar"]
	var problem: String = ""
	if board.is_empty() or room.get_node("Station_%s" % STATION).get_node_or_null("Pedestal") != null:
		problem = "the tavern has no board, or the station still has its post"
	else:
		var foot: float = (board["position"] as Vector3).y - (board["size"] as Vector3).y * 0.5
		var top: float = (bar["position"] as Vector3).y + (bar["size"] as Vector3).y * 0.5
		if absf(foot - top) > 0.01:
			problem = "the board's foot is at %.2f m, the bar's top at %.2f m" % [foot, top]
	if problem == "" and not hop.walk.floor_.can_stand(Vector2(-3.05, 1.3)):
		problem = "the walk stops where the console stood"
	room.free()
	return problem


func test_it_shows_every_role_with_nothing_pressed() -> String:
	var hub: HubText = Stations._hub(Board._crewed())
	var stations: HubStations = Stations._open(hub)
	Stations._tap(stations, DevMenuModel.RIGHT)  # On to the Workbench: the board is not even chosen.
	var view: HubBoardView = stations.board_view(STATION)
	var problem: String = ""
	if view == null or not HubScreenMeasure.shown_under(view, stations.screen(STATION)):
		problem = "the board shows no figures at rest"
	elif stations.in_use != "":
		problem = "%s is in use" % stations.in_use
	else:
		var groups: Array[Dictionary] = hub.model.crew_groups()
		for group: Dictionary in groups:
			var said: Array[String] = view.item_texts(HubBoard.CREW_PREFIX + str(group["role"]))
			var count: String = hub.model.config.words.row("crew_count", {"count": group["count"]})
			if problem == "" and (said.size() != 2 or said[0] != count):
				problem = "%s reads %s, not its count %s and what it gives" % [group["role"], said, count]
		if problem == "" and (_marked(view) != 0 or stations.screen(STATION).framed()):
			problem = "the board marks a role or is framed while another station is chosen"
		var picture: HubCrewPicture = HubCrewPicture.of(view)
		if problem == "" and picture.card.visible:
			problem = "an empty card stands beside the figures"
		if problem == "" and not stations.screen(STATION).texts().has(str(HubTextCrew.opening(hub.model)["text"])):
			problem = "the board does not say how many were rescued: %s" % [stations.screen(STATION).texts()]
	Stations._free(stations)
	return problem


func test_in_use_a_role_is_marked_and_leaving_puts_the_board_back() -> String:
	var stations: HubStations = Stations._open(Stations._hub(Board._crewed()))
	var view: HubBoardView = stations.board_view(STATION)
	Stations._use(stations, STATION)
	var problem: String = ""
	if _marked(view) != 1 or not HubCrewPicture.of(view).card.visible:
		problem = "in use %d roles are marked, card %s" % [_marked(view), HubCrewPicture.of(view).card.visible]
	Stations._tap(stations, DevMenuModel.LEFT)
	stations.advance(HubStations.SETTLE_SECONDS)
	if problem == "" and (stations.in_use != "" or _marked(view) != 0 or view.items.is_empty() or not view.visible):
		problem = "left, the board holds %s with %d marked" % [view.items.keys(), _marked(view)]
	if problem == "" and not is_equal_approx(stations.screen(STATION).focus(), 1.0):
		problem = "left, the board shrank"
	Stations._free(stations)
	return problem


func test_with_no_crew_the_board_says_so() -> String:
	var hub: HubText = Stations._hub(Profile.new())
	var stations: HubStations = Stations._open(hub)
	var said: Array[String] = HubCrewPicture.of(stations.board_view(STATION)).card.words()
	Stations._free(stations)
	return "" if said.has(hub.model.config.empty_crew) else "with no crew the board's card reads %s" % [said]


func test_its_words_read_from_its_place_at_rest_and_in_use() -> String:
	var opened: Array = Places._open_placed()
	var room: HubRoom = opened[0]
	var stations: HubStations = opened[1]
	var hop: HubHop = opened[2]
	var look: Dictionary = HubScreenLook.load_file()
	room.pilot_eye = hop.places.eye(hop.places.index_of(STATION))
	var problem: String = ""
	for used: bool in [false, true]:
		if used:
			Stations._use(stations, STATION)
			stations.advance(HubStations.SETTLE_SECONDS)
		var sizes: Array[Dictionary] = HubScreenMeasure.label_sizes(room.get_node("Station_%s" % STATION), room,
			look["cap_height_ratio"], look["vertical_fov_deg"], look["eye_height_px"])
		if problem == "" and sizes.size() < 3:
			problem = "in use %s: only %d words were measured" % [used, sizes.size()]
		for sized: Dictionary in sizes:
			if problem == "" and (float(sized["deg"]) < float(look["min_text_deg"]) or float(sized["px"]) < float(look["min_text_px"])):
				problem = "in use %s: \"%s\" is %.2f deg, %.1f px from its place" % [used, sized["text"], sized["deg"], sized["px"]]
	room.free()
	return problem


func test_the_pilot_arrives_in_the_main_room_and_the_stick_keeps_its_circle() -> String:
	var places: HubPlaces = Places._shipped()
	if places.places[0]["room"] != HubRoomFloor.MAIN or places.places[places.index_of(STATION)]["room"] != "tavern":
		return "the pilot arrives in %s, the board is in %s" % [places.places[0]["room"],
			places.places[places.index_of(STATION)]["room"]]
	var order: Array[String] = places.order()
	for i: int in CIRCLE.size():
		var next: String = CIRCLE[(i + 1) % CIRCLE.size()]
		if order[(order.find(CIRCLE[i]) + 1) % order.size()] != next:
			return "after %s the stick goes to %s, not %s" % [CIRCLE[i], order[(order.find(CIRCLE[i]) + 1) % order.size()], next]
	return ""


func test_open_needs_a_screen_and_a_bool() -> String:
	for bad: Array in [["open", "yes"], ["screen", null]]:
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(HubRoomSpec.DEFAULT_FILE))
		for station: Dictionary in data["stations"]:
			if station["id"] == STATION and bad[1] == null:
				station.erase(bad[0])
			elif station["id"] == STATION:
				station[bad[0]] = bad[1]
		var error: String = HubRoomSpec.parse(JSON.stringify(data)).error
		if not error.contains("\"open\""):
			return "%s = %s gave \"%s\"" % [bad[0], bad[1], error]
	return ""
