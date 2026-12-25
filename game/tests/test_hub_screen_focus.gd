extends RefCounted

## The home base screens in the room (#1359, CRW-2, CMF-8, ARC-3, MP-2): every
## word reads at the look's angle from the seat while choosing and with each
## station in use and settled forward; the station in use comes towards the eye
## and grows over the look's time and goes back when left, moving nothing but
## its screen; the station A would use and the one in use are framed, the
## others not; the selected row stays on the face when long lines wrap.

const STATIONS_TEST: GDScript = preload("res://tests/test_hub_stations.gd")
const CHECK: GDScript = preload("res://acceptance/checks/hub_screens_check.gd")
const FRAME: float = 1.0 / 72.0


static func _open() -> HubStations:
	return STATIONS_TEST._open(STATIONS_TEST._hub(STATIONS_TEST._rich_profile()))


static func _eye_distance(stations: HubStations, id: String) -> float:
	var room: Node = stations.get_parent()
	return HubScreenMeasure.in_space_of(stations.screen(id), room).origin.length()


func test_every_word_reads_from_the_seat() -> String:
	var stations: HubStations = _open()
	var room: HubRoom = stations.get_parent() as HubRoom
	var look: Dictionary = HubScreenLook.load_file()
	var worst: Dictionary = {"deg": INF, "px": INF, "contrast": INF, "text": "", "where": ""}
	var result: String = CHECK.judge_view(room, stations, look, "choosing", worst)
	for id: String in stations.ids:
		if result != "":
			break
		STATIONS_TEST._use(stations, id)
		stations.advance(HubStations.SETTLE_SECONDS)
		result = CHECK.judge_view(room, stations, look, id, worst)
	if result == "" and is_inf(float(worst["px"])):
		result = "no words were measured"
	STATIONS_TEST._free(stations)
	return result


func test_a_small_font_fails_the_size_floor() -> String:
	var look: Dictionary = HubScreenLook.load_file().duplicate()
	look["row_font_size"] = 16.0
	look["focus_forward_m"] = HubPlaces.SCREEN_FORWARD_M  # As at the places.
	var room: HubRoom = HubRoom.new()
	var stations: HubStations = HubStations.new(room, HubPanelLook.load_file(), look)
	room.add_child(stations)
	stations.open(STATIONS_TEST._hub(STATIONS_TEST._rich_profile()))
	stations.update({})
	# The Workbench's and the Crew Quarters' words are their cards' since #1647
	# and #1557, sized by the station template (`test_hub_station_template.gd`);
	# the Crew Quarters' opening line is at the rows' size (#2530).
	STATIONS_TEST._use(stations, "crew")
	stations.advance(HubStations.SETTLE_SECONDS)
	var places: HubPlaces = HubPlaces.load_for(room.spec)
	room.pilot_eye = places.eye(places.index_of("crew"))  # Its board is read from its own place (#3065).
	var worst: Dictionary = {"deg": INF, "px": INF, "contrast": INF, "text": "", "where": ""}
	var problem: String = CHECK.judge_view(room, stations, look, "crew", worst)
	room.free()
	return "" if problem.contains("deg") else "16 px rows pass the size floor: \"%s\"" % problem


func test_the_station_in_use_comes_forward_and_goes_back() -> String:
	var stations: HubStations = _open()
	var look: Dictionary = HubScreenLook.load_file()
	var room: Node3D = stations.get_parent() as Node3D
	var room_at: Transform3D = room.transform
	var stations_at: Transform3D = stations.transform
	var resting: float = _eye_distance(stations, "fit")
	STATIONS_TEST._use(stations, "fit")
	var screen: HubStationScreen = stations.screen("fit")
	var half: int = roundi(float(look["focus_seconds"]) * 0.5 / FRAME)
	for i: int in half:
		stations.advance(FRAME)
	var result: String = ""
	if screen.focus() <= 0.2 or screen.focus() >= 0.8:
		result = "half way through %s s the screen is at %.2f" % [look["focus_seconds"], screen.focus()]
	for i: int in half + 2:
		stations.advance(FRAME)
	var near: float = _eye_distance(stations, "fit")
	if result == "" and not is_equal_approx(screen.focus(), 1.0):
		result = "after %s s the screen is at %.2f" % [look["focus_seconds"], screen.focus()]
	if result == "" and absf(resting - near - float(look["focus_forward_m"])) > 0.01:
		result = "the screen came %.3f m nearer, expected %s" % [resting - near, look["focus_forward_m"]]
	if result == "" and not is_equal_approx(screen.scale.x, float(look["focus_scale"])):
		result = "the screen grew to %.2f, expected %s" % [screen.scale.x, look["focus_scale"]]
	if result == "" and stations.screen("craft").focus() != 0.0:
		result = "a station not in use moved"
	if result == "" and (room.transform != room_at or stations.transform != stations_at):
		result = "the room or the stations moved, not only the screen"  # CMF-8
	STATIONS_TEST._tap(stations, DevMenuModel.LEFT)
	stations.advance(HubStations.SETTLE_SECONDS)
	if result == "" and (screen.focus() != 0.0 or absf(_eye_distance(stations, "fit") - resting) > 0.0001):
		result = "left, the screen stays at %.2f" % screen.focus()
	STATIONS_TEST._free(stations)
	return result


func test_the_choice_is_framed() -> String:
	var stations: HubStations = _open()
	var result: String = ""
	for id: String in stations.ids:
		if CHECK.framed(stations, id) != (id == stations.highlighted_id()):
			result = "while choosing %s, %s is framed: %s" % [stations.highlighted_id(), id, CHECK.framed(stations, id)]
	for i: int in stations.ids.size():  # The hangar door's wall among them (#2753).
		STATIONS_TEST._tap(stations, DevMenuModel.RIGHT)
		if result == "" and not CHECK.framed(stations, stations.highlighted_id()):
			result = "stepped to, %s is not framed" % stations.highlighted_id()
	STATIONS_TEST._use(stations, "crew")
	for id: String in stations.ids:
		if result == "" and CHECK.framed(stations, id) != (id == "crew"):
			result = "with the crew in use, %s is framed: %s" % [id, CHECK.framed(stations, id)]
	STATIONS_TEST._free(stations)
	return result


func test_wrapped_lines_stay_on_the_face_with_the_selection() -> String:
	var hub: HubText = STATIONS_TEST._hub(STATIONS_TEST._rich_profile())
	var stations: HubStations = STATIONS_TEST._open(hub)
	var mark: String = str(HubPanelLook.load_file()["mark_text"])
	var result: String = ""
	for id: String in ["craft", "crew", "fit"]:
		STATIONS_TEST._use(stations, id)
		for i: int in 30:
			var shown: Array[String] = stations.texts().slice(1)
			var lines: int = shown.size() - (1 if stations.reason_text() != "" else 0)
			if result == "" and lines > hub.rows_shown() + 1:
				result = "the %s station shows %d lines, over %d rows and a note" % [id, lines, hub.rows_shown()]
			# A filled picture says the selection on its card in the station template's
			# card box: the bay's (#1555, #1649), the Workbench's (#1556, #1647) and
			# the Crew Quarters' (#1557).
			var picked: HubItemCardView = HubStationList.card_of(stations.view(id))
			var tree: HubTreeView = stations.tree_view(id)
			var crew: HubCrewPicture = HubCrewPicture.of(stations.board_view(id))
			var captioned: bool = (picked != null and not picked.words().is_empty()) \
				or (tree != null and tree.picture.visible and not tree.picture.card.words().is_empty()) \
				or (crew != null and crew.filled and not crew.card.words().is_empty())
			if result == "" and hub.selected_line() > 0 and not captioned and not shown.any(func(line: String) -> bool:
					return line.begins_with(mark)):
				result = "the %s station's selected row is off its face: %s" % [id, shown]
			STATIONS_TEST._tap(stations, DevMenuModel.DOWN)
	STATIONS_TEST._free(stations)
	return result
