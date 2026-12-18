extends RefCounted

## A step that passes with a check skipped says so (#2650, DEV-6, DEV-8, decision record 0005):
## its report entry lists the skipped checks, its log line names them and the suite's totals
## count it apart. The results and the exit code stay what they were.

const REPLAY: String = "res://acceptance/replays/basic_flight.replay"
const FRAME_LIMIT: int = 2000
const SKIPPED_CHECK: String = AcceptanceStep.CHECK_XR_SESSION
const MIXED: String = "{\"id\": \"mixed\", \"checks\": [\"no_script_errors\", \"xr_session\"]}"
const PLAIN: String = "{\"id\": \"plain\", \"checks\": [\"no_script_errors\"]}"
const ALL_SKIPPED: String = "{\"id\": \"all_skipped\", \"checks\": [\"xr_session\"]}"
const FAILED: String = "{\"id\": \"failed\", \"replay\": \"%s\", \"checks\": [\"final_hash\", \"xr_session\"], \"expected_hash\": 1}"


## Runs `steps_json` as a suite in a fresh main scene with no OpenXR runtime, so every
## `xr_session` check is skipped. The caller frees the runner with `_done`.
func _run(steps_json: String) -> AcceptanceRunner:
	var suites: Array[AcceptanceSuite] = [
		AcceptanceSuite.parse_json("{\"name\": \"t2650\", \"steps\": [%s]}" % steps_json)]
	var runner: AcceptanceRunner = AcceptanceRunner.new()
	runner.quit_callback = func(_code: int) -> void: pass
	runner.setup((load("res://main.tscn") as PackedScene).instantiate(), suites, null)
	var frames: int = 0
	while not runner.finished and frames < FRAME_LIMIT:
		runner.process_frame()
		frames += 1
	return runner


func _done(runner: AcceptanceRunner) -> void:
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	runner.main.free()
	runner.free()


## "" when the only suite's step `index` has `result` and lists exactly `skipped`.
func _entry_problem(runner: AcceptanceRunner, index: int, result: String, skipped: Array[String]) -> String:
	if runner.reports.is_empty() or runner.reports[0].steps.size() <= index:
		return "no step %d in the report: %s" % [index, "\n".join(runner.messages)]
	var parsed: Dictionary = JSON.parse_string(runner.reports[0].to_json())
	var step: Dictionary = parsed["steps"][index]
	if step["result"] != result:
		return "step %s is %s, expected %s: %s" % [step["id"], step["result"], result, step["message"]]
	var listed: Array = step.get("skipped_checks", [])
	if listed != Array(skipped):
		return "step %s lists %s as skipped, expected %s" % [step["id"], listed, skipped]
	return ""


func test_skipped_checks_are_listed_and_results_stay() -> String:
	var runner: AcceptanceRunner = _run(", ".join(PackedStringArray([MIXED, PLAIN, ALL_SKIPPED, FAILED % REPLAY])))
	var problem: String = _entry_problem(runner, 0, AcceptanceReport.RESULT_PASS, [SKIPPED_CHECK])
	if problem == "":
		problem = _entry_problem(runner, 1, AcceptanceReport.RESULT_PASS, [])
	if problem == "":
		problem = _entry_problem(runner, 2, AcceptanceReport.RESULT_SKIPPED, [SKIPPED_CHECK])
	if problem == "":
		problem = _entry_problem(runner, 3, AcceptanceReport.RESULT_FAIL, [SKIPPED_CHECK])
	if problem == "" and runner.exit_code != AcceptanceRunner.EXIT_FAIL:
		problem = "exit %d with a failed step" % runner.exit_code
	_done(runner)
	return problem


func test_log_lines_name_the_skipped_check_and_the_exit_code_stays() -> String:
	var runner: AcceptanceRunner = _run(", ".join(PackedStringArray([MIXED, PLAIN, ALL_SKIPPED])))
	var problem: String = ""
	if runner.exit_code != AcceptanceRunner.EXIT_PASS:
		problem = "exit %d: %s" % [runner.exit_code, "\n".join(runner.messages)]
	for line: String in [
		"Meltdown: acceptance: step mixed pass (skipped: xr_session) suite=t2650 index=1 count=3",
		"Meltdown: acceptance: step plain pass suite=t2650 index=2 count=3",
		"Meltdown: acceptance: step all_skipped skipped suite=t2650 index=3 count=3",
		"Meltdown: acceptance: suite t2650: 2 passed, 1 of them with a check skipped, 0 failed, 1 skipped",
	]:
		if problem == "" and not runner.messages.has(line):
			problem = "no line '%s' in: %s" % [line, "\n".join(runner.messages)]
	_done(runner)
	return problem


func test_totals_count_passes_with_a_skipped_check() -> String:
	var report: AcceptanceReport = AcceptanceReport.new("t")
	report.add_step("a", AcceptanceReport.RESULT_PASS)
	if report.totals() != "1 passed, 0 failed":
		return "one plain pass reads '%s'" % report.totals()
	report.add_step("b", AcceptanceReport.RESULT_PASS, "", {}, [], ["wall_centres", "rock_soften"])
	report.add_step("c", AcceptanceReport.RESULT_PASS, "", {}, [], ["rock_soften"])
	# A failed or skipped step is already not a pass, so it is not counted among them.
	report.add_step("d", AcceptanceReport.RESULT_FAIL, "", {}, [], ["rock_soften"])
	report.add_step("e", AcceptanceReport.RESULT_SKIPPED, "", {}, [], ["rock_soften"])
	var expected: String = "3 passed, 2 of them with a check skipped, 1 failed, 1 skipped"
	return "" if report.totals() == expected else "totals '%s', expected '%s'" % [report.totals(), expected]


func test_result_text_names_every_skipped_check_of_a_pass_only() -> String:
	var names: Array[String] = ["wall_centres", "rock_soften"]
	var text: String = AcceptanceReport.result_text(AcceptanceReport.RESULT_PASS, names)
	if text != "pass (skipped: wall_centres, rock_soften)":
		return "a pass reads '%s'" % text
	for result: String in [AcceptanceReport.RESULT_FAIL, AcceptanceReport.RESULT_SKIPPED]:
		if AcceptanceReport.result_text(result, names) != result:
			return "%s reads '%s'" % [result, AcceptanceReport.result_text(result, names)]
	return ""
