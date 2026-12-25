extends RefCounted

## The m6 `tavern_place` step (#3004; CRW-5, CMF-3, decision record 0005): on
## preset 1 the stick hops the pilot to the place in the tavern, a miner he points
## at tells his story, and the stick leads back. Headless the picture is noted as
## skipped and never fails the step.

const SUITE_PATH: String = "res://acceptance/suites/m6.json"
const STEP_ID: String = "tavern_place"
const FRAME_LIMIT: int = 20000


func test_the_stick_leads_into_the_tavern_and_back_on_preset_1() -> String:
	var suite: AcceptanceSuite = AcceptanceSuite.load_file(SUITE_PATH)
	suite.steps = suite.steps.filter(func(step: AcceptanceStep) -> bool: return step.id == STEP_ID)
	if suite.steps.size() != 1 or suite.steps[0].preset != 1:
		return "m6 has no one step %s on preset 1" % STEP_ID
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
	if runner.reports.is_empty() or not runner.reports[0].passed():
		problem = "exit %d: %s" % [runner.exit_code, "\n".join(runner.messages)]
	else:
		var measured: Dictionary = runner.reports[0].steps[0]["measurements"]
		if str(measured.get("words", "")).length() < 10:
			problem = "no story was read: %s" % measured
		elif (main.get("hub") as HubWiring).is_open() or main.get_node("XRRig").has_meta(AimHand.SCRIPTED_META):
			problem = "the check left the base open or the hand scripted"
		else:
			print("  %s: %s" % [STEP_ID, runner.reports[0].steps[0]["message"]])
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	main.free()
	runner.free()
	return problem
