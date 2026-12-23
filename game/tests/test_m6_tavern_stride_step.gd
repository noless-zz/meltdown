extends RefCounted

## The m6 `tavern_stride` step (#2836; CRW-2, DEV-6, decision record 0005): one
## walker of the tavern drawn at two moments half a step apart must show his legs
## moved. Headless the step says it skipped the check, never that it passed, and
## what is tested here is the way to the pictures and how they are judged.

const CHECK: GDScript = preload("res://acceptance/checks/tavern_stride_check.gd")
const SUITE_PATH: String = "res://acceptance/suites/m6.json"
const STEP_ID: String = "tavern_stride"
const FRAME_LIMIT: int = 20000
## No miner, pillar or barrel is nearer than this to the walker or to the line from him to the eye.
const CLEAR_M: float = 1.0


func test_headless_the_step_skips_the_check_and_puts_the_crowd_back() -> String:
	if DisplayServer.get_name() != "headless":
		return ""
	var suite: AcceptanceSuite = AcceptanceSuite.load_file(SUITE_PATH)
	suite.steps = suite.steps.filter(func(step: AcceptanceStep) -> bool: return step.id == STEP_ID)
	if suite.steps.size() != 1:
		return "m6 has %d steps %s" % [suite.steps.size(), STEP_ID]
	var runner: AcceptanceRunner = AcceptanceRunner.new()
	runner.quit_callback = func(_code: int) -> void: pass
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	main.get_node("XRRig").call("build")
	main.call("_ready")
	runner.setup(main, [suite] as Array[AcceptanceSuite], null)
	var frames: int = 0
	while not runner.finished and frames < FRAME_LIMIT:
		runner.process_frame()
		frames += 1
	var problem: String = _step_problem(runner)
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	runner.main.free()
	runner.free()
	return problem


func _step_problem(runner: AcceptanceRunner) -> String:
	if runner.reports.is_empty() or runner.reports[0].steps.is_empty():
		return "nothing was reported: %s" % "\n".join(runner.messages)
	var step: Dictionary = runner.reports[0].steps[0]
	if step["result"] == AcceptanceReport.RESULT_FAIL:
		return "the step failed: %s" % step["message"]
	if not str(step["message"]).contains("nothing is drawn") or not "\n".join(runner.messages).contains("skipped: %s" % STEP_ID):
		return "headless the check does not say it was skipped: %s" % "\n".join(runner.messages)
	for moment: String in CHECK.PHASES:
		if not str(step["measurements"].get("screenshot_%s" % moment, "")).begins_with("skipped"):
			return "headless the step claims a picture %s: %s" % [moment, step["measurements"]]
	var hub: HubWiring = runner.main.get("hub") as HubWiring
	var crowd: HubTavernCrowd = hub.room.crowd
	var crew: int = (runner.main.get("level_start") as LevelStart).run.profile.crew.size()
	if crowd.shown() != crew or not crowd.is_processing() or hub.is_open():
		return "the check left %d of %d miners, moving %s, the base open %s" % [crowd.shown(), crew, crowd.is_processing(), hub.is_open()]
	for i: int in crowd.shown():
		if crowd.transforms[i] != crowd.placed(i):
			return "miner %d was not put back at his place" % i
	return ""


## The walker the check stands in the hall carries both moments in his instance's own data, in the same place.
func test_the_walker_is_given_both_moments_where_he_stands() -> String:
	var base: AcceptanceDrawnBase = _base()
	var crowd: HubTavernCrowd = base.hub.room.crowd
	var problem: String = CHECK._seat(base)
	var stood: Array[Transform3D] = []
	for moment: String in CHECK.PHASES if problem == "" else {}:
		CHECK._stride(base, moment)
		var home: int = crowd.walkers.list[0].home
		var gait: int = HubTavernBadges.gait_of(crowd.customs[home].a)
		if HubTavernGait.pace_of(gait) != 1.0 or HubTavernGait.phase_of(gait) != CHECK.PHASES[moment]:
			problem = "%s he is given phase %.3f at pace %.2f" % [moment, HubTavernGait.phase_of(gait), HubTavernGait.pace_of(gait)]
		if crowd.writes.sides[home] != HubTavernCrowdWrites.Side.NEAR or crowd.writes.looks[home] != crowd.customs[home]:
			problem = "%s he is not drawn as a full figure with what he is given" % moment
		stood.append(crowd.transforms[home])
	if problem == "" and (stood[0] != stood[1] or not Vector2(stood[0].origin.x, stood[0].origin.z).is_equal_approx(CHECK.SPOT)):
		problem = "he stands at %s and then at %s" % [stood[0].origin, stood[1].origin]
	_free(base)
	return problem


func test_nothing_stands_between_the_walker_and_the_eye() -> String:
	var base: AcceptanceDrawnBase = _base()
	var crowd: HubTavernCrowd = base.hub.room.crowd
	var problem: String = CHECK._seat(base)
	var eye: Vector2 = CHECK.SPOT + Vector2(CHECK.SIDE_M, 0.0)
	for i: int in crowd.shown():
		var at: Vector2 = Vector2(crowd.placed(i).origin.x, crowd.placed(i).origin.z)
		if at.distance_to(Geometry2D.get_closest_point_to_segment(at, CHECK.SPOT, eye)) < CLEAR_M and i != crowd.walkers.list[0].home:
			problem = "miner %d is in the way at %s" % [i, at]
	for kept: Rect2 in HubTavernPlaces.kept_off(crowd.spec, HubRoomSpec.load_shipped()):
		if kept.grow(CLEAR_M * 0.5).intersects(Rect2(CHECK.SPOT, eye - CHECK.SPOT).grow(0.3)):
			problem = "%s of the hall is in the way" % kept
	_free(base)
	return problem


func test_legs_drawn_the_same_are_a_problem() -> String:
	var points: int = AcceptanceBoardPicture.GRID * AcceptanceBoardPicture.GRID
	var together: PackedColorArray = PackedColorArray()
	together.resize(points)
	together.fill(Color(0.2, 0.2, 0.2))
	var apart: PackedColorArray = together.duplicate()
	var measured: Dictionary = {}
	if not CHECK.legs_problem(together, apart, measured).contains("the same") or measured["legs_changed"] != 0.0:
		return "the same picture twice passes: %s" % measured
	for i: int in points:
		apart[i] = Color(0.21, 0.2, 0.19)  # As a light that flickers would.
	if CHECK.legs_problem(together, apart, measured) == "":
		return "a slightly brighter picture passes for a stride"
	for i: int in roundi(points * 0.25):
		apart[i] = Color(0.2, 0.2, 0.5)
	if CHECK.legs_problem(together, apart, measured) != "":
		return "a quarter of the points changed is refused: %s" % CHECK.legs_problem(together, apart, measured)
	return "" if CHECK.legs_problem(together, apart.slice(1), measured) != "" else "legs outside the picture pass"


func _base() -> AcceptanceDrawnBase:
	var base: AcceptanceDrawnBase = AcceptanceDrawnBase.new()
	base.measured["shown"] = {}
	base.hub = HubWiring.new()
	base.hub.room = HubRoom.new()
	base.hub.room.crowd = HubTavernCrowd.build(HubRoomSpec.load_shipped(), HubRoom.LAYER_BIT)
	return base


func _free(base: AcceptanceDrawnBase) -> void:
	base.hub.room.crowd.free()
	base.hub.room.free()
