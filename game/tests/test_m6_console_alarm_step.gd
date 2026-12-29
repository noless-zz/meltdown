extends RefCounted

## The m6 `console_alarm` step (#2540, RUN-6, AUD-3, DEV-7, decision record
## 0005): it flies the alarm replay through the scene's own frames; each alarm
## step's chime lines the console's Alarm read-out, which reads the
## simulation's alarm. Run through the acceptance runner in the main scene, as
## the suite runs it.

const PART_PATH: String = "res://acceptance/suites/m6/look.json"
const STEP_ID: String = "console_alarm"
const CHECK_SCRIPT: String = "res://acceptance/checks/console_alarm_check.gd"
const REPLAY: String = "res://acceptance/replays/bot_g2_escape_alarm.replay"
const FRAME_LIMIT: int = 20000


static func _step() -> AcceptanceStep:
	if not FileAccess.get_file_as_string(PART_PATH).contains("\"%s\"" % STEP_ID):
		return null
	var suites: Array[AcceptanceSuite] = AcceptanceSuite.load_named("m6")
	if suites.size() != 1 or suites[0].error != "":
		return null
	for found: AcceptanceStep in suites[0].steps:
		if found.id == STEP_ID:
			return found
	return null


static func _frame() -> CockpitFrame:
	return CockpitFrame.new(CockpitSpec.for_preset(ComfortPresetFiles.load_number(1)))


static func _alarm(level: float, passed: int) -> Alarm:
	var alarm: Alarm = Alarm.parse_json(FileAccess.get_file_as_string(RunLevelRules.ALARM_FILE))
	alarm.level = level
	alarm.steps_passed = passed
	return alarm


func test_the_step_is_in_the_look_part() -> String:
	var found: AcceptanceStep = _step()
	if found == null:
		return "m6 look has no %s step" % STEP_ID
	if found.checks != (["final_hash", STEP_ID, "no_script_errors"] as Array[String]):
		return "the step checks %s" % [found.checks]
	if found.replay_path != REPLAY:
		return "the step flies %s, expected %s" % [found.replay_path, REPLAY]
	return ""


func test_the_runner_passes_the_step() -> String:
	var found: AcceptanceStep = _step()
	if found == null:
		return "m6 look has no %s step" % STEP_ID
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
	var words: PictureWordsStood = PictureWordsStood.new(runner)
	var frames: int = 0
	while not runner.finished and frames < FRAME_LIMIT:
		runner.process_frame()
		words.frame_ended()
		frames += 1
	var problem: String = words.problem(1)
	if not runner.finished or runner.exit_code != AcceptanceRunner.EXIT_PASS:
		problem = "exit %d: %s" % [runner.exit_code, "\n".join(runner.messages)]
	else:
		var measured: Dictionary = runner.reports[0].steps[0]["measurements"]
		if int(measured.get("alarm_steps_passed", 0)) < 1 or str(measured.get("alarm_lines", "")) == "":
			problem = "the step measured %s" % measured
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	main.free()
	runner.free()
	return problem


func test_the_check_fails_a_chime_that_never_reached_the_console() -> String:
	var check: GDScript = load(CHECK_SCRIPT)
	var frame: CockpitFrame = _frame()
	var alarm: Alarm = _alarm(0.4, 1)
	var cues: ConsoleCues = ConsoleCues.new()
	var values: ConsoleReadoutValues = ConsoleReadoutValues.take(null, null, null, cues, alarm)
	ConsoleReadouts.feed(frame, values)
	var verdict: Array = check.judge(frame, alarm, cues, values, {}, func() -> String: return "")
	frame.free()
	if verdict[0] != AcceptanceReport.RESULT_FAIL or not str(verdict[1]).contains("lined"):
		return "a chime with no line gave %s" % [verdict]
	return ""


func test_the_check_fails_no_step_and_passes_a_lined_one() -> String:
	var check: GDScript = load(CHECK_SCRIPT)
	var frame: CockpitFrame = _frame()
	var cues: ConsoleCues = ConsoleCues.new()
	var calm: Alarm = _alarm(0.1, 0)
	var values: ConsoleReadoutValues = ConsoleReadoutValues.take(null, null, null, cues, calm)
	ConsoleReadouts.feed(frame, values)
	var quiet: Array = check.judge(frame, calm, cues, values, {}, func() -> String: return "")
	var raised: Alarm = _alarm(0.4, 1)
	cues.hear([SimEvent.new(SimEvent.Kind.ALARM_RAISED, 0, 0.35)] as Array[SimEvent])
	values = ConsoleReadoutValues.take(null, null, null, cues, raised)
	ConsoleReadouts.feed(frame, values)
	var lined: Array = check.judge(frame, raised, cues, values, {}, func() -> String: return "")
	frame.free()
	if quiet[0] != AcceptanceReport.RESULT_FAIL or not str(quiet[1]).contains("no step"):
		return "a flight with no step gave %s" % [quiet]
	if lined[0] != AcceptanceReport.RESULT_PASS:
		return "a lined step gave %s" % [lined]
	return ""
