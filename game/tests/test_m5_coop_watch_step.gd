extends RefCounted

## The m5 `coop_watch` step (#3198, MP-1, MP-10, COOP-4, decision records 0005 and 0029): it is in the m5
## suite, the runner flies it headless and it passes, with the bot watched in every view
## and the scene's own level put back.

const TreeStep: GDScript = preload("res://tests/test_m6_workbench_tree_step.gd")
const Check: GDScript = preload("res://acceptance/checks/coop_watch_check.gd")
const STEP_ID: String = "coop_watch"


static func _suite() -> AcceptanceSuite:
	var suites: Array[AcceptanceSuite] = AcceptanceSuite.load_named("m5")
	if suites.size() != 1 or suites[0].error != "":
		return null
	for found: AcceptanceStep in suites[0].steps:
		if found.id == STEP_ID:
			var suite: AcceptanceSuite = AcceptanceSuite.new()
			suite.name = "m5"
			suite.steps.append(found)
			return suite
	return null


func test_the_runner_passes_the_step_and_puts_the_scene_back() -> String:
	var suite: AcceptanceSuite = _suite()
	if suite == null or suite.steps[0].checks[-1] != Check.CHECK:
		return "m5 has no %s step that ends in its check" % STEP_ID
	var suites: Array[AcceptanceSuite] = [suite]
	var runner: AcceptanceRunner = AcceptanceRunner.new()
	runner.quit_callback = func(_code: int) -> void: pass
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	main.get_node("XRRig").call("build")
	main.call("_ready")
	runner.setup(main, suites, null)
	var frames: int = 0
	while not runner.finished and frames < TreeStep.FRAME_LIMIT * 4:
		runner.process_frame()
		frames += 1
	var problem: String = ""
	var destroyed: DestroyedWiring = main.get("destroyed") as DestroyedWiring
	if not runner.finished or runner.exit_code != AcceptanceRunner.EXIT_PASS:
		problem = "exit %d: %s" % [runner.exit_code, "\n".join(runner.messages)]
	else:
		var measured: Dictionary = runner.reports[0].steps[0]["measurements"]
		if not str(measured.get("behind_screenshot", "")).contains("no frame was drawn"):
			problem = "a headless run saved a screenshot: %s" % measured
		elif (main.get("level_start") as LevelStart).coop_flown != null or destroyed.end_screen_up():
			problem = "the step left the scene in the co-op game"
		elif FileAccess.file_exists(Check.PROFILE_FILE):
			problem = "the step left its scratch profile"
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	if runner.main != null:
		runner.main.free()
	runner.free()
	return problem
