extends RefCounted

## The Logbook as one big static billboard on the base's wall (#1773, part 6
## of #1757; CRW-2, ARC-3): it hangs on the `log_billboard` prop sized to its
## face, shows every counter's gauge and figures at once with nothing selected,
## reads the Logbook's gauges (#1558; the only place they hang since #1827), stays the same whatever
## the stick and A do, and its smallest letters read at #1359's least angle
## from the billboard's reading spot (the Logbook's old place, #2529).

const Stations: GDScript = preload("res://tests/test_hub_stations.gd")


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


static func _labels(spot: Node) -> Array[String]:
	var out: Array[String] = []
	for found: Node in spot.find_children("*", "Label3D", true, false):
		if (found as Label3D).visible:
			out.append((found as Label3D).text)
	return out


## Where the billboard is read: the Logbook's place until its station went
## (#2529), kept in the places file as the billboard's reading spot.
static func _logbook_eye(room: HubRoom) -> Vector3:
	return HubPlaces.load_for(room.spec).billboard_eye()  # The eye keeps the seat's height.


func test_the_board_hangs_on_the_billboard_prop_facing_the_room_at_its_size() -> String:
	var stations: HubStations = Stations._open(Stations._hub(_flown()))
	var board: HubLogBillboard = stations.billboard
	var room: HubRoom = stations.room()
	var result: String = ""
	var size: Vector3 = Vector3.ZERO
	for prop: Dictionary in room.spec.props:
		if prop["id"] == HubLogBillboard.PROP:
			size = prop["size"]
	if board == null:
		result = "the stations drew no billboard"
	elif board.get_parent() != room.get_node_or_null("Prop_%s" % HubLogBillboard.PROP):
		result = "the billboard hangs on %s" % board.get_parent()
	elif board.face_m.x < size.z or board.face_m.y < size.y:  # Grown past the prop to read from the places (#2589).
		result = "the face is %s, smaller than the prop's face %s" % [board.face_m, Vector2(size.z, size.y)]
	else:
		var at: Transform3D = HubScreenMeasure.in_space_of(board, room)
		var out: Vector3 = at.basis.z.normalized()
		if out.dot(_logbook_eye(room) - at.origin) <= 0.0:
			result = "the face turns away from the Logbook's spot"
		elif absf(at.origin.x - (room.get_node("Prop_%s" % HubLogBillboard.PROP) as Node3D).position.x) < size.x * 0.5:
			result = "the face is inside the board"
	if result == "":
		result = board.problem(room, _logbook_eye(room))
	Stations._free(stations)
	return result


func test_every_counter_with_its_figures_and_parts_is_on_the_one_face() -> String:
	var hub: HubText = Stations._hub(_flown())
	var stations: HubStations = Stations._open(hub)
	var board: HubLogBillboard = stations.billboard
	var captions: Dictionary[String, String] = hub.model.config.boards.log_captions
	var counts: Dictionary = hub.model.stats()
	var parts: Dictionary[String, String] = {"runs_won": "2 of 8 runs", "runs_lost": "6 of 8 runs"}
	var gauges: Array[Node3D] = board.gauges()
	var result: String = ""
	if gauges.size() != ProfileStats.KEYS.size():
		result = "the board shows %d gauges, the Logbook has %d counters" % [gauges.size(), ProfileStats.KEYS.size()]
	elif _labels(board).is_empty() or _labels(board)[0] != hub.model.page_title(HubConfig.STATS):
		result = "the board's title reads %s" % [_labels(board)]
	for i: int in gauges.size():
		if result != "":
			break
		var key: String = ProfileStats.KEYS[i]
		var said: Array[String] = [str(counts[key]), captions[key]]
		if parts.has(key):
			said.append(parts[key])
		if _labels(gauges[i]) != said:
			result = "%s reads %s, expected %s" % [key, _labels(gauges[i]), said]
		elif gauges[i].get_node_or_null(HubLogFigure.ICON) == null:
			result = "%s has no icon" % key
		elif gauges[i].get_node_or_null(HubLogFigure.SELECTED) != null:
			result = "%s is framed as selected on a board where nothing is selected" % key
		elif (gauges[i].get_node_or_null("Track") != null) != parts.has(key):
			result = "%s's bar: %s" % [key, gauges[i].get_children()]
	if result == "" and board.get_node_or_null("%s/%s" % [HubLogBillboard.FACE, HubLogBillboard.NOTE]) != null:
		result = "a flown logbook still shows the empty note"
	Stations._free(stations)
	return result


func test_it_reads_every_counter_with_its_part_of_a_whole() -> String:
	var hub: HubText = Stations._hub(_flown())
	var data: Dictionary = hub.log_board()
	var figures: Array[Dictionary] = HubLogFigures.figures(hub.model, "")
	if data["kind"] != "log_billboard" or data["items"].size() != figures.size():
		return "the board's data: %s" % data
	for i: int in figures.size():
		var item: Dictionary = data["items"][i]
		for key: String in ["id", "icon", "figure", "caption", "fill"]:
			if item[key] != figures[i][key]:
				return "%s's %s is %s, the gauges' %s" % [item["id"], key, item[key], figures[i][key]]
		var key: String = str(item["id"]).trim_prefix(HubBoard.STATS_PREFIX)
		var whole: String = str(hub.model.config.boards.log_bars.get(key, ""))
		var said: String = "" if whole == "" else hub.model.config.words.row("stats_part",
			{"count": int(hub.model.stats()[key]), "amount": int(hub.model.stats()[whole])})
		if item["part"] != said:
			return "%s's part reads \"%s\", expected \"%s\"" % [item["id"], item["part"], said]
	return "" if data["note"] == "" else "a flown logbook has the note \"%s\"" % data["note"]


func test_an_empty_logbook_says_how_to_fill_it() -> String:
	var hub: HubText = Stations._hub(Profile.new())
	var stations: HubStations = Stations._open(hub)
	var note: Label3D = stations.billboard.get_node_or_null("%s/%s" % [HubLogBillboard.FACE, HubLogBillboard.NOTE]) as Label3D
	var wanted: String = hub.model.config.words.row("stats_empty")
	var result: String = ""
	if note == null or note.text != wanted:
		result = "the empty board's note reads %s, expected \"%s\"" % [note.text if note != null else "nothing", wanted]
	elif stations.billboard.gauges().size() != ProfileStats.KEYS.size():
		result = "an empty logbook drew %d gauges" % stations.billboard.gauges().size()
	elif stations.billboard.problem(stations.room(), _logbook_eye(stations.room())) != "":
		result = stations.billboard.problem(stations.room(), _logbook_eye(stations.room()))
	Stations._free(stations)
	return result


func test_the_stick_and_a_change_nothing_on_the_board() -> String:
	var hub: HubText = Stations._hub(_flown())
	var stations: HubStations = Stations._open(hub)
	var before: Dictionary = stations.billboard.shown.duplicate(true)
	var first: Node = stations.billboard.gauges()[0]
	var result: String = ""
	Stations._use(stations, HubBoard.CREW_STATION)
	for action: String in [DevMenuModel.DOWN, DevMenuModel.DOWN, DevMenuModel.UP, DevMenuModel.CONFIRM, DevMenuModel.LEFT,
			DevMenuModel.RIGHT, DevMenuModel.RIGHT]:
		Stations._tap(stations, action)
		if stations.billboard.shown != before or not is_instance_valid(first) or not stations.billboard.visible:
			result = "after %s the board changed" % action
			break
	Stations._use(stations, "craft")
	if result == "" and (stations.billboard.shown != before or not is_instance_valid(first)):
		result = "with the Workbench in use the board changed"
	Stations._free(stations)
	return result


func test_the_smallest_letters_read_from_the_logbook_spot_and_not_from_far_off() -> String:
	var stations: HubStations = Stations._open(Stations._hub(_flown()))
	var room: HubRoom = stations.room()
	var board: HubLogBillboard = stations.billboard
	var screen: Dictionary = HubScreenLook.load_file()
	var eye: Vector3 = _logbook_eye(room)
	var smallest: float = INF
	for size: Dictionary in board.label_sizes(room, eye):
		smallest = minf(smallest, float(size["deg"]))
	print("  log billboard: smallest letters %.2f° from the Logbook's spot, #1359 asks %.2f°" % [smallest,
		screen["min_text_deg"]])
	var result: String = board.problem(room, eye)
	if result == "" and smallest < float(screen["min_text_deg"]):
		result = "the smallest letters read %.2f°" % smallest
	var screen_look: Dictionary = HubScreenLook.load_file()
	for seen: Dictionary in HubScreenMeasure.label_sizes(room, room, screen_look["cap_height_ratio"],
			screen_look["vertical_fov_deg"], screen_look["eye_height_px"]):
		if result == "" and board.is_ancestor_of(seen["node"]):
			result = "the seat's measure takes the board's \"%s\", read from the Logbook's spot" % seen["text"]
	var far: Vector3 = eye + (eye - HubScreenMeasure.in_space_of(board, room).origin).normalized() * 12.0
	if result == "" and board.problem(room, far) == "":
		result = "the check passes the board read from 12 m further off"
	Stations._free(stations)
	return result


func test_a_faulty_look_file_is_refused_with_its_key() -> String:
	var good: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(HubLogBillboardLook.DEFAULT_FILE))
	if HubLogBillboardLook.parse(JSON.stringify(good)).has("error"):
		return "the shipped look is refused: %s" % HubLogBillboardLook.parse(JSON.stringify(good))
	var cases: Dictionary[String, Array] = {
		"missing": ["margin_m", null, "missing key \"margin_m\""],
		"bool": ["columns", true, "\"columns\" must be a number"],
		"range": ["pixel_size", 0.5, "\"pixel_size\" is 0.5"],
		"whole": ["part_font_size", 20.5, "\"part_font_size\" must be a whole number"],
		"face": ["face_width_m", 5.0, "\"face_width_m\" is 5"],
	}
	for case: String in cases:
		var data: Dictionary = good.duplicate()
		if cases[case][1] == null:
			data.erase(cases[case][0])
		else:
			data[cases[case][0]] = cases[case][1]
		var error: String = str(HubLogBillboardLook.parse(JSON.stringify(data)).get("error", ""))
		if not error.begins_with(str(cases[case][2])):
			return "%s: the error reads \"%s\"" % [case, error]
	return ""


func test_a_room_without_the_prop_has_no_board_and_the_stations_still_work() -> String:
	if HubLogBillboard.on(null, HubIcons.load_file(), HubScreenLook.load_file()) != null:
		return "a missing room got a billboard"
	HubLogBillboard.draw_from(null, Stations._hub(_flown()))  # Must not fail.
	var board: HubLogBillboard = HubLogBillboard.new(HubIcons.load_file(), HubScreenLook.load_file(),
		HubLogBillboardLook.FALLBACK, 1)
	HubLogBillboard.draw_from(board, RefCounted.new())  # A hub text without `log_board` draws nothing.
	var drawn: bool = not board.shown.is_empty()
	board.free()
	return "a hub without log_board drew %s" % drawn if drawn else ""
