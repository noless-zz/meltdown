extends RefCounted

## The m6 `base_hops` step (#1772, part 5 of #1757; CMF-3, CMF-8, CRW-2,
## decision record 0005): on preset 1 a lost run opens the hub in the home
## base room, and the stick alone hops the pilot through every station's place
## in the places' order and back to the first, the view moving only under a
## full cover, with a picture at each, whose words stood before it was taken
## (#3248). Headless, the pictures are noted as skipped and never fail the step.

const SUITE_PATH: String = "res://acceptance/suites/m6.json"
const STEP_ID: String = "base_hops"
## The idle replay, the destroyed screen's fade, the restart and the hops.
const FRAME_LIMIT: int = 20000

var _words: PictureWordsStood = null


func test_the_step_hops_through_every_place_on_preset_1() -> String:
	var runner: AcceptanceRunner = _run()
	var problem: String = ""
	if runner.reports.is_empty() or not runner.reports[0].passed():
		problem = "exit %d: %s" % [runner.exit_code, "\n".join(runner.messages)]
	else:
		var step: Dictionary = runner.reports[0].steps[0]
		var visited: Array = step["measurements"].get("visited", [])
		var places: HubPlaces = HubPlaces.load_for(HubRoomSpec.load_shipped())
		var order: Array[String] = places.order()
		order.append(places.stand.id)
		var wanted: Array = Array(order) + [order[0]]
		if JSON.stringify(visited) != JSON.stringify(wanted):
			problem = "visited %s, the places are %s" % [visited, order]
		if problem == "":
			problem = _words.problem(order.size())
		for id: String in order:
			var shot: String = str(step["measurements"].get("screenshot_%s" % id, "none"))
			if problem == "" and DisplayServer.get_name() == "headless" and not shot.begins_with("skipped base_hops_%s.png" % id):
				problem = "a headless run says of the picture at %s: %s" % [id, shot]
		if problem == "" and (runner.main.get("hub") as HubWiring).is_open():
			problem = "the check left the hub open"
	_done(runner)
	return problem


func test_the_step_is_on_preset_1() -> String:
	var suite: AcceptanceSuite = AcceptanceSuite.load_file(SUITE_PATH)
	for found: AcceptanceStep in suite.steps:
		if found.id == STEP_ID:
			return "" if found.preset == 1 else "the step flies preset %d" % found.preset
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
