extends RefCounted

## The m6 `update_progress` step (#1652, DEV-8, decision record 0005): run
## through the acceptance runner on the real scene, a faked download at the
## home base is followed by the sign's bar and the menu's Update entry through
## advancing, stalled and done. The pilot's own files are never touched, and
## nothing reaches GitHub.

const SUITE_PATH: String = "res://acceptance/suites/m6.json"
const PART_PATH: String = "res://acceptance/suites/m6/menu.json"
const CHECK: GDScript = preload("res://acceptance/checks/update_progress_check.gd")
const FRAME_LIMIT: int = 20000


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


func test_the_check_is_registered_and_the_step_is_in_the_menu_part() -> String:
	if not AcceptanceCheckFiles.judges().has(CHECK.CHECK):
		return "no check file judges %s: %s" % [CHECK.CHECK, AcceptanceCheckFiles.problem()]
	if not FileAccess.get_file_as_string(PART_PATH).contains("\"id\": \"%s\"" % CHECK.CHECK):
		return "%s has no step %s" % [PART_PATH, CHECK.CHECK]
	var suite: AcceptanceSuite = AcceptanceSuite.load_file(SUITE_PATH)
	if suite.error != "":
		return suite.error
	for found: AcceptanceStep in suite.steps:
		if found.id == CHECK.CHECK and found.checks[-1] != found.id:
			return "step %s checks %s; its own check must be last" % [found.id, found.checks]
	return ""


func test_the_runner_passes_the_step() -> String:
	var runner: AcceptanceRunner = _runner()
	var problem: String = ""
	if runner.reports.is_empty() or not runner.finished or runner.exit_code != AcceptanceRunner.EXIT_PASS \
			or not runner.reports[0].passed():
		problem = "exit %d: %s" % [runner.exit_code, "\n".join(runner.messages)]
	else:
		var measured: Dictionary = runner.reports[0].steps[0]["measurements"]
		if not str(measured.get("stalled", "")).contains("No data for 15 s, still trying"):
			problem = "the step measured no stall: %s" % [measured]
		elif not str(measured.get("menu_rows", "")).contains("of 2.0 MB"):
			problem = "the step measured no menu progress: %s" % [measured]
	for path: String in [CHECK.PROFILE_FILE, CHECK.FITTING_FILE,
			ProjectSettings.globalize_path(CHECK.DIR).path_join(UpdateDownload.APK_NAME)]:
		if problem == "" and FileAccess.file_exists(path):
			problem = "the step left %s behind" % path
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	if runner.main != null:
		runner.main.free()
	runner.free()
	return problem
