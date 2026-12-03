extends RefCounted

## The m6 `steep_headlight` step (#1778, part 2 of #1717; CMB-5, CMF-1, CMF-6,
## ARC-3, DEV-6, decision record 0005): in lane-c's `m6/steep` part, run
## through the acceptance runner on the real scene. On preset 1, in the shaft
## at the start of generated seed 57, the replay rises then sinks with the nose
## level; the headlight tilts up and then down within its limit, and the
## flight's hash is `steep_view`'s, so the beam changed nothing the ship flew.

const SUITE_PATH: String = "res://acceptance/suites/m6.json"
const CHECK: GDScript = preload("res://acceptance/checks/steep_headlight_check.gd")
const FRAME_LIMIT: int = 4000


static func _step(suite: AcceptanceSuite, id: String) -> AcceptanceStep:
	for found: AcceptanceStep in suite.steps:
		if found.id == id:
			return found
	return null


func test_the_step_is_in_m6_on_preset_1_with_a_rising_screenshot() -> String:
	if not AcceptanceCheckFiles.judges().has(CHECK.CHECK):
		return "no check file judges %s: %s" % [CHECK.CHECK, AcceptanceCheckFiles.problem()]
	var suite: AcceptanceSuite = AcceptanceSuite.load_file(SUITE_PATH)
	if suite.error != "":
		return suite.error
	var step: AcceptanceStep = _step(suite, CHECK.CHECK)
	var view: AcceptanceStep = _step(suite, "steep_view")
	if step == null or view == null:
		return "m6 lacks steep_headlight or steep_view"
	if step.preset != 1 or step.level_seed != view.level_seed or step.replay_path != view.replay_path:
		return "steep_headlight does not fly steep_view's flight on preset 1"
	if step.checks[-1] != CHECK.CHECK or not step.checks.has("final_hash"):
		return "steep_headlight checks %s" % [step.checks]
	if step.expected_hash != view.expected_hash:
		return "steep_headlight expects hash %d, steep_view %d" % [step.expected_hash, view.expected_hash]
	if step.screenshot_ticks.is_empty() or step.screenshot_ticks.max() > 80:
		return "no screenshot while rising (the first 80 ticks): %s" % [step.screenshot_ticks]
	return ""


func test_the_runner_passes_the_step_with_the_beam_up_then_down() -> String:
	var suite: AcceptanceSuite = AcceptanceSuite.load_file(SUITE_PATH)
	suite.steps = [_step(suite, CHECK.CHECK)] as Array[AcceptanceStep]
	var suites: Array[AcceptanceSuite] = [suite]
	var runner: AcceptanceRunner = AcceptanceRunner.new()
	runner.quit_callback = func(_code: int) -> void: pass
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	var rig: Node = main.get_node("XRRig")
	rig.call("build")
	main.call("_ready")
	runner.setup(main, suites, null)
	var frames: int = 0
	while not runner.finished and frames < FRAME_LIMIT:
		runner.process_frame()
		# Out of the tree the rig's own `_process` does not run; ease as it would.
		rig.call("place_headlight", ShipState.TICK_DT)
		frames += 1
	var problem: String = ""
	if not runner.finished or runner.exit_code != AcceptanceRunner.EXIT_PASS or not runner.reports[0].passed():
		problem = "exit %d: %s" % [runner.exit_code, "\n".join(runner.messages)]
	else:
		var measured: Dictionary = runner.reports[0].steps[0]["measurements"]
		if float(measured.get("tilt_up_deg", 0.0)) <= 0.0 or float(measured.get("tilt_down_deg", 0.0)) >= 0.0:
			problem = "the beam did not tilt both ways: %s" % measured
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	main.free()
	runner.free()
	return problem
