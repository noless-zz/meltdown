extends RefCounted

## The `log_billboard_reading` check (#2589; CRW-2, CMF-6, decision record
## 0005), lane-a's file under `acceptance/checks/`. In `suites/m6/base.json`:
##
##     {"id": "log_billboard_reading", "run": 12345, "preset": 1,
##      "replay": "res://...craft_and_fit_idle.replay",
##      "profile": "res://acceptance/fittings/hub_boards_profile.json",
##      "checks": ["no_script_errors", "log_billboard_reading"]}
##
## After the replay the hub opens on the run with the profile and fitting in
## scratch files and is drawn for a few frames, as `log_billboard_check.gd` does
## (`AcceptanceDrawnBase`, #2687). The Logbook billboard's smallest letters must
## read at #1359's least angle and pixels from the seat and from every place preset 1 hops to,
## and from the seat the board must cover no station console, station sign or
## the tavern doorway (`HubLogBillboardReading`, the unit tests' measure). The
## smallest angle from each is kept as a measurement, and one frame from the
## seat looking at the board is saved as `<step id>_seat.png`; the board and its
## title must not be one flat colour in it (`AcceptanceBoardShot`). Where no
## picture can be taken (a headless display, or an XR session, where this step
## has no left-eye mirror) that is said and does not fail the step.

const CHECK: String = "log_billboard_reading"
const BOARD_CHECK: GDScript = preload("res://acceptance/checks/log_billboard_check.gd")


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func frame_work() -> Dictionary[String, Callable]:
	return {CHECK: _start}


static func _start(_step: AcceptanceStep, runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> void:
	AcceptanceDrawnBase.open(CHECK, runner, frames, BOARD_CHECK.PROFILE_FILE, BOARD_CHECK.FITTING_FILE).run(frames)


static func _judge(step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	var problem: String = AcceptanceDrawnBase.problem_for(CHECK, runner)
	if problem != "":
		return [AcceptanceReport.RESULT_FAIL, problem]
	return judge_reading(runner, step.id, AcceptanceDrawnBase.of(CHECK, runner), measurements)


## Whether the open base's billboard reads from the seat and every place and
## covers nothing from the seat, saving the seat's frame; [result, message].
static func judge_reading(runner: AcceptanceRunner, step_id: String, base: AcceptanceDrawnBase, measurements: Dictionary) -> Array:
	var hub: HubWiring = base.hub
	if hub.stations == null or hub.stations.billboard == null:
		return [AcceptanceReport.RESULT_FAIL, "the base has no Logbook billboard"]
	var board: HubLogBillboard = hub.stations.billboard
	var room: HubRoom = hub.room
	var places: HubPlaces = HubPlaces.load_for(room.spec)
	if places.error != "" or places.places.is_empty():
		return [AcceptanceReport.RESULT_FAIL, "the base has no places: %s" % places.error]
	measurements["face_m"] = [snappedf(board.face_m.x, 0.01), snappedf(board.face_m.y, 0.01)]
	var table: Dictionary = HubLogBillboardReading.table(board, room, places)
	var smallest: Dictionary = {}
	for name: String in table:
		smallest[name] = snappedf(float((table[name] as Dictionary).get("deg", 0.0)), 0.01)
	measurements["smallest_text_deg"] = smallest
	var seen: String = base.note_shot("seat",
		BOARD_CHECK.picture(runner, room, board, "%s_seat" % step_id, Vector3.ZERO))
	measurements.merge(base.measured)
	var problem: String = HubLogBillboardReading.problem(board, room, places, HubScreenLook.load_file())
	if problem == "":
		problem = HubLogBillboardReading.covered(board, room)
	if problem == "" and seen != "":
		problem = "from the seat, %s" % seen
	if problem != "":
		return [AcceptanceReport.RESULT_FAIL, problem]
	var least: float = INF
	for name: String in smallest:
		least = minf(least, float(smallest[name]))
	return [AcceptanceReport.RESULT_PASS, "the billboard reads from the seat and %d places, smallest letters %.2f°%s" %
		[places.places.size(), least, base.unjudged]]
