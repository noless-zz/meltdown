extends RefCounted

## The m5 `coop_station` step (#2297, MP-4, MP-5, CRW-2, decision record
## 0005): it is in the m5 suite, the runner flies it headless and it passes
## with the Co-op station opened on its first screen and on the host's lobby,
## its screenshots skipped, leaving the hub closed, no scratch files and the
## station's lobby left.

const TreeStep: GDScript = preload("res://tests/test_m6_workbench_tree_step.gd")
const Check: GDScript = preload("res://acceptance/checks/coop_station_check.gd")
const STEP_ID: String = "coop_station"


static func _step() -> AcceptanceStep:
	var suites: Array[AcceptanceSuite] = AcceptanceSuite.load_named("m5")
	if suites.size() != 1 or suites[0].error != "":
		return null
	for found: AcceptanceStep in suites[0].steps:
		if found.id == STEP_ID:
			return found
	return null


func test_the_runner_passes_the_step_and_leaves_no_scratch_files() -> String:
	var found: AcceptanceStep = _step()
	if found == null:
		return "m5 has no %s step" % STEP_ID
	if found.checks[-1] != Check.CHECK:
		return "the step checks %s" % [found.checks]
	var suite: AcceptanceSuite = AcceptanceSuite.new()
	suite.name = "m5"
	suite.steps.append(found)
	var suites: Array[AcceptanceSuite] = [suite]
	var runner: AcceptanceRunner = AcceptanceRunner.new()
	runner.quit_callback = func(_code: int) -> void: pass
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	main.get_node("XRRig").call("build")
	main.call("_ready")
	runner.setup(main, suites, null)
	var words: PictureWordsStood = PictureWordsStood.new(runner)
	var frames: int = 0
	while not runner.finished and frames < TreeStep.FRAME_LIMIT * 4:
		runner.process_frame()
		words.frame_ended()
		frames += 1
	var problem: String = ""
	var hub: HubWiring = main.get("hub") as HubWiring
	if not runner.finished or runner.exit_code != AcceptanceRunner.EXIT_PASS:
		problem = "exit %d: %s" % [runner.exit_code, "\n".join(runner.messages)]
	else:
		var measured: Dictionary = runner.reports[0].steps[0]["measurements"]
		if not str(measured.get("screenshot_first", "")).begins_with("skipped") \
				or not str(measured.get("screenshot_lobby", "")).begins_with("skipped"):
			problem = "a headless run saved a screenshot: %s" % measured
		elif (measured.get("lobby_screen", []) as Array).size() < 3:
			problem = "the lobby showed %s" % [measured.get("lobby_screen", [])]
		elif hub.is_open():
			problem = "the step left the hub open"
		elif hub.coop == null or hub.coop.lobby != null:
			problem = "the step left the Co-op station's lobby up"
	for path: String in [Check.PROFILE_FILE, Check.FITTING_FILE, Check.KEPT_FILE]:
		if FileAccess.file_exists(path):
			problem = "the step left %s behind" % path
	if problem == "":
		problem = words.problem(2)
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	if runner.main != null:
		runner.main.free()
	runner.free()
	return problem
