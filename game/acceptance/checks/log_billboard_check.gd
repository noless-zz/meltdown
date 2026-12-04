extends RefCounted

## The `log_billboard` check (#1773, part 6 of #1757; CRW-2, ARC-3, decision
## record 0005), lane-b's file under `acceptance/checks/`. In
## `suites/m6/base.json`:
##
##     {"id": "log_billboard", "run": 12345, "replay": "res://...craft_and_fit_idle.replay",
##      "profile": "res://acceptance/fittings/hub_boards_profile.json",
##      "checks": ["no_script_errors", "log_billboard"]}
##
## After the replay the hub opens on the run with the profile (six runs, two
## won) and fitting in scratch files, as `logbook_look_check.gd` does, and the
## arrival fade is waited out. With no station taken into use, the room's
## `log_billboard` prop must carry the Logbook: one gauge per counter, each
## reading the hub text's `log_board()` number and caption, nothing selected,
## and every letter on it at least #1359's least angle and pixels from the
## Logbook's standing spot (`HubLogBillboard.problem`). Two frames are saved
## beside the replay screenshots: `<step id>_spot.png` from the Logbook's spot
## and `<step id>_seat.png` from the seat, both looking at the board (skipped
## on a headless display, never failing the step). Whether it reads at a
## glance stays a headset check.

const CHECK: String = "log_billboard"
const ROOM_CHECK: GDScript = preload("res://acceptance/checks/hub_room_check.gd")
const LAYOUT_CHECK: GDScript = preload("res://acceptance/checks/base_layout_check.gd")
const PROFILE_FILE: String = "user://meltdown_acceptance_log_billboard_profile.json"
const FITTING_FILE: String = "user://meltdown_acceptance_log_billboard_fitting.json"


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func _judge(step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	if not runner.flown():
		return [AcceptanceReport.RESULT_FAIL, "no replay was flown"]
	var main: Node = runner.main
	var level_start: LevelStart = main.get("level_start") as LevelStart
	var hub: HubWiring = main.get("hub") as HubWiring
	if level_start == null or hub == null or level_start.run == null or not level_start.run.active():
		return [AcceptanceReport.RESULT_FAIL, "the scene flies no run"]
	_remove_scratch()
	level_start.run.store = ProfileStore.new(PROFILE_FILE)
	level_start.run.ship.fittings = FittingStore.new(FITTING_FILE)
	var verdict: Array = [AcceptanceReport.RESULT_FAIL, "the hub did not open"]
	if hub.open_for(level_start.run):
		var arrival: String = ROOM_CHECK.wait_for_arrival(main, hub)
		verdict = judge_board(runner, step.id, hub, measurements) if arrival == "" \
			else [AcceptanceReport.RESULT_FAIL, arrival]
	if hub.is_open():
		hub.close()
	_remove_scratch()
	return verdict


## Whether the open base's billboard carries the whole Logbook, readable from
## the Logbook's spot, saving the two frames; [result, message].
static func judge_board(runner: AcceptanceRunner, step_id: String, hub: HubWiring, measurements: Dictionary) -> Array:
	if hub.stations == null or hub.stations.billboard == null:
		return [AcceptanceReport.RESULT_FAIL, "the base has no Logbook billboard"]
	var board: HubLogBillboard = hub.stations.billboard
	var room: HubRoom = hub.room
	var data: Dictionary = hub.text.log_board()
	var gauges: Array[Node3D] = board.gauges()
	measurements["face_m"] = [snappedf(board.face_m.x, 0.01), snappedf(board.face_m.y, 0.01)]
	measurements["gauges"] = gauges.size()
	if gauges.size() != ProfileStats.KEYS.size() or gauges.size() != (data["items"] as Array).size():
		return [AcceptanceReport.RESULT_FAIL, "the board shows %d gauges for %d counters" % [gauges.size(),
			ProfileStats.KEYS.size()]]
	for i: int in gauges.size():
		var item: Dictionary = data["items"][i]
		var figure: Label3D = gauges[i].get_node_or_null(HubLogFigure.FIGURE) as Label3D
		var caption: Label3D = gauges[i].get_node_or_null(HubLogFigure.CAPTION) as Label3D
		if figure == null or caption == null or figure.text != item["figure"] or caption.text != item["caption"]:
			return [AcceptanceReport.RESULT_FAIL, "gauge %d does not read %s %s" % [i, item["figure"], item["caption"]]]
		if gauges[i].get_node_or_null(HubLogFigure.SELECTED) != null:
			return [AcceptanceReport.RESULT_FAIL, "gauge %d is framed as selected" % i]
	var places: HubPlaces = HubPlaces.load_for(room.spec)
	if places.error != "" or places.index_of(HubBoard.LOG_STATION) < 0:
		return [AcceptanceReport.RESULT_FAIL, "the Logbook has no place: %s" % places.error]
	var spot: Vector2 = places.places[places.index_of(HubBoard.LOG_STATION)]["spot"]
	var eye: Vector3 = Vector3(spot.x, 0.0, spot.y)
	var smallest: float = INF
	for size: Dictionary in board.label_sizes(room, eye):
		smallest = minf(smallest, float(size["deg"]))
	measurements["smallest_text_deg"] = snappedf(smallest, 0.01)
	var centre: Vector3 = HubScreenMeasure.in_space_of(board, room).origin
	measurements["screenshot_spot"] = LAYOUT_CHECK._view(runner, room, "%s_spot" % step_id, eye, centre)
	measurements["screenshot_seat"] = LAYOUT_CHECK._view(runner, room, "%s_seat" % step_id, Vector3.ZERO, centre)
	var problem: String = board.problem(room, eye)
	if problem != "":
		return [AcceptanceReport.RESULT_FAIL, problem]
	return [AcceptanceReport.RESULT_PASS, "the billboard shows %d gauges on its %.1f by %.1f m face; smallest letters %.2f°" %
		[gauges.size(), board.face_m.x, board.face_m.y, smallest]]


static func _remove_scratch() -> void:
	for path: String in [PROFILE_FILE, FITTING_FILE]:
		for each: String in [path, SafeFileWrite.temp_path(path)]:
			if FileAccess.file_exists(each):
				DirAccess.remove_absolute(each)
