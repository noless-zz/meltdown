extends RefCounted

## The m6 `tavern_triangles` step and the triangles of a full tavern (#3380; PRF-4,
## PRF-5, CRW-2, ARC-4, DEV-6): worked out from the meshes and the data files they stay
## under the budget with room left for the hands and a menu, the miners near the pilot
## are whole figures wherever he stands, and the step says "skipped" where nothing is drawn.

const CHECK: GDScript = preload("res://acceptance/checks/tavern_triangles_check.gd")
const STEP_ID: String = "tavern_triangles"
const FRAME_LIMIT: int = 20000
## The full figures a full hall had when it was over the budget (#3380).
const TOO_MANY_NEAR: int = 240


func test_the_step_counts_a_full_hall_under_the_budget_and_is_skipped_undrawn() -> String:
	var runner: AcceptanceRunner = _run()
	var problem: String = ""
	if runner.reports.is_empty():
		problem = "the step did not finish"
	else:
		var step: Dictionary = runner.reports[0].steps[0]
		problem = _judge(step, runner)
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	runner.main.free()
	runner.free()
	return problem


static func _judge(step: Dictionary, runner: AcceptanceRunner) -> String:
	var measured: Dictionary = step["measurements"]
	if step["result"] != AcceptanceReport.RESULT_PASS:
		return "the step gave %s: %s" % [step["result"], step["message"]]
	if not AcceptanceFrameHook.draws_here() and step.get("skipped_checks", []) != [CHECK.CHECK]:
		return "with nothing drawn the step does not say its check was skipped: %s" % step["message"]
	var views: Dictionary = measured.get("views", {})
	if views.size() != (CHECK.data()["views"] as Array).size():
		return "the views measured are %s" % [views.keys()]
	var crowd: HubTavernCrowd = (runner.main.get("hub") as HubWiring).room.crowd
	var hall: HubTavernHallSpec = crowd.spec.hall
	for view: String in views:
		if views[view]["full_figures"] + views[view]["stand_ins"] != hall.max_miners:
			return "%s shows %s of %d miners" % [view, views[view], hall.max_miners]
	if not crowd.is_processing():
		return "the check left the crowd standing still"
	var limit: int = int(RenderBudget.load_file().limits["triangles"]) - int(CHECK.data()["kept_free_triangles"])
	var worked_out: int = measured.get("triangles_worked_out", 0)
	var miners: int = _crowd_triangles(crowd, hall.max_near)
	if worked_out <= miners:
		return "%d triangles worked out for the base, its miners alone are %d" % [worked_out, miners]
	if worked_out > limit:
		return "a full tavern has %d triangles for both eyes, over %d" % [worked_out, limit]
	var before: int = worked_out - miners + _crowd_triangles(crowd, TOO_MANY_NEAR)
	return "" if before > limit else "%d full figures would be %d triangles, not over %d: the sum misses some" % [
		TOO_MANY_NEAR, before, limit]


## A full hall's miners for both eyes, `near` of them full figures.
static func _crowd_triangles(crowd: HubTavernCrowd, near: int) -> int:
	return CHECK.EYES * (near * CHECK.triangles_of(crowd.multimesh.mesh)
		+ (crowd.spec.hall.max_miners - near) * CHECK.triangles_of(crowd.far.multimesh.mesh))


func test_the_figures_have_no_triangle_without_area() -> String:
	var spec: HubTavernCrowdSpec = HubTavernCrowdSpec.load_shipped()
	for pieces: Array[Dictionary] in [[] as Array[Dictionary], spec.hall.stand_in]:
		var faces: PackedVector3Array = HubTavernFigureMesh.build(spec, pieces).get_faces()
		if faces.is_empty():
			return "a figure has no triangles"
		for i: int in range(0, faces.size(), 3):
			if (faces[i + 1] - faces[i]).cross(faces[i + 2] - faces[i]).length() <= HubTavernFigureMesh.NO_AREA:
				return "triangle %d of %d has no area" % [i / 3, faces.size() / 3]
	return ""


func test_wherever_the_pilot_stands_in_a_full_hall_the_miners_near_him_are_whole() -> String:
	var room: HubRoom = HubRoom.new()
	var crowd: HubTavernCrowd = room.crowd
	var roles: Array[String] = []
	roles.resize(crowd.spec.hall.max_miners)
	roles.fill("surveyor")
	crowd.seat(roles)
	var hall: Rect2 = Rect2()
	for area: Dictionary in room.spec.floor_areas:
		if area["id"] == "tavern_hall":
			hall = area["rect"]
	var nearest: float = INF
	var at: Vector3 = Vector3.ZERO
	var x: float = hall.position.x
	while x <= hall.end.x:
		var z: float = hall.position.y
		while z <= hall.end.y:
			crowd.split(Vector3(x, 0.0, z))
			var begins: float = CHECK.stand_ins_from(crowd, Vector3(x, 0.0, z))
			if begins < nearest:
				nearest = begins
				at = Vector3(x, 0.0, z)
			z += 1.0
		x += 1.0
	room.free()
	print("  the nearest stand-in in a full hall is %.2f m away, seen from %s" % [nearest, at])
	var least: float = CHECK.data()["stand_ins_from_at_least_m"]
	return "" if hall.has_area() and nearest >= least else "from %s a stand-in is %.2f m away, under %.1f" % [at, nearest, least]


func test_a_view_over_either_limit_fails_and_names_itself() -> String:
	var budget: RenderBudget = RenderBudget.parse_json("{\"draw_calls\": 150, \"triangles\": 600000, \"memory_mb\": 1}")
	var good: Dictionary = {"draw_calls": 150, "triangles": 570000}
	var cases: Array[Array] = [
		[good, ""],
		[{"draw_calls": 151, "triangles": 9}, "far has 151 draw_calls, over 150"],
		[{"draw_calls": 9, "triangles": 570001}, "far has 570001 triangles, over 570000"],
		[{"draw_calls": 198, "triangles": 9, "triangles_only": true}, ""],
		[{"draw_calls": 198, "triangles": 570001, "triangles_only": true}, "far has 570001 triangles, over 570000"],
		[{"draw_calls": 9, "triangles": 0}, "far drew no triangles"],
	]
	for case: Array in cases:
		var verdict: Array = CHECK.judge_views({"near": good, "far": case[0]}, budget, 30000, {})
		var wanted: String = AcceptanceReport.RESULT_PASS if case[1] == "" else AcceptanceReport.RESULT_FAIL
		if verdict[0] != wanted or (case[1] != "" and verdict[1] != case[1]):
			return "%s gave %s" % [case[0], verdict]
	return "" if CHECK.judge_views({}, budget, 0, {})[0] == AcceptanceReport.RESULT_FAIL else "no view at all passes"


func _run() -> AcceptanceRunner:
	var suite: AcceptanceSuite = AcceptanceSuite.load_named("m6")[0]
	suite.steps = suite.steps.filter(func(step: AcceptanceStep) -> bool: return step.id == STEP_ID)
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
