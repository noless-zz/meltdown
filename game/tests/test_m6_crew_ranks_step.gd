extends RefCounted

## The m6 `crew_ranks` step (#2593; CRW-1, CRW-2, decision record 0005): the
## crew saved before ranks existed fills the base, every role and every rank is
## on show, and a picture is taken from each view (skipped on a headless
## display).

const SUITE_PATH: String = "res://acceptance/suites/m6.json"
const STEP_ID: String = "crew_ranks"
const FITTING_PROFILE: String = "res://acceptance/fittings/crew_ranks_profile.json"
## #2592's fixture; exported builds leave `tests/` out, so the step has a copy.
const FIXTURE: String = "res://tests/fixtures/pre_rank_profile.json"
const CHECK: GDScript = preload("res://acceptance/checks/crew_ranks_check.gd")
const FRAME_LIMIT: int = 20000


func test_the_step_fills_the_base_with_the_crew_from_before_ranks() -> String:
	if FileAccess.get_file_as_string(FITTING_PROFILE) != FileAccess.get_file_as_string(FIXTURE):
		return "%s is no longer a copy of %s" % [FITTING_PROFILE, FIXTURE]
	return ""


func test_the_step_passes_and_notes_a_picture_per_view() -> String:
	var runner: AcceptanceRunner = _run()
	var problem: String = ""
	if runner.reports.is_empty() or not runner.reports[0].passed():
		problem = "exit %d: %s" % [runner.exit_code, "\n".join(runner.messages)]
	else:
		var measured: Dictionary = runner.reports[0].steps[0]["measurements"]
		for view: String in CHECK.VIEWS:
			var got: String = str(measured.get("screenshot_%s" % view, ""))
			if not got.begins_with("skipped") and not got.ends_with("%s_%s.png" % [STEP_ID, view]):
				problem = "the %s picture is noted as \"%s\"" % [view, got]
		if problem == "" and (runner.main.get("hub") as HubWiring).is_open():
			problem = "the check left the hub open"
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	runner.main.free()
	runner.free()
	return problem


func test_a_missing_rank_is_named() -> String:
	var room: HubRoom = HubRoom.new()
	var roles: Array[String] = ["surveyor", "shield_tech", "cargo_rigger", "reactor_hand"]
	room.seat_crew(roles, [1, 2, 3, 3] as Array[int])
	var said: String = CHECK.missing(room.crowd, [0, 1, 2, 3] as Array[int], "here")
	room.free()
	return "" if said == "no miner of rank 4 shows here" else "a crew without rank 4 gave \"%s\"" % said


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
	var frames: int = 0
	while not runner.finished and frames < FRAME_LIMIT:
		runner.process_frame()
		frames += 1
	return runner
