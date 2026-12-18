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
## scratch files, as `log_billboard_check.gd` does, and the arrival fade is
## waited out. The Logbook billboard's smallest letters must read at #1359's
## least angle and pixels from the seat and from every place preset 1 hops to,
## and from the seat the board must cover no station console, station sign or
## the tavern doorway (`HubLogBillboardReading`, the unit tests' measure). The
## smallest angle from each is kept as a measurement, and one frame from the
## seat looking at the board is saved as `<step id>_seat.png` (skipped on a
## headless display, never failing the step).

const CHECK: String = "log_billboard_reading"
const BOARD_CHECK: GDScript = preload("res://acceptance/checks/log_billboard_check.gd")
const ROOM_CHECK: GDScript = preload("res://acceptance/checks/hub_room_check.gd")
const LAYOUT_CHECK: GDScript = preload("res://acceptance/checks/base_layout_check.gd")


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
	BOARD_CHECK._remove_scratch()
	level_start.run.store = ProfileStore.new(BOARD_CHECK.PROFILE_FILE)
	level_start.run.ship.fittings = FittingStore.new(BOARD_CHECK.FITTING_FILE)
	var verdict: Array = [AcceptanceReport.RESULT_FAIL, "the hub did not open"]
	if hub.open_for(level_start.run):
		var arrival: String = ROOM_CHECK.wait_for_arrival(main, hub)
		verdict = judge_reading(runner, step.id, hub, measurements) if arrival == "" \
			else [AcceptanceReport.RESULT_FAIL, arrival]
	if hub.is_open():
		hub.close()
	BOARD_CHECK._remove_scratch()
	return verdict


## Whether the open base's billboard reads from the seat and every place and
## covers nothing from the seat, saving the seat's frame; [result, message].
static func judge_reading(runner: AcceptanceRunner, step_id: String, hub: HubWiring, measurements: Dictionary) -> Array:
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
	var centre: Vector3 = HubScreenMeasure.in_space_of(board.get_node(HubLogBillboard.FACE) as Node3D, room).origin
	measurements["screenshot_seat"] = LAYOUT_CHECK._view(runner, room, "%s_seat" % step_id, Vector3.ZERO, centre)
	var problem: String = HubLogBillboardReading.problem(board, room, places, HubScreenLook.load_file())
	if problem == "":
		problem = HubLogBillboardReading.covered(board, room)
	if problem != "":
		return [AcceptanceReport.RESULT_FAIL, problem]
	var least: float = INF
	for name: String in smallest:
		least = minf(least, float(smallest[name]))
	return [AcceptanceReport.RESULT_PASS, "the billboard reads from the seat and %d places, smallest letters %.2f°" %
		[places.places.size(), least]]
