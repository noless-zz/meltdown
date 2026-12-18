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
## The hub is opened as frame work (`AcceptanceFrameHook`), a few drawn frames
## before the judge (#2652). Opened and photographed inside one frame, the board
## was a black shape: a moved node's place reaches the renderer only when the
## frame ends, so the words' plates were still 1 m cubes over the whole board,
## and a `Label3D` builds its letters in a call deferred to the frame's end. The
## pilot never saw it, because the game draws the room over many frames.
##
## Two frames are saved beside the replay screenshots: `<step id>_spot.png` from that spot
## and `<step id>_seat.png` from the seat, both looking at the board's face. In
## each, the face and its title must not be one flat colour
## (`AcceptanceBoardPicture`). In an XR session they are the left-eye mirror's,
## since the eyes follow the headset and not the pose asked for. Where no
## picture can be taken (a headless display) that part is reported as skipped
## and does not fail the step. Whether it reads at a glance stays a headset check.

const CHECK: String = "log_billboard"
const ROOM_CHECK: GDScript = preload("res://acceptance/checks/hub_room_check.gd")
const LAYOUT_CHECK: GDScript = preload("res://acceptance/checks/base_layout_check.gd")
## Frames drawn with the hub open before the pictures; one settles the room, the second is slack.
const SETTLE_FRAMES: int = 2
const KEY_PROBLEM: String = "problem"
const KEY_LEFT: String = "frames_left"
const PROFILE_FILE: String = "user://meltdown_acceptance_log_billboard_profile.json"
const FITTING_FILE: String = "user://meltdown_acceptance_log_billboard_fitting.json"


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func frame_work() -> Dictionary[String, Callable]:
	return {CHECK: _start}


## Opens the hub on scratch files, waits out the arrival and then the settling
## frames; what went wrong is left for the judge. The hub closes as the step ends.
static func _start(_step: AcceptanceStep, runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> void:
	var work: Dictionary = {KEY_PROBLEM: "", KEY_LEFT: SETTLE_FRAMES}
	frames.results[CHECK] = work
	if not runner.flown():
		work[KEY_PROBLEM] = "no replay was flown"
		return
	var main: Node = runner.main
	var level_start: LevelStart = main.get("level_start") as LevelStart
	var hub: HubWiring = main.get("hub") as HubWiring
	if level_start == null or hub == null or level_start.run == null or not level_start.run.active():
		work[KEY_PROBLEM] = "the scene flies no run"
		return
	_remove_scratch()
	level_start.run.store = ProfileStore.new(PROFILE_FILE)
	level_start.run.ship.fittings = FittingStore.new(FITTING_FILE)
	frames.on_end(func() -> void:
		if hub.is_open():
			hub.close()
		_remove_scratch())
	if not hub.open_for(level_start.run):
		work[KEY_PROBLEM] = "the hub did not open"
		return
	work[KEY_PROBLEM] = ROOM_CHECK.wait_for_arrival(main, hub)
	if work[KEY_PROBLEM] == "":
		_settle(frames, work)


static func _settle(frames: AcceptanceFrameHook, work: Dictionary) -> void:
	frames.next_drawn_frame(func(_drawn: bool, _usec: int) -> void:
		work[KEY_LEFT] = int(work[KEY_LEFT]) - 1
		if int(work[KEY_LEFT]) > 0:
			_settle(frames, work))


static func _judge(step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	var hook: AcceptanceFrameHook = runner.frame_hook()
	if hook == null or not hook.results.has(CHECK):
		return [AcceptanceReport.RESULT_FAIL, "the hub was not opened: the check's frame work did not run"]
	var work: Dictionary = hook.results[CHECK]
	if work[KEY_PROBLEM] != "":
		return [AcceptanceReport.RESULT_FAIL, work[KEY_PROBLEM]]
	if int(work[KEY_LEFT]) > 0:
		return [AcceptanceReport.RESULT_FAIL, "the base was not drawn before it was judged"]
	return judge_board(runner, step.id, runner.main.get("hub") as HubWiring, measurements)


## Whether the open base's billboard carries the whole Logbook, readable from
## its reading spot, saving the two frames; [result, message].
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
	if places.error != "" or not places.has_billboard_spot:
		return [AcceptanceReport.RESULT_FAIL, "the billboard has no reading spot: %s" % places.error]
	var eye: Vector3 = places.billboard_eye()
	var smallest: float = INF
	for size: Dictionary in board.label_sizes(room, eye):
		smallest = minf(smallest, float(size["deg"]))
	measurements["smallest_text_deg"] = snappedf(smallest, 0.01)
	var problem: String = board.problem(room, eye)
	var skipped: String = ""
	for view: Array in [["spot", eye], ["seat", Vector3.ZERO]]:
		var shot: Dictionary = _picture(runner, room, board, "%s_%s" % [step_id, view[0]], view[1])
		measurements["screenshot_%s" % view[0]] = shot["shot"]
		measurements["picture_%s" % view[0]] = shot["parts"] if shot.has("parts") else shot["shot"]
		if shot.has("parts"):
			var seen: String = picture_problem(shot["parts"])
			problem = "from the %s, %s" % [view[0], seen] if problem == "" and seen != "" else problem
		else:
			skipped = "; the pictures were not judged (%s)" % shot["shot"]
	if problem != "":
		return [AcceptanceReport.RESULT_FAIL, problem]
	return [AcceptanceReport.RESULT_PASS, "the billboard shows %d gauges on its %.1f by %.1f m face; smallest letters %.2f°%s" %
		[gauges.size(), board.face_m.x, board.face_m.y, smallest, skipped]]


## What is wrong with the board in a picture whose parts measure as `parts`
## ({"board", "title"}, each `AcceptanceBoardPicture.measure`'s), or "". The
## title holds letters and nothing else, so it fails when only they are missing;
## the spot is so close that a narrow view may cut it off, and then it is not judged.
static func picture_problem(parts: Dictionary) -> String:
	var problem: String = AcceptanceBoardPicture.problem("the board", parts["board"])
	if problem == "" and (parts["title"] as Dictionary).has("flat"):
		problem = AcceptanceBoardPicture.problem("the board's title", parts["title"])
	return problem


## `image`'s parts of `board` as drawn by `view` (`AcceptanceWallView.drawn_with`).
static func measure_parts(image: Image, view: Dictionary, board: HubLogBillboard) -> Dictionary:
	var face: Node3D = board.get_node(HubLogBillboard.FACE) as Node3D
	var title: Label3D = face.get_node(HubLogBillboard.TITLE) as Label3D
	var line: Vector3 = title.get_aabb().size
	var limits: AcceptanceViewFlatCheck = AcceptanceViewFlatCheck.from_file()
	var areas: Dictionary[String, Rect2] = {
		"board": Rect2(-board.face_m * 0.5, board.face_m),
		"title": Rect2(Vector2(title.position.x - line.x * 0.5, title.position.y - line.y * 0.5), Vector2(line.x, line.y))}
	var parts: Dictionary = {}
	for part: String in areas:
		parts[part] = AcceptanceBoardPicture.measure(
			AcceptanceBoardPicture.colours(image, view, face.global_transform, areas[part]), limits)
	return parts


## Draws the board from `eye` (room space), saves it as `shot_name`.png and
## measures it: {"shot" (the path, or why there is none), "parts" (only with a
## picture)}. The camera is put back after it.
static func _picture(runner: AcceptanceRunner, room: HubRoom, board: HubLogBillboard, shot_name: String,
		eye: Vector3) -> Dictionary:
	if not AcceptanceFrameHook.draws_here():
		return {"shot": "skipped: headless display, nothing is drawn"}
	var camera: Camera3D = room.get_viewport().get_camera_3d() if room.is_inside_tree() else null
	if camera == null:
		return {"shot": "skipped: no camera draws the room"}
	var face: Node3D = board.get_node(HubLogBillboard.FACE) as Node3D
	var pose: Transform3D = Transform3D(Basis(), room.to_global(eye)).looking_at(face.global_position)
	var saved_fov: float = camera.fov
	RenderingServer.camera_set_transform(camera.get_camera_rid(), pose)
	AcceptanceEyeImage.pose_mirror(camera, pose)
	camera.fov = LAYOUT_CHECK.WIDE_FOV_DEG
	RenderingServer.force_draw(true, 0.0)
	var got: Variant = runner.screenshots.picture()["got"]
	var shot: Dictionary = {"shot": "skipped: %s" % str(got)}
	if got is Image:
		shot = {"shot": _save(runner, shot_name, got as Image),
			"parts": measure_parts(got as Image, AcceptanceWallView.drawn_with(camera, pose, got as Image), board)}
	RenderingServer.camera_set_transform(camera.get_camera_rid(), camera.global_transform)
	AcceptanceEyeImage.pose_mirror(camera, camera.global_transform)
	camera.fov = saved_fov
	return shot


static func _save(runner: AcceptanceRunner, shot_name: String, image: Image) -> String:
	var folder: String = runner.screenshots.dir.path_join(LAYOUT_CHECK.SHOT_FOLDER)
	DirAccess.make_dir_recursive_absolute(folder)
	var path: String = folder.path_join("%s.png" % shot_name)
	var error: Error = image.save_png(path)
	return path if error == OK else "skipped: cannot write %s: %s" % [path, error_string(error)]


static func _remove_scratch() -> void:
	for path: String in [PROFILE_FILE, FITTING_FILE]:
		for each: String in [path, SafeFileWrite.temp_path(path)]:
			if FileAccess.file_exists(each):
				DirAccess.remove_absolute(each)
