extends RefCounted

## The m5 `coop_suspend` step (#3210, RUN-8, MP-1, decision record 0005): it is in the m5
## suite, the runner flies it headless and it passes with the scene in the host's seat and
## both pilots home from the shaft panel, the screenshot skipped and the kept run's file gone.

const TreeStep: GDScript = preload("res://tests/test_m6_workbench_tree_step.gd")
const Check: GDScript = preload("res://acceptance/checks/coop_suspend_check.gd")
const STEP_ID: String = "coop_suspend"


static func _step() -> AcceptanceStep:
	var suites: Array[AcceptanceSuite] = AcceptanceSuite.load_named("m5")
	if suites.size() != 1 or suites[0].error != "":
		return null
	for found: AcceptanceStep in suites[0].steps:
		if found.id == STEP_ID:
			return found
	return null


func test_the_runner_passes_the_step_with_both_pilots_home() -> String:
	var found: AcceptanceStep = _step()
	if found == null:
		return "m5 has no %s step" % STEP_ID
	if found.checks[-1] != Check.CHECK:
		return "the step checks %s" % [found.checks]
	var suite: AcceptanceSuite = AcceptanceSuite.new()
	suite.name = "m5"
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
	while not runner.finished and frames < TreeStep.FRAME_LIMIT * 4:
		runner.process_frame()
		words.frame_ended()
		frames += 1
	var problem: String = ""
	var hub: HubWiring = main.get("hub") as HubWiring
	if not runner.finished or runner.exit_code != AcceptanceRunner.EXIT_PASS:
		problem = "exit %d: %s" % [runner.exit_code, "\n".join(runner.messages)]
	else:
		var measured: Dictionary = runner.reports[0].steps[0]["measurements"]
		if not str(measured.get("screenshot_asked", "")).begins_with("skipped"):
			problem = "a headless run saved a screenshot: %s" % measured
		elif hub.is_open() or FileAccess.file_exists(Check.KEPT_FILE):
			problem = "the step left the hub open or its kept run behind"
	if problem == "":
		problem = words.problem(1)
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	if runner.main != null:
		runner.main.free()
	runner.free()
	return problem
