extends RefCounted

## The m5 `coop_mute` step (#3111, MP-9, decision record 0005): it is in the m5 suite,
## the runner flies it headless and it passes with the scene in the joiner's seat, the
## host's voice muted from the menu and back, the screenshot skipped.

const TreeStep: GDScript = preload("res://tests/test_m6_workbench_tree_step.gd")
const Check: GDScript = preload("res://acceptance/checks/coop_mute_check.gd")
const STEP_ID: String = "coop_mute"


static func _step() -> AcceptanceStep:
	var suites: Array[AcceptanceSuite] = AcceptanceSuite.load_named("m5")
	if suites.size() != 1 or suites[0].error != "":
		return null
	for found: AcceptanceStep in suites[0].steps:
		if found.id == STEP_ID:
			return found
	return null


func test_the_runner_passes_the_step_with_the_host_muted_and_heard_again() -> String:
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
	if not runner.finished or runner.exit_code != AcceptanceRunner.EXIT_PASS:
		problem = "exit %d: %s" % [runner.exit_code, "\n".join(runner.messages)]
	else:
		var measured: Dictionary = runner.reports[0].steps[0]["measurements"]
		if not str(measured.get("screenshot_muted", "")).begins_with("skipped"):
			problem = "a headless run saved a screenshot: %s" % measured
		elif (measured["heard"] as Dictionary).get("muted", -1) != 0 or (main.get("dev_menu") as DevMenuWiring).is_open():
			problem = "the step heard %s and left the menu open: %s" % [measured["heard"],
				(main.get("dev_menu") as DevMenuWiring).is_open()]
		elif (measured["heard"] as Dictionary).get("on_radio", 0) <= 0:
			problem = "the host who is out was not heard: %s" % measured["heard"]
	if problem == "":
		problem = words.problem(1)
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	if runner.main != null:
		runner.main.free()
	runner.free()
	return problem
