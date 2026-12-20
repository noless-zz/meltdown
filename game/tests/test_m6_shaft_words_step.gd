extends RefCounted

## The m6 `shaft_words` step (#2566, RUN-1, RUN-6, CRF-7, DEV-7, decision
## record 0005): run through the acceptance runner on the real scene, the run
## escapes level 1 and the shaft choice opens; each card says what its shaft
## changes in words and colour, and the key stands under the cards. Then only the
## pointed card's object moves, and none on preset 1 (#2656). Headless,
## the pictures are noted as skipped and never fail the step.

const PART_PATH: String = "res://acceptance/suites/m6/story.json"
const SUITE_PATH: String = "res://acceptance/suites/m6.json"
const CHECK: GDScript = preload("res://acceptance/checks/shaft_words_check.gd")
const DOOR_STEP: GDScript = preload("res://tests/test_m6_door_three_shafts_step.gd")
## The replay, the escape screen's fade and hold, and the dig before the panel.
const FRAME_LIMIT: int = 30000


func test_the_check_is_registered_and_the_step_is_in_the_story_part() -> String:
	if not AcceptanceCheckFiles.judges().has(CHECK.CHECK):
		return "no check file judges %s: %s" % [CHECK.CHECK, AcceptanceCheckFiles.problem()]
	var suite: AcceptanceSuite = AcceptanceSuite.load_file(SUITE_PATH)
	for found: AcceptanceStep in suite.steps:
		if found.id == CHECK.CHECK:
			if AcceptanceRunStep.run_for(found).shafts == null:
				return "the step's run has no shafts to offer"
			return "" if FileAccess.get_file_as_string(PART_PATH).contains("\"id\": \"%s\"" % CHECK.CHECK) \
				else "the step is not in %s" % PART_PATH
	return "%s has no step %s" % [SUITE_PATH, CHECK.CHECK]


func test_the_step_reads_every_cards_lines_and_the_key() -> String:
	var runner: AcceptanceRunner = _run()
	var problem: String = ""
	if runner.reports.is_empty() or not runner.reports[0].passed():
		problem = "exit %d: %s" % [runner.exit_code, "\n".join(runner.messages)]
	else:
		var measured: Dictionary = runner.reports[0].steps[0]["measurements"]
		var lines: Array = measured.get("lines", [])
		if lines.size() < 2 or not str(lines[0]).contains("robots") or not str(lines[0]).contains("alarm rises"):
			problem = "the step read %s" % [lines]
		elif measured.get("key", "") != ShaftPanelLines.FALLBACK["key_text"]:
			problem = "the step read the key %s" % measured.get("key", "")
		elif DisplayServer.get_name() == "headless" and not str(measured.get("screenshot", "")).begins_with("skipped"):
			problem = "a headless run claims a screenshot: %s" % measured.get("screenshot", "")
		elif (measured.get("moving_screenshots", []) as Array).size() != 2 or measured.get("moving_card", "") == "":
			problem = "the step did not take two pictures of the moving card: %s" % measured.get("moving_screenshots", [])
		elif (runner.main.get("level_start") as LevelStart).comfort.number != ComfortPresetFiles.START_NUMBER:
			problem = "the step left its moving preset on"
	DOOR_STEP.new()._done(runner)
	return problem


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
