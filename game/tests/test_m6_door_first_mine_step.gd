extends RefCounted

## The m6 `door_first_mine` step (#1920, part 2 of #1837; RUN-1, CRW-2,
## decision record 0005): run through the acceptance runner on the real scene,
## a lost run opens the base on the next run; at the hangar door A on the first
## mine twice picks the second of the three offered shafts, the door names it,
## and Launch flies it into level 1 on the same run seed. Headless, the door's
## picture is noted as skipped and never fails the step.

const PART_PATH: String = "res://acceptance/suites/m6/base.json"
const SUITE_PATH: String = "res://acceptance/suites/m6.json"
const CHECK: GDScript = preload("res://acceptance/checks/door_first_mine_check.gd")
## The idle replay, the destroyed screen's fade, the restart, the hop and the launch.
const FRAME_LIMIT: int = 30000


func test_the_check_is_registered_and_the_step_names_its_preset() -> String:
	if not AcceptanceCheckFiles.judges().has(CHECK.CHECK):
		return "no check file judges %s: %s" % [CHECK.CHECK, AcceptanceCheckFiles.problem()]
	var suite: AcceptanceSuite = AcceptanceSuite.load_file(SUITE_PATH)
	for found: AcceptanceStep in suite.steps:
		if found.id == CHECK.CHECK:
			return "" if FileAccess.get_file_as_string(PART_PATH).contains("\"id\": \"%s\"" % CHECK.CHECK) \
				else "the step is not in %s" % PART_PATH
	return "%s has no step %s" % [SUITE_PATH, CHECK.CHECK]


func test_the_step_picks_the_second_shaft_at_the_door_and_flies_it() -> String:
	var runner: AcceptanceRunner = _run()
	var problem: String = ""
	if runner.reports.is_empty() or not runner.reports[0].passed():
		problem = "exit %d: %s" % [runner.exit_code, "\n".join(runner.messages)]
	else:
		var measured: Dictionary = runner.reports[0].steps[0]["measurements"]
		var offer: Array = measured.get("offer", [])
		if offer.size() != 3 or measured.get("picked", "") != offer[CHECK.PICKED]:
			problem = "the step picked %s from %s" % [measured.get("picked", ""), offer]
		elif measured.get("flown", "") != offer[CHECK.PICKED]:
			problem = "the step flew %s" % measured.get("flown", "")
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
