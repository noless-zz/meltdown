extends RefCounted

## The m6 `base_walk_reach` step (#2538, part 2 of #2519; CMF-8, CRW-2,
## decision record 0005): on preset 3 the sticks walk the pilot from the seat
## through the gap between the ship and the Workbench, round the ship's far
## end and up its other side back to the seat, upright and on the floor. Each
## leg of the route stands clear of everything drawn. The words in each picture
## stood before it was taken (#3303). Headless, the pictures are noted as
## skipped and never fail the step.

const SUITE_PATH: String = "res://acceptance/suites/m6.json"
const STEP_ID: String = "base_walk_reach"
const CHECK: GDScript = preload("res://acceptance/checks/base_walk_reach_check.gd")
## The idle replay, the destroyed screen's fade, the restart and the walk.
const FRAME_LIMIT: int = 20000

var _words: PictureWordsStood = null


func test_the_step_walks_round_the_ship_on_preset_3() -> String:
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
			if problem == "" and DisplayServer.get_name() == "headless" and not shot.begins_with("skipped base_walk_reach_%s.png" % point):
				problem = "a headless run says of the picture at the %s: %s" % [point, shot]
		if problem == "" and (runner.main.get("hub") as HubWiring).is_open():
			problem = "the check left the hub open"
	_done(runner)
	return problem


func test_the_step_is_in_look_on_preset_3() -> String:
	if not FileAccess.get_file_as_string("res://acceptance/suites/m6/look.json").contains("\"%s\"" % STEP_ID):
		return "m6/look.json has no %s step" % STEP_ID
	var suite: AcceptanceSuite = AcceptanceSuite.load_file(SUITE_PATH)
	for found: AcceptanceStep in suite.steps:
		if found.id == STEP_ID:
			return "" if found.preset == 3 else "the step walks on preset %d" % found.preset
	return "m6 has no %s step" % STEP_ID


func test_every_leg_of_the_route_is_clear_of_everything_drawn() -> String:
	var spec: HubRoomSpec = HubRoomSpec.load_shipped()
	var walk: BaseWalk = BaseWalk.new(spec, HubPlaces.load_for(spec), BaseWalkSettings.load_file())
	for leg: int in CHECK.ROUTE.size() - 1:
		var from: Vector2 = CHECK.ROUTE[leg][1]
		var to: Vector2 = CHECK.ROUTE[leg + 1][1]
		for i: int in 101:
			var at: Vector2 = from.lerp(to, i / 100.0)
			if not walk.floor_.can_stand(at):
				return "the leg %s > %s is blocked at %s" % [CHECK.ROUTE[leg][0], CHECK.ROUTE[leg + 1][0], at]
	return ""


func test_the_route_passes_between_the_ship_and_the_workbench() -> String:
	var spec: HubRoomSpec = HubRoomSpec.load_shipped()
	var bench: Vector3 = Vector3.ZERO
	for piece: Dictionary in spec.props:
		if piece["id"] == "workbench_base":
			bench = piece["position"]
	var ship: Vector3 = (spec.ship as Dictionary)["position"]
	for leg: int in CHECK.ROUTE.size() - 1:
		var from: Vector2 = CHECK.ROUTE[leg][1]
		var to: Vector2 = CHECK.ROUTE[leg + 1][1]
		# A leg crossing the line from the ship's middle to the bench's, between the two.
		var cross: Variant = Geometry2D.segment_intersects_segment(from, to, Vector2(ship.x, ship.z), Vector2(bench.x, bench.z))
		if cross != null:
			return ""
	return "no leg passes between the ship and the Workbench"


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
