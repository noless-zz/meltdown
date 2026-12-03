extends RefCounted

## The m6 `steep_view` step (#1777, part 1 of #1717; CMF-1, CMF-3, CMF-6,
## FLT-1, ARC-3, DEV-6, decision record 0005): lane-c's `m6/steep` part, run
## through the acceptance runner on the real scene. On preset 1, in the shaft
## at the start of generated seed 57, the replay rises then sinks with the
## nose level; the climb view is shown looking up and then down, and the
## flight's hash is the one the suite expects, so the view changed nothing the
## ship flew. The part's frame budget step is only checked for shape here: it
## needs a headset to measure.

const SUITE_PATH: String = "res://acceptance/suites/m6.json"
const PART_PATH: String = "res://acceptance/suites/m6/steep.json"
const CHECK: GDScript = preload("res://acceptance/checks/steep_view_check.gd")
const FRAMES_STEP: String = "steep_view_frames"
const FRAME_LIMIT: int = 4000


static func _steps(suite: AcceptanceSuite, ids: Array[String]) -> Array[AcceptanceStep]:
	var kept: Array[AcceptanceStep] = []
	for found: AcceptanceStep in suite.steps:
		if ids.has(found.id):
			kept.append(found)
	return kept


func test_the_part_is_in_m6_with_both_steps() -> String:
	if not AcceptanceCheckFiles.judges().has(CHECK.CHECK):
		return "no check file judges %s: %s" % [CHECK.CHECK, AcceptanceCheckFiles.problem()]
	var suite: AcceptanceSuite = AcceptanceSuite.load_file(SUITE_PATH)
	if suite.error != "":
		return suite.error
	if not suite.includes.has("m6/steep"):
		return "m6 does not include m6/steep: %s" % [suite.includes]
	var steps: Array[AcceptanceStep] = _steps(suite, [CHECK.CHECK, FRAMES_STEP] as Array[String])
	if steps.size() != 2:
		return "m6 has %d of the steep steps" % steps.size()
	for step: AcceptanceStep in steps:
		if step.preset != 1 or step.level_seed == AcceptanceStep.NO_SEED:
			return "%s does not fly preset 1 on a seed" % step.id
	if steps[0].checks[-1] != CHECK.CHECK:
		return "step %s checks %s; its own check must be last" % [steps[0].id, steps[0].checks]
	if not steps[1].checks.has("frame_budget") or not steps[1].loop_replay:
		return "%s does not measure a looping flight's frame budget: %s" % [FRAMES_STEP, steps[1].checks]
	return ""


func test_the_runner_passes_the_step_with_the_view_up_then_down() -> String:
	var suite: AcceptanceSuite = AcceptanceSuite.load_file(SUITE_PATH)
	suite.steps = _steps(suite, [CHECK.CHECK] as Array[String])
	var suites: Array[AcceptanceSuite] = [suite]
	var runner: AcceptanceRunner = AcceptanceRunner.new()
	runner.quit_callback = func(_code: int) -> void: pass
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	main.get_node("XRRig").call("build")
	main.call("_ready")
	runner.setup(main, suites, null)
	var frames: int = 0
	while not runner.finished and frames < FRAME_LIMIT:
		runner.process_frame()
		frames += 1
	var problem: String = ""
	if not runner.finished or runner.exit_code != AcceptanceRunner.EXIT_PASS or not runner.reports[0].passed():
		problem = "exit %d: %s" % [runner.exit_code, "\n".join(runner.messages)]
	else:
		var measured: Dictionary = runner.reports[0].steps[0]["measurements"]
		if int(measured.get("frames_up", 0)) == 0 or int(measured.get("frames_down", 0)) == 0:
			problem = "the view was not shown both ways: %s" % measured
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	main.free()
	runner.free()
	return problem
