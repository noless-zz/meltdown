extends RefCounted

## The m6 `tavern_story_point` and `tavern_story_walk` steps (#2939; CRW-5,
## CMF-3, decision record 0005): on preset 1 the pilot points at a miner from
## the doorway's fixed place, on preset 3 he walks up to one, and each time that
## miner's story shows and goes again. Headless the pictures are noted as
## skipped and never fail the step.

const SUITE_PATH: String = "res://acceptance/suites/m6.json"
const PRESETS: Dictionary[String, int] = {"tavern_story_point": 1, "tavern_story_walk": 3}
const FRAME_LIMIT: int = 20000


func test_pointing_from_the_doorways_place_on_preset_1() -> String:
	return _problem("tavern_story_point")


func test_walking_up_to_a_miner_on_preset_3() -> String:
	return _problem("tavern_story_walk")


func _problem(step_id: String) -> String:
	var suite: AcceptanceSuite = AcceptanceSuite.load_file(SUITE_PATH)
	suite.steps = suite.steps.filter(func(step: AcceptanceStep) -> bool: return step.id == step_id)
	if suite.steps.size() != 1 or suite.steps[0].preset != PRESETS[step_id]:
		return "m6 has no one step %s on preset %d" % [step_id, PRESETS[step_id]]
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
		var hub: HubWiring = main.get("hub") as HubWiring
		if str(measured.get("words", "")).length() < 10:
			problem = "no story was read: %s" % measured
		elif DisplayServer.get_name() == "headless" and not str(measured.get("screenshot_sign", "")).begins_with("skipped"):
			problem = "a headless run claims a picture: %s" % measured
		elif hub.is_open() or hub.stories.sign.visible or main.get_node("XRRig").has_meta(AimHand.SCRIPTED_META):
			problem = "the check left the base open, the sign up or the hand scripted"
		else:
			print("  %s: %s" % [step_id, runner.reports[0].steps[0]["message"]])
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	main.free()
	runner.free()
	return problem
