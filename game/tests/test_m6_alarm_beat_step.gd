extends RefCounted

## The m6 `alarm_beat` step (#2541, PLT-6, RUN-2, DEV-6, decision record
## 0005): the bot blows the reactor and flies out on `bot_g2_escape_alarm`;
## through the meltdown every beat must be sent to both hands' OpenXR output
## action, 2.5 s apart, and logged even with no controller to buzz.

const SUITE_PATH: String = "res://acceptance/suites/m6.json"
const PART_PATH: String = "res://acceptance/suites/m6/sound.json"
const STEP_ID: String = "alarm_beat"
const CHECK: GDScript = preload("res://acceptance/checks/alarm_beat_check.gd")
const FRAME_LIMIT: int = 20000
const PERIOD: int = 150


func test_the_check_is_registered_and_the_step_is_in_the_sound_part() -> String:
	if not AcceptanceCheckFiles.judges().has(CHECK.CHECK):
		return "no check file judges %s: %s" % [CHECK.CHECK, AcceptanceCheckFiles.problem()]
	if not FileAccess.get_file_as_string(PART_PATH).contains("\"id\": \"%s\"" % STEP_ID):
		return "%s has no step %s" % [PART_PATH, STEP_ID]
	var suite: AcceptanceSuite = AcceptanceSuite.load_file(SUITE_PATH)
	if suite.error != "":
		return suite.error
	for found: AcceptanceStep in suite.steps:
		if found.id == STEP_ID:
			return "" if found.checks.has(CHECK.CHECK) else "the step checks %s" % [found.checks]
	return "%s has no step %s" % [SUITE_PATH, STEP_ID]


func test_the_judge() -> String:
	var both: Array[Array] = [[10, "left", false], [10, "right", false], [160, "left", false], [160, "right", false]]
	var one_beat: Array[Array] = [[10, "left", true], [10, "right", true]]
	var one_hand: Array[Array] = [[10, "left", true], [10, "right", true], [160, "left", true]]
	var skipped: Array[Array] = [[10, "left", true], [10, "right", true], [310, "left", true], [310, "right", true]]
	var cases: Array[Array] = [
		[both, AcceptanceReport.RESULT_PASS],
		[one_beat, AcceptanceReport.RESULT_FAIL],
		[one_hand, AcceptanceReport.RESULT_FAIL],
		[skipped, AcceptanceReport.RESULT_FAIL],
		[[] as Array[Array], AcceptanceReport.RESULT_FAIL],
	]
	for case: Array in cases:
		var sent: Array[Array] = case[0]
		var verdict: Array = CHECK.judge_sent(sent, PERIOD)
		if verdict[0] != case[1]:
			return "%s judged %s: %s" % [sent, verdict[0], verdict[1]]
	return ""


func test_the_runner_passes_the_step() -> String:
	var suite: AcceptanceSuite = AcceptanceSuite.load_file(SUITE_PATH)
	var kept: Array[AcceptanceStep] = []
	for found: AcceptanceStep in suite.steps:
		if found.id == STEP_ID:
			kept.append(found)
	suite.steps = kept
	var suites: Array[AcceptanceSuite] = [suite]
	var runner: AcceptanceRunner = AcceptanceRunner.new()
	runner.quit_callback = func(_code: int) -> void: pass
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	main.get_node("XRRig").call("build")
	main.call("_ready")
	(main.get("boost_haptics") as HandHaptics).alarm.log_beats = false
	runner.setup(main, suites, null)
	var frames: int = 0
	while not runner.finished and frames < FRAME_LIMIT:
		runner.process_frame()
		frames += 1
	var problem: String = ""
	if not runner.finished or runner.exit_code != AcceptanceRunner.EXIT_PASS or not runner.reports[0].passed():
		problem = "exit %d: %s" % [runner.exit_code, "\n".join(runner.messages)]
	elif int(runner.reports[0].steps[0]["measurements"].get("alarm_beat_pulses", 0)) < 4:
		problem = "the step measured %s" % [runner.reports[0].steps[0]["measurements"]]
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	if runner.main != null:
		runner.main.free()
	runner.free()
	return problem
