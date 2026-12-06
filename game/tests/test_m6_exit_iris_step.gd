extends RefCounted

## The m6 `exit_iris` step (#1887, RUN-3, CMF-3, MP-2, PRF-2, decision record
## 0005): `bot_generated_escape` flown through the acceptance runner on the
## real scene; the check flies on past the escape and sees the iris shut before
## the fade is dark, the hash on the escape tick is the m3 step's final hash for
## the same flight, and hand-fed frames that break the closing rules fail.

const PART_PATH: String = "res://acceptance/suites/m6/look.json"
const SUITE_PATH: String = "res://acceptance/suites/m6.json"
const CHECK: GDScript = preload("res://acceptance/checks/exit_iris_check.gd")
const REPLAY: String = "res://acceptance/replays/bot_generated_escape.replay"
## `bot_generated_escape`'s final hash in m3, on the tick it escapes (`test_m3_escape_cue.gd`).
const ESCAPE_HASH: int = 1097064352
const FRAME_LIMIT: int = 30000


func _step() -> AcceptanceStep:
	var suites: Array[AcceptanceSuite] = AcceptanceSuite.load_named("m6")
	if suites.size() != 1 or suites[0].error != "":
		return null
	for found: AcceptanceStep in suites[0].steps:
		if found.id == CHECK.CHECK:
			return found
	return null


func test_the_check_is_registered_and_the_step_is_in_the_look_part() -> String:
	if not AcceptanceCheckFiles.judges().has(CHECK.CHECK) or not AcceptanceCheckFiles.frame_work().has(CHECK.CHECK):
		return "no check file judges %s: %s" % [CHECK.CHECK, AcceptanceCheckFiles.problem()]
	if not FileAccess.get_file_as_string(PART_PATH).contains("\"id\": \"%s\"" % CHECK.CHECK):
		return "%s has no step %s" % [PART_PATH, CHECK.CHECK]
	var step: AcceptanceStep = _step()
	if step == null or step.replay_path != REPLAY or step.level_seed != 43:
		return "the step does not fly %s on seed 43" % REPLAY
	if step.checks != ["level_hash", "outcome", "exit_iris", "no_script_errors"]:
		return "the step checks %s" % [step.checks]
	return ""


func test_the_runner_passes_the_step_and_the_escape_keeps_its_hash() -> String:
	var runner: AcceptanceRunner = _run()
	var problem: String = ""
	if runner.reports.is_empty() or not runner.reports[0].passed():
		problem = "exit %d: %s" % [runner.exit_code, "\n".join(runner.messages)]
	else:
		var measured: Dictionary = runner.reports[0].steps[0]["measurements"]
		if int(measured.get("exit_iris_escape_hash", 0)) != ESCAPE_HASH:
			problem = "the escape tick hashes %s, not m3's %d" % [measured.get("exit_iris_escape_hash"), ESCAPE_HASH]
		elif float(measured.get("exit_iris_shut_seconds", 99.0)) > 1.0:
			problem = "the iris took %s s to shut" % measured.get("exit_iris_shut_seconds")
		elif DisplayServer.get_name() == "headless" and not str(measured.get("exit_iris_screenshot", "")).begins_with("no frame"):
			problem = "a headless run claims a screenshot: %s" % measured.get("exit_iris_screenshot")
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	runner.main.free()
	runner.free()
	return problem


func test_hand_fed_closings() -> String:
	var shut: Array[Dictionary] = _samples([1.0, 0.7, 0.3, 0.0, 0.0], [false, false, false, false, true])
	if CHECK.closing_problem(shut, false) != "":
		return "a clean closing failed: %s" % CHECK.closing_problem(shut, false)
	var cases: Array = [
		[_samples([1.0, 0.5, 0.6, 0.0], [false, false, false, true]), false, "opened again"],
		[_samples([1.0, 0.5, 0.2, 0.0], [false, false, true, true]), false, "dark before the iris shut"],
		[_samples([1.0, 0.8, 0.0], [false, false, true]), true, "moved before the view was dark"],
		[_samples([1.0, 1.0, 0.0], [false, true, true]), true, ""],
		[_samples([1.0, 0.5], [false, false]), false, "still stands 0.50 open"],
		[[] as Array[Dictionary], false, "no frame"],
	]
	for case: Array in cases:
		var got: String = CHECK.closing_problem(case[0], case[1])
		if (case[2] == "" and got != "") or (case[2] != "" and not got.contains(case[2])):
			return "%s gave \"%s\", expected \"%s\"" % [case[0], got, case[2]]
	return ""


func _samples(openness: Array, dark: Array) -> Array[Dictionary]:
	var taken: Array[Dictionary] = []
	for i: int in openness.size():
		taken.append({"tick": 100 + i, "openness": float(openness[i]), "dark": dark[i]})
	return taken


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
