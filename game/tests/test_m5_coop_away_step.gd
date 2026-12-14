extends RefCounted

## The m5 `coop_away` step (#2394, PLT-7, decision record 0005): it is in the
## m5 suite, hosts the replay's four players, and the runner flies it headless
## in the main scene to a pass: the game goes on with ship 1 marked away and
## this headset away behind its overlay, the screenshots skipped.

const STEP_ID: String = "coop_away"
const FRAME_LIMIT: int = 4000


func test_the_runner_passes_the_step_with_the_mark_and_the_overlay() -> String:
	var found: AcceptanceStep = null
	var suites: Array[AcceptanceSuite] = AcceptanceSuite.load_named("m5")
	if suites.size() == 1 and suites[0].error == "":
		for step: AcceptanceStep in suites[0].steps:
			if step.id == STEP_ID:
				found = step
	if found == null or not found.coop_host or found.screenshot_ticks.size() != 2:
		return "m5 has no hosted %s step with two screenshots" % STEP_ID
	if found.screenshot_ticks[0] >= AcceptanceCoopHost.OWN_AWAY_TICK \
			or found.screenshot_ticks[1] <= AcceptanceCoopHost.OWN_AWAY_TICK:
		return "the screenshots at %s do not show the mark first and the overlay after" % [found.screenshot_ticks]
	var suite: AcceptanceSuite = AcceptanceSuite.new()
	suite.name = "m5"
	suite.steps.append(found)
	var runner: AcceptanceRunner = AcceptanceRunner.new()
	runner.quit_callback = func(_code: int) -> void: pass
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	main.get_node("XRRig").call("build")
	main.call("_ready")
	runner.setup(main, [suite] as Array[AcceptanceSuite], null)
	var frames: int = 0
	while not runner.finished and frames < FRAME_LIMIT:
		runner.process_frame()
		frames += 1
	var problem: String = ""
	if not runner.finished or runner.exit_code != AcceptanceRunner.EXIT_PASS:
		problem = "exit %d: %s" % [runner.exit_code, "\n".join(runner.messages)]
	else:
		var measured: Dictionary = runner.reports[0].steps[0]["measurements"]
		if measured.get("marks") != [PilotMark.AWAY, "", ""] or not measured.get("overlay_shown", false):
			problem = "measured %s" % measured
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	if runner.main != null:
		runner.main.free()
	runner.free()
	return problem
