extends RefCounted

## The m1 suite's `menu_pause` step (#1245, PLT-7, RUN-2): it is listed beside
## `focus_pause`, a bad `pause_by` is refused naming the field, and the step
## passes headless in the main scene. Separate from `test_menu_pause.gd`, which
## keeps the session, wiring and main-scene pause cases, so each file stays under
## the 300-line limit (issue #2122).

const SUITE_PATH: String = "res://acceptance/suites/m1.json"


func test_the_m1_menu_pause_step_is_listed() -> String:
	var found: AcceptanceStep = null
	var focus: AcceptanceStep = null
	for step: AcceptanceStep in AcceptanceSuite.load_file(SUITE_PATH).steps:
		if step.id == "menu_pause":
			found = step
		elif step.id == "focus_pause":
			focus = step
	if found == null or focus == null:
		return "m1 lacks menu_pause or focus_pause"
	if found.pause_by != AcceptancePauseCheck.BY_MENU or focus.pause_by != AcceptancePauseCheck.BY_FOCUS:
		return "menu_pause pauses by %s, focus_pause by %s" % [found.pause_by, focus.pause_by]
	if found.pause_seconds * 60.0 != 120.0 or found.expected_hash != focus.expected_hash:
		return "menu_pause holds %s s and expects %d" % [found.pause_seconds, found.expected_hash]
	return ""


func test_a_bad_pause_by_is_refused_naming_the_field() -> String:
	var base: String = "{\"name\": \"x\", \"steps\": [{\"id\": \"p\", " \
		+ "\"replay\": \"res://acceptance/replays/basic_flight.replay\", " \
		+ "\"checks\": [\"held_while_paused\"], \"pause_at_tick\": 10, \"pause_seconds\": 1%s}]}"
	var bad: AcceptanceSuite = AcceptanceSuite.parse_json(base % ", \"pause_by\": \"hub\"")
	if bad.error.find("steps[0].pause_by") < 0:
		return "pause_by hub gave '%s'" % bad.error
	var good: AcceptanceSuite = AcceptanceSuite.parse_json(base % ", \"pause_by\": \"menu\"")
	if good.error != "" or good.steps[0].pause_by != AcceptancePauseCheck.BY_MENU:
		return "pause_by menu gave '%s'" % good.error
	return ""


## The m1 step passes in the main scene: 120 frames held with the menu's
## pause reason, flight on from the next tick, basic_flight's own hash.
func test_the_m1_menu_pause_step_passes_headless() -> String:
	var only: AcceptanceSuite = AcceptanceSuite.new()
	only.name = "m1"
	for step: AcceptanceStep in AcceptanceSuite.load_file(SUITE_PATH).steps:
		if step.id == "menu_pause":
			only.steps.append(step)
	if only.steps.is_empty():
		return "m1 has no step menu_pause"
	var suites: Array[AcceptanceSuite] = [only]
	var runner: AcceptanceRunner = AcceptanceRunner.new()
	runner.quit_callback = func(_code: int) -> void: pass
	runner.setup((load("res://main.tscn") as PackedScene).instantiate(), suites, null)
	var frames: int = 0
	while not runner.finished and frames < 3000:
		runner.process_frame()
		frames += 1
	var text: String = "\n".join(runner.messages)
	var measured: Dictionary = {}
	for report: AcceptanceReport in runner.reports:
		for entry: Dictionary in report.steps:
			measured = entry["measurements"]
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	var code: int = runner.exit_code
	runner.main.free()
	runner.free()
	if code != AcceptanceRunner.EXIT_PASS:
		return "exit %d: %s" % [code, text]
	if int(measured.get("paused_frames", 0)) != 120 or int(measured.get("resume_tick", -1)) != 301:
		return "measured %s" % measured
	return ""
