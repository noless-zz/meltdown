extends RefCounted

## The m6 `headlight_switch` step (#1602; CMB-5, PLT-5, DEV-6, decision record
## 0005): in lane-c's `m6/hands` part, run through the acceptance runner on the
## real scene. A scripted press of Y turns the headlight off, a second turns it
## on again, and the check reads both from the recording and the rig's light.

const SUITE_PATH: String = "res://acceptance/suites/m6.json"
const CHECK: GDScript = preload("res://acceptance/checks/headlight_switch_check.gd")
const FRAME_LIMIT: int = 2000


static func _step(suite: AcceptanceSuite, id: String) -> AcceptanceStep:
	for found: AcceptanceStep in suite.steps:
		if found.id == id:
			return found
	return null


func test_the_step_is_in_m6_and_presses_y_twice() -> String:
	if not AcceptanceCheckFiles.judges().has(CHECK.CHECK):
		return "no check file judges %s: %s" % [CHECK.CHECK, AcceptanceCheckFiles.problem()]
	var suite: AcceptanceSuite = AcceptanceSuite.load_file(SUITE_PATH)
	if suite.error != "":
		return suite.error
	var step: AcceptanceStep = _step(suite, CHECK.CHECK)
	if step == null:
		return "m6 lacks headlight_switch"
	if step.checks[-1] != CHECK.CHECK or step.controls_path == "":
		return "headlight_switch checks %s with controls '%s'" % [step.checks, step.controls_path]
	return ""


func test_the_judge_wants_off_and_on_again() -> String:
	var cases: Dictionary = {
		[2, 2, true, true]: "",
		[1, 1, false, false]: "the recording holds 1 presses of the switch, want 2",
		[2, 0, true, true]: "the light changed 0 times for 2 presses",
		[2, 2, true, false]: "after the second press the ship's light is on and the lamp dark",
	}
	for args: Array in cases:
		var got: String = CHECK.judge(args[0], args[1], args[2], args[3])
		if got != cases[args]:
			return "%s: got '%s'" % [args, got]
	return ""


func test_the_runner_passes_the_step() -> String:
	var suite: AcceptanceSuite = AcceptanceSuite.load_file(SUITE_PATH)
	suite.steps = [_step(suite, CHECK.CHECK)] as Array[AcceptanceStep]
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
		if int(measured.get("presses", 0)) != 2 or int(measured.get("light_changes", 0)) != 2:
			problem = "measured %s" % measured
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	main.free()
	runner.free()
	return problem
