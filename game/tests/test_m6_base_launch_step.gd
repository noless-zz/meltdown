extends RefCounted

## The m6 `base_launch` step (#1775, part 8 of #1757; RUN-8, CRW-2, decision
## record 0005): run through the acceptance runner on the real scene, a lost
## run opens the hub in the home base room with a suspended run waiting; the
## hangar door shows Resume, Launch and the first mine, the Launch station
## stands the pilot at the door, and Resume there resumes the waiting run's
## level. Opened again with no run waiting, Launch at the door launches.
## Headless, the door's picture is noted as skipped and never fails the step.

const PART_PATH: String = "res://acceptance/suites/m6/base.json"
const SUITE_PATH: String = "res://acceptance/suites/m6.json"
const CHECK: GDScript = preload("res://acceptance/checks/base_launch_check.gd")
## The idle replay, the destroyed screen's fade, the restart, the hops and both openings.
const FRAME_LIMIT: int = 30000


func test_the_check_is_registered_and_the_step_is_in_the_base_part() -> String:
	if not AcceptanceCheckFiles.judges().has(CHECK.CHECK):
		return "no check file judges %s: %s" % [CHECK.CHECK, AcceptanceCheckFiles.problem()]
	if not FileAccess.get_file_as_string(PART_PATH).contains("\"id\": \"%s\"" % CHECK.CHECK):
		return "%s has no step %s" % [PART_PATH, CHECK.CHECK]
	return ""


func test_the_step_presses_resume_and_launch_at_the_door() -> String:
	var runner: AcceptanceRunner = _run()
	var problem: String = ""
	if runner.reports.is_empty() or not runner.reports[0].passed():
		problem = "exit %d: %s" % [runner.exit_code, "\n".join(runner.messages)]
	else:
		var measured: Dictionary = runner.reports[0].steps[0]["measurements"]
		if measured.get("standing_at", "") != HubDoorPanel.PROP:
			problem = "the step stood the pilot at %s" % measured.get("standing_at", "")
		elif int(measured.get("resumed_level", 0)) != CHECK.LEVEL:
			problem = "the step resumed level %s" % measured.get("resumed_level", 0)
		elif measured.get("fresh_buttons", []) != [HubDoor.LAUNCH, HubDoor.FIRST_MINE]:
			problem = "with no run waiting the door showed %s" % [measured.get("fresh_buttons", [])]
		elif not measured.has("screenshot_door"):
			problem = "the step saved no picture of the door"
		elif DisplayServer.get_name() == "headless" and not str(measured["screenshot_door"]).begins_with("skipped"):
			problem = "a headless run claims a screenshot: %s" % measured["screenshot_door"]
	_done(runner)
	return problem


func _run() -> AcceptanceRunner:
	var suite: AcceptanceSuite = AcceptanceSuite.load_file(SUITE_PATH)
	var kept: Array[AcceptanceStep] = []
	for found: AcceptanceStep in suite.steps:
		if found.id == CHECK.CHECK:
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
	return runner


func _done(runner: AcceptanceRunner) -> void:
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	if runner.main != null:
		runner.main.free()
	runner.free()
