extends RefCounted

## The m6 perf suite's `base_layout_frames` and `tavern_crowd_frames` steps
## (#1863, PRF-1, PRF-2, CRW-2, DEV-6). On the headset both timed out at tick
## 120: they named no comfort preset, so they flew on the profile's preset 2,
## where the stick walks the pilot and never chose the next station (#1774);
## and on preset 1 stick left at the Workbench flips its pages back one at a
## time (#1771), each flip waiting the moment's longest wait for a screen that
## stays forward. Now they name preset 1, a flip back presses on at once, and a
## step that cannot choose fails at once with the reason.

const TreeStep: GDScript = preload("res://tests/test_m6_workbench_tree_step.gd")
const STEP_IDS: Array[String] = ["base_layout_frames", "tavern_crowd_frames"]
const CHECK: String = "base_station_frames"
## Far fewer than the time limit lets the headset fly; the step used to stop
## only at the limit.
const FRAME_LIMIT: int = TreeStep.FRAME_LIMIT


static func _perf_steps() -> Array[AcceptanceStep]:
	var found: Array[AcceptanceStep] = []
	var suites: Array[AcceptanceSuite] = AcceptanceSuite.load_named("m6")
	if suites.size() != 1 or suites[0].error != "":
		return found
	for step: AcceptanceStep in suites[0].steps:
		if STEP_IDS.has(step.id):
			found.append(step)
	return found


## Flies `steps` through the runner on the main scene; [runner, frames flown].
static func _fly(steps: Array[AcceptanceStep]) -> Array:
	var suite: AcceptanceSuite = AcceptanceSuite.new()
	suite.name = "m6"
	suite.steps.assign(steps)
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
	return [runner, frames]


static func _done(runner: AcceptanceRunner) -> void:
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	if runner.main != null:
		runner.main.free()
	runner.free()


func test_both_steps_name_preset_1_and_check_the_stations() -> String:
	var steps: Array[AcceptanceStep] = _perf_steps()
	if steps.size() != STEP_IDS.size():
		return "m6 perf has %d of %s" % [steps.size(), STEP_IDS]
	for step: AcceptanceStep in steps:
		if step.preset != 1 or not step.checks.has(CHECK):
			return "%s flies preset %d with checks %s" % [step.id, step.preset, step.checks]
	return ""


func test_the_layout_step_passes_and_on_preset_2_fails_at_once_naming_it() -> String:
	var steps: Array[AcceptanceStep] = _perf_steps()
	if steps.is_empty():
		return "m6 perf has no %s" % STEP_IDS[0]
	var walking: AcceptanceStep = AcceptanceStep.new()
	var bad: String = AcceptanceStepParser.parse({"id": "on_preset_2", "run": 12345, "preset": 2,
		"replay": steps[0].replay_path, "profile": "res://acceptance/fittings/hub_boards_profile.json",
		"checks": ["no_script_errors", CHECK]}, "steps[1]", walking)
	if bad != "":
		return "the preset 2 step does not parse: %s" % bad
	var flown: Array = _fly([steps[0], walking] as Array[AcceptanceStep])
	var runner: AcceptanceRunner = flown[0]
	var problem: String = ""
	if not runner.finished:
		problem = "the steps did not finish in %d frames" % int(flown[1])
	else:
		var results: Array = runner.reports[0].steps
		var passed: Dictionary = results[0]
		var failed: Dictionary = results[1]
		if passed["result"] != AcceptanceReport.RESULT_PASS:
			problem = "%s: %s" % [passed["id"], passed["message"]]
		elif failed["result"] != AcceptanceReport.RESULT_FAIL or not str(failed["message"]).contains("comfort preset 2") \
				or str(failed["message"]).contains("timed out"):
			problem = "on preset 2 the step gave %s: %s" % [failed["result"], failed["message"]]
	_done(runner)
	return problem
