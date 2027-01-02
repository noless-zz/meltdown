extends RefCounted

## The m6 `base_walk` step (#1774, part 7 of #1757; CMF-8, CRW-2, decision
## record 0005): on preset 3 a lost run opens the hub in the home base room,
## and the left stick walks and the right stick turns the pilot from the seat
## through the doorway into the tavern and back, upright and on the floor,
## with a picture at each point, whose words stood before it was taken (#3303).
## Headless, the pictures are noted as skipped and never fail the step.

const SUITE_PATH: String = "res://acceptance/suites/m6.json"
const STEP_ID: String = "base_walk"
const CHECK: GDScript = preload("res://acceptance/checks/base_walk_check.gd")
## The idle replay, the destroyed screen's fade, the restart and the walk.
const FRAME_LIMIT: int = 20000

var _words: PictureWordsStood = null


func test_the_step_walks_to_the_tavern_and_back_on_preset_3() -> String:
	var runner: AcceptanceRunner = _run()
	var problem: String = ""
	if runner.reports.is_empty() or not runner.reports[0].passed():
		problem = "exit %d: %s" % [runner.exit_code, "\n".join(runner.messages)]
	else:
		var step: Dictionary = runner.reports[0].steps[0]
		var reached: Array = step["measurements"].get("reached", [])
		var wanted: Array = CHECK.ROUTE.map(func(point: Array) -> String: return point[0])
		if JSON.stringify(reached) != JSON.stringify(wanted):
			problem = "reached %s, the route is %s" % [reached, wanted]
		if problem == "":
			problem = _words.problem(wanted.size())
		for point: Variant in wanted:
			var shot: String = str(step["measurements"].get("screenshot_%s" % point, "none"))
			if problem == "" and DisplayServer.get_name() == "headless" and not shot.begins_with("skipped base_walk_%s.png" % point):
				problem = "a headless run says of the picture at the %s: %s" % [point, shot]
		if problem == "" and (runner.main.get("hub") as HubWiring).is_open():
			problem = "the check left the hub open"
	_done(runner)
	return problem


func test_the_step_is_on_preset_3() -> String:
	var suite: AcceptanceSuite = AcceptanceSuite.load_file(SUITE_PATH)
	for found: AcceptanceStep in suite.steps:
		if found.id == STEP_ID:
			return "" if found.preset == 3 else "the step walks on preset %d" % found.preset
	return "m6 has no %s step" % STEP_ID


func _run() -> AcceptanceRunner:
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
	_words = PictureWordsStood.new(runner)
	var frames: int = 0
	while not runner.finished and frames < FRAME_LIMIT:
		runner.process_frame()
		_words.frame_ended()
		frames += 1
	return runner


func _done(runner: AcceptanceRunner) -> void:
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	if runner.main != null:
		runner.main.free()
	runner.free()
