extends RefCounted

## The m6 `base_station_frames` step (#1537, PRF-1, CRW-2, DEV-6, decision
## record 0005): it is in the base suite, the runner flies it headless and it
## passes on what was made alone, with one build at the Workbench (#1568),
## leaving no scratch files; and its judge
## fails a round that made something anywhere, and a frame over budget only
## where frame times count. It also times the opening, over which the
## stations' pictures are built (#1567), and judges its longest frame on the
## headset only. The build's frames go to the over-budget log (#1993).

const TreeStep: GDScript = preload("res://tests/test_m6_workbench_tree_step.gd")
const Check: GDScript = preload("res://acceptance/checks/base_station_frames_check.gd")
const STEP_ID: String = "base_station_frames"
const NOTHING: Dictionary[String, int] = {"pieces": 0, "meshes": 0, "materials": 0, "textures": 0}


static func _step() -> AcceptanceStep:
	var suites: Array[AcceptanceSuite] = AcceptanceSuite.load_named("m6")
	if suites.size() != 1 or suites[0].error != "":
		return null
	for found: AcceptanceStep in suites[0].steps:
		if found.id == STEP_ID:
			return found
	return null


static func _frames(slow_ms: float) -> Array[Dictionary]:
	var frames: Array[Dictionary] = []
	for station: String in ["crew", "craft"]:
		for moment: String in BaseStationFrames.MOMENTS:
			frames.append({"station": station, "moment": moment, "cycle": 0, "seconds": 0.006})
	frames.append({"station": "craft", "moment": BaseStationFrames.STEP, "cycle": 1, "seconds": slow_ms / 1000.0})
	return frames


func test_the_data_file_reads_and_starts_with_no_frame_allowed_over() -> String:
	var data: Dictionary = BaseStationFrames.load_data()
	if data.has("error"):
		return str(data["error"])
	if int(data["cycles"]) != 2 or int(data["frames_over_allowed"]) != 0:
		return "the step runs %s rounds and allows %s frames over" % [data["cycles"], data["frames_over_allowed"]]
	var path: String = "user://meltdown_test_base_station_frames.json"
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string("{\"cycles\": 2, \"budget_slack_ms\": true}")
	file.close()
	var bad: Dictionary = BaseStationFrames.load_data(path)
	DirAccess.remove_absolute(path)
	return "" if bad.has("error") else "a data file with a missing key and a bool was read as %s" % bad


func test_the_judge_fails_what_was_made_everywhere_and_slow_frames_only_on_the_headset() -> String:
	var data: Dictionary = BaseStationFrames.load_data()
	var measured: Dictionary = {}
	var made: Dictionary[String, int] = NOTHING.duplicate()
	made["pieces"] = 3
	var verdict: Array = Check.judge(_frames(6.0), made, data, 120.0, false, measured)
	if verdict[0] != AcceptanceReport.RESULT_FAIL or not str(verdict[1]).contains("pieces"):
		return "three pieces made off the headset: %s" % [verdict]
	verdict = Check.judge(_frames(40.0), NOTHING, data, 120.0, false, measured)
	if verdict[0] != AcceptanceReport.RESULT_PASS or not str(verdict[1]).contains("not judged here") \
			or measured["times_judged"] or measured["worst_ms"]["craft/step"] != 40.0:
		return "a 40 ms frame off the headset: %s, measured %s" % [verdict, measured]
	verdict = Check.judge(_frames(40.0), NOTHING, data, 120.0, true, measured)
	if verdict[0] != AcceptanceReport.RESULT_FAIL or not str(verdict[1]).contains("craft/step") \
			or measured["frames_over_budget"] != 1:
		return "a 40 ms frame on the headset at 120 Hz: %s, measured %s" % [verdict, measured]
	verdict = Check.judge(_frames(9.0), NOTHING, data, 120.0, true, measured)
	if verdict[0] != AcceptanceReport.RESULT_PASS or measured["budget_ms"] != snappedf(1000.0 / 120.0 + 1.0, 0.01):
		return "a 9 ms frame on the headset at 120 Hz: %s, measured %s" % [verdict, measured]
	verdict = Check.judge(_frames(9.0), NOTHING, data, 90.0, true, measured)
	if verdict[0] != AcceptanceReport.RESULT_PASS:
		return "a 9 ms frame at 90 Hz: %s" % [verdict]
	var none: Array[Dictionary] = []
	verdict = Check.judge(none, NOTHING, data, 90.0, true, measured)
	return "" if verdict[0] == AcceptanceReport.RESULT_FAIL else "no timed frame passed"


func test_the_judge_reports_the_opening_and_fails_a_long_opening_frame_only_on_the_headset() -> String:
	var data: Dictionary = BaseStationFrames.load_data()
	if float(data["opening_slack_ms"]) < 0.0:
		return "the opening's allowance is %s" % data["opening_slack_ms"]
	var allowed_ms: float = 1000.0 / 72.0 + float(data["opening_slack_ms"])
	var smooth: Array[float] = [0.012, 0.013, 0.012]
	var spike: Array[float] = [0.012, (allowed_ms + 5.0) / 1000.0, 0.012]
	var measured: Dictionary = {}
	var verdict: Array = Check.judge(_frames(9.0), NOTHING, data, 72.0, true, measured, smooth)
	if verdict[0] != AcceptanceReport.RESULT_PASS or measured["opening_frames"] != 3 or measured["opening_worst_ms"] != 13.0:
		return "a smooth opening at 72 Hz: %s, measured %s" % [verdict, measured]
	verdict = Check.judge(_frames(9.0), NOTHING, data, 72.0, false, measured, spike)
	if verdict[0] != AcceptanceReport.RESULT_PASS or measured["opening_worst_ms"] != snappedf(allowed_ms + 5.0, 0.01):
		return "a long opening frame off the headset: %s, measured %s" % [verdict, measured]
	verdict = Check.judge(_frames(9.0), NOTHING, data, 72.0, true, measured, spike)
	if verdict[0] != AcceptanceReport.RESULT_FAIL or not str(verdict[1]).contains("opening"):
		return "a long opening frame on the headset: %s" % [verdict]
	return ""


func test_the_runner_passes_the_step_and_leaves_no_scratch_files() -> String:
	var found: AcceptanceStep = _step()
	if found == null:
		return "m6 base has no %s step" % STEP_ID
	if found.checks[-1] != STEP_ID:
		return "the step checks %s" % [found.checks]
	var suite: AcceptanceSuite = AcceptanceSuite.new()
	suite.name = "m6"
	suite.steps.append(found)
	var suites: Array[AcceptanceSuite] = [suite]
	var runner: AcceptanceRunner = AcceptanceRunner.new()
	runner.quit_callback = func(_code: int) -> void: pass
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	main.get_node("XRRig").call("build")
	main.call("_ready")
	runner.setup(main, suites, null)
	var frames: int = 0
	while not runner.finished and frames < TreeStep.FRAME_LIMIT * 4:
		runner.process_frame()
		frames += 1
	var problem: String = ""
	if not runner.finished or runner.exit_code != AcceptanceRunner.EXIT_PASS:
		problem = "exit %d: %s" % [runner.exit_code, "\n".join(runner.messages)]
	else:
		var measured: Dictionary = runner.reports[0].steps[0]["measurements"]
		var worst: Dictionary = measured.get("worst_ms", {})
		var stations: int = int(measured.get("stations", 0))
		if stations != HubRoomSpec.STATION_IDS.size() or measured.get("made") != NOTHING or bool(measured.get("times_judged", true)):
			problem = "the step measured %s" % measured
		elif worst.size() != stations * BaseStationFrames.MOMENTS.size() + 1 or not worst.has("craft/build") \
				or str(measured.get("built", "")) == "":
			problem = "worst frames for %d station moments, not %d with the Workbench's build (built \"%s\"): %s" % [
				worst.size(), stations * BaseStationFrames.MOMENTS.size() + 1, measured.get("built", ""), worst.keys()]
		elif float(measured.get("build_frame_ms", 0.0)) <= 0.0 or not measured.has(AcceptanceOverBudgetLog.MEASUREMENT_KEY):
			problem = "the build's frame was not logged (#1993): %s" % measured
		elif int(measured.get("opening_frames", 0)) < 2:
			problem = "the opening was timed over %s frames; its walk is spread over several" % measured.get("opening_frames")
		elif (main.get("hub") as HubWiring).is_open():
			problem = "the step left the hub open"
	for path: String in [BaseStationFrames.PROFILE_FILE, BaseStationFrames.FITTING_FILE]:
		if FileAccess.file_exists(path):
			problem = "the step left %s behind" % path
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	if runner.main != null:
		runner.main.free()
	runner.free()
	return problem


func test_the_build_frames_go_to_the_over_budget_log() -> String:
	var found: AcceptanceStep = _step()
	if found == null:
		return "m6 base has no %s step" % STEP_ID
	var frames: Array[Dictionary] = _frames(6.0)
	frames.append({"station": "craft", "moment": BaseStationFrames.BUILD, "cycle": 0, "seconds": 0.019})
	frames.append({"station": "craft", "moment": BaseStationFrames.BUILD, "cycle": 0, "seconds": 0.005})
	frames.append({"station": "craft", "moment": BaseStationFrames.BUILD, "cycle": 0, "seconds": 0.03})
	var measured: Dictionary = {"budget_ms": 12.11}
	Check.log_build(found, null, frames, measured)
	var lines: Array = measured.get(AcceptanceOverBudgetLog.MEASUREMENT_KEY, [])
	if float(measured.get("build_frame_ms", 0.0)) != 19.0:
		return "A's frame was logged as %s ms, not 19" % measured.get("build_frame_ms")
	if lines.size() != 2 or not str(lines[0]).contains("19.00 ms") or not str(lines[1]).contains("30.00 ms"):
		return "the build's over-budget frames were logged as %s" % [lines]
	if str(lines[0]).contains("over budget frame %d " % (frames.size() - 3)) == false:
		return "the line does not name the frame's index: %s" % lines[0]
	return ""
