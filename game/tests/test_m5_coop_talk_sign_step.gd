extends RefCounted

## The m5 `coop_talk_sign` step (#3271, MP-9, decision record 0005): it is in the m5
## suite, the runner flies it headless and it passes with the scene in the joiner's
## seat, the talk sign in each of its states and the screenshots skipped.

const TreeStep: GDScript = preload("res://tests/test_m6_workbench_tree_step.gd")
const Check: GDScript = preload("res://acceptance/checks/coop_talk_sign_check.gd")
const STEP_ID: String = "coop_talk_sign"


static func _step() -> AcceptanceStep:
	var suites: Array[AcceptanceSuite] = AcceptanceSuite.load_named("m5")
	if suites.size() != 1 or suites[0].error != "":
		return null
	for found: AcceptanceStep in suites[0].steps:
		if found.id == STEP_ID:
			return found
	return null


func test_the_runner_passes_the_step_with_every_sign_shown() -> String:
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
	var own: VoiceMicPermission = (main.get("voice") as VoiceWiring).permission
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
		if not str(measured.get("screenshot_no_sound", "")).begins_with("skipped"):
			problem = "a headless run saved a screenshot: %s" % measured
		elif (measured["signs"] as Dictionary).size() != 4:
			problem = "the step saw the signs %s" % measured["signs"]
		elif (main.get("voice") as VoiceWiring).permission != own:
			problem = "the step left its own permission in the scene"
	if problem == "":
		problem = words.problem(4)
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	if runner.main != null:
		runner.main.free()
	runner.free()
	return problem
