extends RefCounted

## The m5 `coop_run` step (#2391, RUN-1, MP-1, decision record 0005): it is
## in the m5 suite, the runner flies it headless and it passes with a host
## and a bot joiner reaching one shaft offer, the host's choice taken, both
## flying level 2 on one seed, the panel naming the host's pilot, the screenshot skipped and the panel closed.
## Before that the escape screen of level 2 has its rows on the board (#3078).

const TreeStep: GDScript = preload("res://tests/test_m6_workbench_tree_step.gd")
const Check: GDScript = preload("res://acceptance/checks/coop_run_check.gd")
const BoardCheck: GDScript = preload("res://acceptance/checks/coop_escape_board_check.gd")
const STEP_ID: String = "coop_run"


static func _step() -> AcceptanceStep:
	var suites: Array[AcceptanceSuite] = AcceptanceSuite.load_named("m5")
	if suites.size() != 1 or suites[0].error != "":
		return null
	for found: AcceptanceStep in suites[0].steps:
		if found.id == STEP_ID:
			return found
	return null


func test_the_runner_passes_the_step_with_one_offer_and_one_seed() -> String:
	var found: AcceptanceStep = _step()
	if found == null:
		return "m5 has no %s step" % STEP_ID
	if found.checks[-1] != Check.CHECK or not found.checks.has(BoardCheck.CHECK):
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
		if not str(measured.get("screenshot_offer", "")).begins_with("skipped"):
			problem = "a headless run saved a screenshot: %s" % measured
		elif measured.get("rows_2_pilots") != 4 or measured.get("rows_4_pilots") != 6:
			problem = "the escapes of level 2 were not measured: %s" % measured
		elif not str(measured.get("escape_two_pilots_screenshot", "")).begins_with("no frame was drawn") \
				or not str(measured.get("escape_four_pilots_screenshot", "")).begins_with("no frame was drawn"):
			problem = "a headless run claims a picture of the escape: %s" % measured
		elif str(measured.get("offered", "")) == "" or measured.get("offered") != measured.get("bot_offered"):
			problem = "the offers were %s" % measured
		elif str(measured.get("chosen", "")) == "":
			problem = "no shaft was chosen: %s" % measured
		elif str(measured.get("picked_text", "")) != "You picked this":
			problem = "the host's panel did not say who picked: %s" % measured
		elif destroyed.escape.choice.is_open():
			problem = "the step left the shaft panel open"
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	if runner.main != null:
		runner.main.free()
	runner.free()
	return problem
