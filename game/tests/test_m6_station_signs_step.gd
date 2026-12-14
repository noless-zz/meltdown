extends RefCounted

## The m6 `station_signs` step (#1713, CRW-2, GFX-2, DEV-7, decision record
## 0005): it is in the base suite, the runner flies it headless and it passes
## with every station opened and its screenshots skipped, leaving the hub
## closed and no scratch files; and its judge fails a station whose look was
## wrong, naming it.

const TreeStep: GDScript = preload("res://tests/test_m6_workbench_tree_step.gd")
const Check: GDScript = preload("res://acceptance/checks/station_signs_check.gd")
const STEP_ID: String = "station_signs"


static func _step() -> AcceptanceStep:
	var suites: Array[AcceptanceSuite] = AcceptanceSuite.load_named("m6")
	if suites.size() != 1 or suites[0].error != "":
		return null
	for found: AcceptanceStep in suites[0].steps:
		if found.id == STEP_ID:
			return found
	return null


func test_the_judge_fails_a_station_that_looked_wrong_and_an_unfinished_round() -> String:
	var work: BaseStationSigns = BaseStationSigns.new()
	work.done = true
	work.looked.append({"id": "crew", "problem": "", "screenshot": "skipped"})
	work.looked.append({"id": "craft", "problem": "with craft open, the sign over fit is shown", "screenshot": "skipped"})
	var measured: Dictionary = {}
	var verdict: Array = Check.judge(work, measured)
	if verdict[0] != AcceptanceReport.RESULT_FAIL or not str(verdict[1]).contains("sign over fit"):
		return "a station with a sign over it: %s" % [verdict]
	if (measured.get("screenshots", {}) as Dictionary).size() != 2:
		return "the screenshots measured %s" % [measured]
	work.looked.remove_at(1)
	verdict = Check.judge(work, measured)
	if verdict[0] != AcceptanceReport.RESULT_PASS:
		return "one right station: %s" % [verdict]
	work.done = false
	verdict = Check.judge(work, measured)
	if verdict[0] != AcceptanceReport.RESULT_FAIL:
		return "an unfinished round passed"
	var empty: BaseStationSigns = BaseStationSigns.new()
	empty.done = true
	verdict = Check.judge(empty, measured)
	return "" if verdict[0] == AcceptanceReport.RESULT_FAIL else "no station looked at passed"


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
		var shots: Dictionary = measured.get("screenshots", {})
		if shots.size() != HubRoomSpec.STATION_IDS.size():
			problem = "the step looked at %s" % [shots.keys()]
		elif not str(shots.values()[0]).begins_with("skipped"):
			problem = "a headless run saved a screenshot: %s" % shots
		elif (main.get("hub") as HubWiring).is_open():
			problem = "the step left the hub open"
	for path: String in [BaseStationSigns.PROFILE_FILE, BaseStationSigns.FITTING_FILE]:
		if FileAccess.file_exists(path):
			problem = "the step left %s behind" % path
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	if runner.main != null:
		runner.main.free()
	runner.free()
	return problem
