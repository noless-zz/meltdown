extends RefCounted

## The m6 `log_billboard` step (#1773, part 6 of #1757; CRW-2, decision
## record 0005): run through the acceptance runner on the real scene, a lost
## run opens the hub in the home base room and the `log_billboard` prop carries
## the whole Logbook, readable from the Logbook's spot, with a picture from
## that spot and one from the seat. Headless, the pictures are noted as
## skipped and never fail the step. With a picture, a board or title of one flat
## colour fails it (#2652). The pilot's own files are never touched.

const PART_PATH: String = "res://acceptance/suites/m6/base.json"
const SUITE_PATH: String = "res://acceptance/suites/m6.json"
const CHECK: GDScript = preload("res://acceptance/checks/log_billboard_check.gd")
## The idle replay, the destroyed screen's fade, the restart and the arrival.
const FRAME_LIMIT: int = 20000


func test_the_check_is_registered_and_the_step_is_in_the_base_part() -> String:
	if not AcceptanceCheckFiles.judges().has(CHECK.CHECK):
		return "no check file judges %s: %s" % [CHECK.CHECK, AcceptanceCheckFiles.problem()]
	if not FileAccess.get_file_as_string(PART_PATH).contains("\"id\": \"%s\"" % CHECK.CHECK):
		return "%s has no step %s" % [PART_PATH, CHECK.CHECK]
	return ""


func test_the_step_finds_the_whole_logbook_on_the_billboard() -> String:
	var runner: AcceptanceRunner = _run()
	var problem: String = ""
	if runner.reports.is_empty() or not runner.reports[0].passed():
		problem = "exit %d: %s" % [runner.exit_code, "\n".join(runner.messages)]
	else:
		var measured: Dictionary = runner.reports[0].steps[0]["measurements"]
		if int(measured.get("gauges", 0)) != ProfileStats.KEYS.size():
			problem = "the step counted %s gauges" % measured.get("gauges", 0)
		for key: String in ["screenshot_spot", "screenshot_seat"]:
			if problem == "" and not measured.has(key):
				problem = "the step saved no %s" % key
			elif problem == "" and DisplayServer.get_name() == "headless" and not str(measured[key]).begins_with("skipped"):
				problem = "a headless run claims a screenshot: %s" % measured[key]
			elif problem == "" and DisplayServer.get_name() == "headless" \
					and not str(measured.get(key.replace("screenshot", "picture"), "")).begins_with("skipped"):
				problem = "a headless run judged a picture: %s" % measured
		if problem == "" and DisplayServer.get_name() == "headless" \
				and not str(runner.reports[0].steps[0]["message"]).contains("the pictures were not judged"):
			problem = "the message hides that no picture was judged: %s" % runner.reports[0].steps[0]["message"]
		if problem == "" and (runner.main.get("hub") as HubWiring).is_open():
			problem = "the check left the hub open"
	_done(runner)
	return problem


## The frames the base is drawn before it is judged (#2652): without them the
## board is photographed before its plates and letters are in place.
func test_the_judge_waits_for_drawn_frames() -> String:
	var frames: AcceptanceFrameHook = AcceptanceFrameHook.new()
	frames.draws = true
	var work: Dictionary = {CHECK.KEY_PROBLEM: "", CHECK.KEY_LEFT: CHECK.SETTLE_FRAMES}
	CHECK._settle(frames, work)
	for drawn: int in CHECK.SETTLE_FRAMES:
		if not frames.still_waiting():
			return "the step stopped waiting after %d of %d drawn frames" % [drawn, CHECK.SETTLE_FRAMES]
		frames.frame_drawn()
	if frames.still_waiting() or int(work[CHECK.KEY_LEFT]) != 0:
		return "after %d drawn frames %d are left" % [CHECK.SETTLE_FRAMES, work[CHECK.KEY_LEFT]]
	return "" if AcceptanceCheckFiles.frame_work().has(CHECK.CHECK) else "the check has no frame work"


## In an XR session the eyes follow the headset, not the pose asked for, so the
## pictures must come from the left-eye mirror, which can be posed.
func test_the_step_gets_the_left_eye_mirror() -> String:
	var step: AcceptanceStep = AcceptanceStep.new()
	step.checks = [CHECK.CHECK] as Array[String]
	return "" if AcceptanceEyeMirror.wanted(step) else "the step gets no mirror to pose"


func test_a_flat_board_or_title_fails_and_a_title_out_of_view_does_not() -> String:
	var lettered: Dictionary = {"seen": 1.0, "stddev": 0.19, "colours": 60, "flat": false}
	var flat: Dictionary = {"seen": 1.0, "stddev": 0.0, "colours": 1, "flat": true}
	var unseen: Dictionary = {"seen": 0.02}
	var cases: Array[Array] = [[lettered, lettered, ""], [flat, flat, "the board is one flat"],
		[lettered, flat, "title is one flat"], [lettered, unseen, ""], [unseen, unseen, "only 2% of the board"]]
	for each: Array in cases:
		var got: String = CHECK.picture_problem({"board": each[0], "title": each[1]})
		if (each[2] == "") != (got == "") or (each[2] != "" and not got.contains(each[2])):
			return "board %s, title %s gave '%s'" % [each[0], each[1], got]
	return ""


func _run() -> AcceptanceRunner:
	var suite: AcceptanceSuite = AcceptanceSuite.load_file(SUITE_PATH)
	var kept: Array[AcceptanceStep] = []
	for found: AcceptanceStep in suite.steps:
		if found.id == CHECK.CHECK:
			kept.append(found)
	suite.steps = kept
	var suites: Array[AcceptanceSuite] = [suite]
	var runner: AcceptanceRunner = AcceptanceRunner.new()
	runner.quit_callback = func(_code: int) -> void: pass
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	main.get_node("XRRig").call("build")
	main.call("_ready")
	runner.setup(main, suites, null)
	var frames: int = 0
	while not runner.finished and frames < FRAME_LIMIT:
		runner.process_frame()
		frames += 1
	return runner


func _done(runner: AcceptanceRunner) -> void:
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	if runner.main != null:
		runner.main.free()
	runner.free()
