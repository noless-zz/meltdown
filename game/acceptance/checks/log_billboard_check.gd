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
## won) and fitting in scratch files, as `hub_boards_check.gd` does, and the
## arrival fade is waited out. With no station taken into use, the room's
## `log_billboard` prop must carry the Logbook: one gauge per counter, each
## reading the hub text's `log_board()` number and caption, nothing selected,
## and every letter on it at least #1359's least angle and pixels from the
## billboard's reading spot (`HubPlaces.billboard_spot`, where the Logbook's
## place stood before #2529 removed its station; `HubLogBillboard.problem`).
##
## The hub is opened as frame work, a few drawn frames before the judge
## (`AcceptanceDrawnBase`, #2652): opened and photographed inside one frame, the
## board was a black shape.
##
## Two frames are saved beside the replay screenshots: `<step id>_spot.png` from that spot
## and `<step id>_seat.png` from the seat, both looking at the board's face. In
## each, the face and its title must not be one flat colour
## (`AcceptanceBoardShot`). In an XR session they are the left-eye mirror's,
## since the eyes follow the headset and not the pose asked for. Where no
## picture can be taken (a headless display) that part is reported as skipped
## and does not fail the step. Whether it reads at a glance stays a headset check.

const CHECK: String = "log_billboard"
const LAYOUT_CHECK: GDScript = preload("res://acceptance/checks/base_layout_check.gd")
const PROFILE_FILE: String = "user://meltdown_acceptance_log_billboard_profile.json"
const FITTING_FILE: String = "user://meltdown_acceptance_log_billboard_fitting.json"


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func frame_work() -> Dictionary[String, Callable]:
	return {CHECK: _start}


static func _start(_step: AcceptanceStep, runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> void:
	AcceptanceDrawnBase.open(CHECK, runner, frames, PROFILE_FILE, FITTING_FILE).run(frames)


static func _judge(step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	var problem: String = AcceptanceDrawnBase.problem_for(CHECK, runner)
	if problem != "":
		return [AcceptanceReport.RESULT_FAIL, problem]
	return judge_board(runner, step.id, AcceptanceDrawnBase.of(CHECK, runner), measurements)


## Whether the open base's billboard carries the whole Logbook, readable from
## its reading spot, saving the two frames; [result, message].
static func judge_board(runner: AcceptanceRunner, step_id: String, base: AcceptanceDrawnBase, measurements: Dictionary) -> Array:
	var hub: HubWiring = base.hub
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
	if places.error != "" or not places.has_billboard_spot:
		return [AcceptanceReport.RESULT_FAIL, "the billboard has no reading spot: %s" % places.error]
	var eye: Vector3 = places.billboard_eye()
	var smallest: float = INF
	for size: Dictionary in board.label_sizes(room, eye):
		smallest = minf(smallest, float(size["deg"]))
	measurements["smallest_text_deg"] = snappedf(smallest, 0.01)
	var problem: String = board.problem(room, eye)
	for view: Array in [["spot", eye], ["seat", Vector3.ZERO]]:
		var seen: String = base.note_shot(view[0], picture(runner, room, board, "%s_%s" % [step_id, view[0]], view[1]))
		problem = "from the %s, %s" % [view[0], seen] if problem == "" and seen != "" else problem
	measurements.merge(base.measured)
	if problem != "":
		return [AcceptanceReport.RESULT_FAIL, problem]
	return [AcceptanceReport.RESULT_PASS, "the billboard shows %d gauges on its %.1f by %.1f m face; smallest letters %.2f°%s" %
		[gauges.size(), board.face_m.x, board.face_m.y, smallest, base.unjudged]]


## Photographs the board from `eye` (room space) as `shot_name`.png and
## measures it (`AcceptanceBoardShot.take`).
static func picture(runner: AcceptanceRunner, room: HubRoom, board: HubLogBillboard, shot_name: String,
		eye: Vector3) -> Dictionary:
	var face: Node3D = board.get_node(HubLogBillboard.FACE) as Node3D
	return AcceptanceBoardShot.take(runner, room,
		runner.screenshots.dir.path_join(LAYOUT_CHECK.SHOT_FOLDER).path_join("%s.png" % shot_name), eye, face,
		board.face_m, face.get_node(HubLogBillboard.TITLE) as Label3D, LAYOUT_CHECK.WIDE_FOV_DEG)
