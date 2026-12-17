extends RefCounted

## The m6 `leave_story` step (#2543, RUN-1, RUN-3, CRW-2, DEV-7, decision
## record 0005): run 12345's first level escapes on the `run_advances` replay,
## A on the escape screen starts the carrier's dig (going deeper), then the
## base opens on the run (going home); both open on the same hangar and end
## in their own endings. Headless, the six screenshots are noted as skipped.

const SUITE_PATH: String = "res://acceptance/suites/m6.json"
const PART_PATH: String = "res://acceptance/suites/m6/story.json"
const STEP_ID: String = "leave_story"
const CHECK: GDScript = preload("res://acceptance/checks/leave_story_check.gd")
## The escape takes about 7,200 ticks and the escape screen a few seconds more.
const FRAME_LIMIT: int = 20000

var _quit_codes: Array[int] = []


func test_the_check_is_registered_and_the_step_is_in_the_story_part() -> String:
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


func test_the_runner_passes_the_step_with_both_endings() -> String:
	var runner: AcceptanceRunner = _run()
	var problem: String = ""
	if runner.exit_code != AcceptanceRunner.EXIT_PASS or not runner.reports[0].passed():
		problem = "exit %d: %s" % [runner.exit_code, "\n".join(runner.messages)]
	else:
		var measured: Dictionary = runner.reports[0].steps[0]["measurements"]
		var hub: HubWiring = runner.main.get("hub")
		var destroyed: DestroyedWiring = runner.main.get("destroyed")
		if int(measured.get("hangar_pieces", 0)) <= 0 or str(measured.get("deeper_end")) != "DEPTH 2" \
				or str(measured.get("home_end")) != "RETURNING TO BASE":
			problem = "measured %s" % measured
		for shot: String in ["deeper_1", "deeper_2", "deeper_3", "home_1", "home_2", "home_3"]:
			if problem == "" and not str(measured.get("screenshot_" + shot)).begins_with("skipped"):
				problem = "a headless run claims a screenshot: %s" % measured
		if problem == "" and (hub.is_open() or destroyed.escape.choice.is_open()):
			problem = "the check left the base or the choice open"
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
