extends RefCounted

## The m6 `accel_vignette` step (#1607; CMF-1, CMF-6, ARC-3, DEV-6, decision
## record 0005), run through the acceptance runner on the real scene: on
## preset 1 the afterburner replay's boost and stop close the speed-change
## vignette and it opens again, and the flight ends on the hash the m1
## afterburner step expects, so the effect changed nothing the ship flew.

const SUITE_PATH: String = "res://acceptance/suites/m6.json"
const CHECK: GDScript = preload("res://acceptance/checks/accel_vignette_check.gd")
const REPLAY: String = "res://acceptance/replays/m1_afterburner.replay"
const AFTERBURNER_HASH: int = 319791679
const FRAME_LIMIT: int = 4000


static func _step() -> AcceptanceStep:
	for found: AcceptanceStep in AcceptanceSuite.load_file(SUITE_PATH).steps:
		if found.id == CHECK.CHECK:
			return found
	return null


func test_the_step_is_in_m6_on_preset_one() -> String:
	if not AcceptanceCheckFiles.judges().has(CHECK.CHECK):
		return "no check file judges %s: %s" % [CHECK.CHECK, AcceptanceCheckFiles.problem()]
	var step: AcceptanceStep = _step()
	if step == null:
		return "m6 has no accel_vignette step"
	if step.preset != 1 or step.replay_path != REPLAY or step.expected_hash != AFTERBURNER_HASH:
		return "the step flies preset %d on %s expecting %d" % [step.preset, step.replay_path, step.expected_hash]
	for check: String in [AcceptanceStep.CHECK_FINAL_HASH, AcceptanceStep.CHECK_NO_SCRIPT_ERRORS, CHECK.CHECK]:
		if not step.has_check(check):
			return "the step does not check %s" % check
	return ""


func test_the_judge_needs_a_closing_that_opened_again() -> String:
	var accel: AccelVignette = AccelVignette.new()
	accel.strongest = 0.5
	accel.peak = 0.4
	if CHECK.judge_accel(accel, {})[0] != AcceptanceReport.RESULT_FAIL:
		return "no closing passed"
	accel.closings.append(Vector2i(10, -1))
	accel.shown = 0.3
	if CHECK.judge_accel(accel, {})[0] != AcceptanceReport.RESULT_FAIL:
		return "a closing that never opened passed"
	accel.closings[0] = Vector2i(10, 90)
	accel.shown = 0.0
	var measured: Dictionary = {}
	var passed: Array = CHECK.judge_accel(accel, measured)
	if passed[0] != AcceptanceReport.RESULT_PASS or int(measured["accel_closings"]) != 1:
		return "a closing that opened again gave %s %s" % [passed, measured]
	accel.peak = 0.6
	if CHECK.judge_accel(accel, {})[0] != AcceptanceReport.RESULT_FAIL:
		return "a peak above the slider passed"
	return ""


func test_note_records_closings_per_session() -> String:
	var accel: AccelVignette = AccelVignette.new()
	accel.strongest = 0.5
	for pair: Array in [[0.0, 1], [0.3, 2], [0.4, 3], [0.1, 4], [0.005, 5]]:
		accel.shown = pair[0]
		accel.note(7, pair[1])
	if accel.closings != [Vector2i(2, 5)] or accel.peak_tick != 3:
		return "one session noted %s, peak at %d" % [accel.closings, accel.peak_tick]
	accel.note(8, 1)
	if not accel.closings.is_empty() or accel.peak != 0.005:
		return "a new session kept %s" % [accel.closings]
	return ""


func test_the_step_passes_on_the_real_scene() -> String:
	var only: AcceptanceSuite = AcceptanceSuite.new()
	only.name = "m6"
	only.steps.append(_step())
	var suites: Array[AcceptanceSuite] = [only]
	var runner: AcceptanceRunner = AcceptanceRunner.new()
	runner.quit_callback = func(_code: int) -> void: pass
	runner.setup((load("res://main.tscn") as PackedScene).instantiate(), suites, null)
	var frames: int = 0
	while not runner.finished and frames < FRAME_LIMIT:
		runner.process_frame()
		frames += 1
	var code: int = runner.exit_code if runner.finished else -1
	var text: String = "\n".join(runner.messages)
	var measured: Dictionary = {}
	for report: AcceptanceReport in runner.reports:
		for entry: Dictionary in report.steps:
			text += "\n%s: %s" % [entry["result"], entry["message"]]
			measured = entry["measurements"]
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	runner.main.free()
	runner.free()
	if code != AcceptanceRunner.EXIT_PASS:
		return "exit %d: %s" % [code, text]
	if int(measured.get("final_hash", 0)) != AFTERBURNER_HASH or int(measured.get("accel_closings", 0)) < 1:
		return "measured %s" % [measured]
	return ""
