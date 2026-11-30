extends RefCounted

## The m6 `trigger_selects` step (#1586, #1538, PLT-5, DEV-1, DEV-6, decision
## record 0005): lane-c's `m6/hands` part, run through the acceptance runner on
## the real scene. In both hand modes the pointing hand's trigger opens the
## Fitting Bay and confirms the menu's Close row while the other trigger does
## neither, and in flight the held trigger fires and confirms nothing. Run again
## with a trigger the scene never sees, the check must fail.

const SUITE_PATH: String = "res://acceptance/suites/m6.json"
const PART_PATH: String = "res://acceptance/suites/m6/hands.json"
const CHECK: GDScript = preload("res://acceptance/checks/trigger_select_check.gd")
const FRAME_LIMIT: int = 40000


static func _runner() -> AcceptanceRunner:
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


## Two idle frames where a pull would be: a trigger the scene never sees.
static func _ignored_pull(main: Node, _hand: String) -> void:
	AcceptanceAimProbe.frame(main)
	AcceptanceAimProbe.frame(main)


func test_the_check_is_registered_and_the_step_is_in_the_hands_part() -> String:
	if not AcceptanceCheckFiles.judges().has(CHECK.CHECK):
		return "no check file judges %s: %s" % [CHECK.CHECK, AcceptanceCheckFiles.problem()]
	if not FileAccess.get_file_as_string(PART_PATH).contains("\"id\": \"%s\"" % CHECK.CHECK):
		return "%s has no step %s" % [PART_PATH, CHECK.CHECK]
	var suite: AcceptanceSuite = AcceptanceSuite.load_file(SUITE_PATH)
	if suite.error != "":
		return suite.error
	for found: AcceptanceStep in suite.steps:
		if found.id == CHECK.CHECK:
			return "" if found.checks[-1] == found.id else "step %s checks %s; its own check must be last" % [found.id, found.checks]
	return "the m6 suite has no step %s" % CHECK.CHECK


func test_the_step_passes_and_an_ignored_trigger_fails_it() -> String:
	var runner: AcceptanceRunner = _runner()
	var problem: String = ""
	if not runner.finished or runner.exit_code != AcceptanceRunner.EXIT_PASS or not runner.reports[0].passed():
		problem = "exit %d: %s" % [runner.exit_code, "\n".join(runner.messages)]
	else:
		var shots: Dictionary = runner.reports[0].steps[0]["measurements"].get("primary_shots", {})
		for hand: String in CHECK.HANDS:
			if int(shots.get(hand, 0)) < 1:
				problem = "the %s trigger fired no primary shot in flight: %s" % [hand, shots]
	var mapping: ThumbstickMapping = runner.main.get("mapping") as ThumbstickMapping if runner.main != null else null
	if problem == "" and mapping != null and mapping.left_handed:
		problem = "the step left the scene in left-handed mode"
	if problem == "":
		var verdict: Array = CHECK.judge(runner.main, {}, _ignored_pull, false)
		if verdict[0] != AcceptanceReport.RESULT_FAIL or not str(verdict[1]).contains("trigger"):
			problem = "an ignored trigger gave %s" % [verdict]
	for path: String in [CHECK.PROFILE_FILE, CHECK.FITTING_FILE]:
		if FileAccess.file_exists(path):
			problem = "the step left %s behind" % path
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	if runner.main != null:
		runner.main.free()
	runner.free()
	return problem

