extends RefCounted

## The m6 `remark_at_base` and `remark_at_shaft_choice` steps (#2830, DEV-7,
## DEV-6, decision record 0005): the home base or the shaft choice is opened on
## the step's flown run, one remark is made through the scene's own wiring
## (`RemarkWiring.hold_for`), and the list grows by one remark with that place.
## Headless, the remark keeps no picture, so the check is skipped for it, and
## the step still passes; the base and the shaft choice are closed after. The
## recording dot is looked for in a picture (#2901), so headless the check says
## it was not judged. `remark` in the mine and `remark_at_base` lean on the sticks
## while the remark records (#3154), and fail when the thumbs get through.

const SUITE_PATH: String = "res://acceptance/suites/m6.json"
const PART_PATH: String = "res://acceptance/suites/m6/base.json"
const CHECK: GDScript = preload("res://acceptance/checks/remark_check.gd")
const STEPS: Dictionary[String, String] = {"remark_at_shaft_choice": DevMenuPlaces.SHAFT, "remark_at_base": DevMenuPlaces.BASE}
## The remark is held for 1.5 s of wall time (`HOLD_SECONDS`), so the run is
## limited by the clock, not by a count of its quick waiting frames.
const WALL_LIMIT_MSEC: int = 120000


## Holds nothing back, as before #3154.
class LeakyStill:
	extends RemarkStill

	func read(values: Dictionary, _still: bool) -> Dictionary:
		return values


func test_the_checks_are_registered_and_the_steps_are_in_the_base_part() -> String:
	var suite: AcceptanceSuite = AcceptanceSuite.load_file(SUITE_PATH)
	if suite.error != "":
		return suite.error
	var part: String = FileAccess.get_file_as_string(PART_PATH)
	for id: String in STEPS:
		if not AcceptanceCheckFiles.judges().has(id) or not AcceptanceCheckFiles.frame_work().has(id):
			return "no check file judges %s with frame work: %s" % [id, AcceptanceCheckFiles.problem()]
		if not part.contains("\"id\": \"%s\"" % id):
			return "%s has no step %s" % [PART_PATH, id]
		var found: AcceptanceStep = null
		for step: AcceptanceStep in suite.steps:
			if step.id == id:
				found = step
		if found == null or found.run_seed != 12345 or not found.checks.has(id):
			return "%s: the step checks %s" % [id, found.checks if found != null else []]
	return ""


func test_the_runner_passes_each_step_with_one_remark_at_its_place() -> String:
	for id: String in STEPS:
		var runner: AcceptanceRunner = _run(id)
		var problem: String = ""
		if runner.exit_code != AcceptanceRunner.EXIT_PASS or not runner.reports[0].passed():
			var said: Variant = runner.reports[0].steps[0] if not runner.reports.is_empty() and not runner.reports[0].steps.is_empty() else {}
			problem = "exit %d: %s" % [runner.exit_code, said]
		else:
			var measured: Dictionary = runner.reports[0].steps[0]["measurements"]
			var remark: Dictionary = measured.get("remark", {})
			var destroyed: DestroyedWiring = runner.main.get("destroyed")
			if str(remark.get("place", "")) != STEPS[id]:
				problem = "the remark measured is %s" % remark
			elif not str(measured.get("screenshot_recording", "")).begins_with("skipped"):
				problem = "headless the step claims a picture of the recording dot: %s" % measured
			elif (runner.main.get("hub") as HubWiring).is_open() or destroyed.escape.choice.is_open():
				problem = "the step left the base or the shaft choice open"
		_done(runner)
		if problem != "":
			return "%s: %s" % [id, problem]
	return ""


func test_the_steps_lean_on_the_sticks_and_fail_when_the_thumbs_get_through() -> String:
	for id: String in ["remark", "remark_at_base"]:
		for leaky: bool in [false, true]:
			var runner: AcceptanceRunner = _run(id, leaky)
			var step: Dictionary = runner.reports[0].steps[0]
			var pushed: int = int((step["measurements"] as Dictionary).get("thumbs_pushed_frames", 0))
			var passed: bool = runner.exit_code == AcceptanceRunner.EXIT_PASS
			_done(runner)
			if passed == leaky or pushed < 1:
				return "%s, thumbs let through %s: passed %s, %d frames pushed: %s" % [id, leaky, passed, pushed, step["message"]]
			if leaky and not str(step["message"]).contains("the thumbs moved something"):
				return "%s failed for something else: %s" % [id, step["message"]]
	return ""


func _run(id: String, leaky: bool = false) -> AcceptanceRunner:
	var suite: AcceptanceSuite = AcceptanceSuite.load_file(SUITE_PATH)
	var kept: Array[AcceptanceStep] = []
	for found: AcceptanceStep in suite.steps:
		if found.id == id:
			kept.append(found)
	suite.steps = kept
	var suites: Array[AcceptanceSuite] = [suite]
	var runner: AcceptanceRunner = AcceptanceRunner.new()
	runner.quit_callback = func(_code: int) -> void: pass
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	main.get_node("XRRig").call("build")
	main.call("_ready")
	if leaky:
		(main.get("remarks") as RemarkWiring).still = LeakyStill.new()
	runner.setup(main, suites, null)
	var deadline: int = Time.get_ticks_msec() + WALL_LIMIT_MSEC
	while not runner.finished and Time.get_ticks_msec() < deadline:
		runner.process_frame()
	return runner


func _done(runner: AcceptanceRunner) -> void:
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	var folder: String = CHECK.FOLDER
	if DirAccess.dir_exists_absolute(folder):
		for file: String in DirAccess.get_files_at(folder):
			DirAccess.remove_absolute(folder.path_join(file))
	if runner.main != null:
		runner.main.free()
	runner.free()
