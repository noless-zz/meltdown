extends RefCounted

## The m5 `base_card_shown` step (#3293, COOP-7, decision record 0005): it is in
## the m5 suite, the runner flies it headless, and it shows a made-up pilot's
## base and the pilot's own again, the pictures noted as skipped.

const TreeStep: GDScript = preload("res://tests/test_m6_workbench_tree_step.gd")
const Check: GDScript = preload("res://acceptance/checks/base_card_shown_check.gd")


func test_the_runner_passes_the_step_with_the_pilot_home_again() -> String:
	var suites: Array[AcceptanceSuite] = AcceptanceSuite.load_named("m5")
	if suites.size() != 1 or suites[0].error != "":
		return "the m5 suite is not read"
	suites[0].steps = suites[0].steps.filter(func(step: AcceptanceStep) -> bool: return step.id == Check.CHECK)
	if suites[0].steps.size() != 1 or suites[0].steps[0].checks[-1] != Check.CHECK:
		return "m5 has no %s step" % Check.CHECK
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
	if not runner.finished or runner.exit_code != AcceptanceRunner.EXIT_PASS:
		problem = "exit %d: %s" % [runner.exit_code, "\n".join(runner.messages)]
	else:
		var measured: Dictionary = runner.reports[0].steps[0]["measurements"]
		for view: String in ["seat", "ship", "tavern", "log"]:
			if problem == "" and not str(measured.get("screenshot_%s" % view, "")).begins_with("skipped"):
				problem = "a headless run saved a picture: %s" % measured
		if problem == "" and (main.get("hub") as HubWiring).is_open():
			problem = "the step left the base open"
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	if runner.main != null:
		runner.main.free()
	runner.free()
	return problem
