extends RefCounted

## The m6 `run_place` step (#2371, #2804, RUN-1, CRW-2, decision record 0005):
## run 12345's first level escapes on the `run_advances` replay, A on the
## escape screen opens the shaft choice, and both the dig's and the panel's
## level marks show level 2 of 3. Its two pictures are taken after drawn
## frames; headless, they are noted as skipped.

const SUITE_PATH: String = "res://acceptance/suites/m6.json"
const PART_PATH: String = "res://acceptance/suites/m6/menu.json"
const STEP_ID: String = "run_place"
const CHECK: GDScript = preload("res://acceptance/checks/run_place_check.gd")
## The escape takes about 7,200 ticks and the escape screen a few seconds more.
const FRAME_LIMIT: int = 20000

var _quit_codes: Array[int] = []


func test_the_check_is_registered_and_the_step_is_in_the_menu_part() -> String:
	if not AcceptanceCheckFiles.judges().has(CHECK.CHECK):
		return "no check file judges %s: %s" % [CHECK.CHECK, AcceptanceCheckFiles.problem()]
	var suite: AcceptanceSuite = AcceptanceSuite.load_file(SUITE_PATH)
	if suite.error != "":
		return suite.error
	if not FileAccess.get_file_as_string(PART_PATH).contains("\"id\": \"%s\"" % STEP_ID):
		return "%s has no step %s" % [PART_PATH, STEP_ID]
	for found: AcceptanceStep in suite.steps:
		if found.id == STEP_ID:
			return "" if found.run_seed == 12345 and found.checks.has(CHECK.CHECK) else "the step checks %s" % [found.checks]
	return "%s has no step %s" % [SUITE_PATH, STEP_ID]


func test_the_runner_passes_the_step_and_both_marks_show_level_2() -> String:
	var runner: AcceptanceRunner = _run()
	var problem: String = ""
	if runner.exit_code != AcceptanceRunner.EXIT_PASS or not runner.reports[0].passed():
		problem = "exit %d: %s" % [runner.exit_code, "\n".join(runner.messages)]
	else:
		var measured: Dictionary = runner.reports[0].steps[0]["measurements"]
		var destroyed: DestroyedWiring = runner.main.get("destroyed")
		if str(measured.get("place", "")).get_slice(",", 0) != "2" or str(measured.get("panel_words", "")) == "" \
				or not str(measured.get("panel_words")).begins_with(str(measured.get("dig_words", "-"))):
			problem = "measured %s" % measured
		elif not str(measured.get("screenshot_dig")).begins_with("skipped") \
				or not str(measured.get("screenshot_panel")).begins_with("skipped"):
			problem = "a headless run claims a screenshot: %s" % measured
		elif destroyed.escape.choice.is_open() or destroyed.escape.choice.dig.visible:
			problem = "the check left the choice open or the dig showing"
	_done(runner)
	return problem


func _on_quit(code: int) -> void:
	_quit_codes.append(code)


func _run() -> AcceptanceRunner:
	_quit_codes.clear()
	var suite: AcceptanceSuite = AcceptanceSuite.load_file(SUITE_PATH)
	var kept: Array[AcceptanceStep] = []
	for found: AcceptanceStep in suite.steps:
		if found.id == STEP_ID:
			kept.append(found)
	suite.steps = kept
	var suites: Array[AcceptanceSuite] = [suite]
	var runner: AcceptanceRunner = AcceptanceRunner.new()
	runner.quit_callback = _on_quit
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
