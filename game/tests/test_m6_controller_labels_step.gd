extends RefCounted

## The m6 `controller_labels` step (#1711, PLT-5, DEV-6, decision record
## 0005): lane-c's `m6/hands` part runs the `control_labels_clear` check, which
## now also fails on crossing leaders and on labels outside the view cone, on
## the real scene's rig in the resting grip and with the hands close. Its id is
## the G6 checklist step the owner re-marks in the headset. Its
## `control_label_poses` check holds each pose for a drawn frame and saves a
## screenshot of it (#1737), listed as skipped on the headless display.

const SUITE_PATH: String = "res://acceptance/suites/m6.json"
const STEP_ID: String = "controller_labels"
const CHECK: GDScript = preload("res://acceptance/checks/control_labels_check.gd")
const POSES_CHECK: GDScript = preload("res://acceptance/checks/control_label_poses_check.gd")
const SHOT_NAMES: Array[String] = ["resting_grip", "hands_close"]
const CHECKLIST: String = "res://data/checklists/g6.json"
const FRAME_LIMIT: int = 2000


static func _step() -> AcceptanceStep:
	var suite: AcceptanceSuite = AcceptanceSuite.load_file(SUITE_PATH)
	for found: AcceptanceStep in suite.steps:
		if found.id == STEP_ID:
			return found
	return null


func test_the_hands_part_runs_the_check_under_the_checklist_id() -> String:
	var step: AcceptanceStep = _step()
	if step == null:
		return "the m6 suite has no step %s" % STEP_ID
	if step.checks[-1] != CHECK.CHECK:
		return "step %s checks %s; %s must be last" % [STEP_ID, step.checks, CHECK.CHECK]
	if not step.checks.has(POSES_CHECK.CHECK):
		return "step %s checks %s, not %s" % [STEP_ID, step.checks, POSES_CHECK.CHECK]
	return "" if FileAccess.get_file_as_string(CHECKLIST).contains("\"id\": \"%s\"" % STEP_ID) \
		else "the G6 checklist has no step %s" % STEP_ID


func test_the_runner_passes_the_step_on_the_main_scene() -> String:
	var suite: AcceptanceSuite = AcceptanceSuite.load_file(SUITE_PATH)
	var kept: Array[AcceptanceStep] = []
	for found: AcceptanceStep in suite.steps:
		if found.id == STEP_ID:
			kept.append(found)
	suite.steps = kept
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
	if problem == "":
		problem = _pose_shots_skipped(runner.reports[0].steps[0])
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	main.free()
	return problem


## Headless, both pose screenshots are listed by name as skipped, not saved, and the
## poses check is skipped, not passed (decision record 0005).
static func _pose_shots_skipped(step: Dictionary) -> String:
	var shots: Array = step.get("screenshots", [])
	if shots.size() != SHOT_NAMES.size():
		return "the step listed screenshots %s" % [shots]
	for index: int in shots.size():
		var shot: Dictionary = shots[index]
		if shot.get("name") != SHOT_NAMES[index] or not shot.has("skipped") or shot.has("path"):
			return "screenshot %d is %s, expected %s skipped" % [index, shot, SHOT_NAMES[index]]
	if not str(step.get("message", "")).contains("%s: poses held, no screenshot" % POSES_CHECK.CHECK):
		return "the poses check was not skipped: %s" % [step]
	return ""
