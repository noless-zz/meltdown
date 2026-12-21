extends RefCounted

## The m6 `end_summary` step (#2370, #2728, RUN-1, DEV-6, decision record 0005):
## run 12345's first level escapes on the `run_advances` replay, and the escape
## screen, the won run and the lost run are each shown for drawn frames of their
## own before their picture. Headless the pictures are said to be not judged, the
## ticks flown behind the screens do not count against the replay, and the
## screens are put back.

const PART_PATH: String = "res://acceptance/suites/m6/menu.json"
const SUITE_PATH: String = "res://acceptance/suites/m6.json"
const STEP_ID: String = "end_summary"
const CHECK: GDScript = preload("res://acceptance/checks/end_summary_scene_check.gd")
const DOOR_STEP: GDScript = preload("res://tests/test_m6_door_three_shafts_step.gd")
const SHOTS: Array[String] = ["escape_summary", "run_won", "destroyed_summary"]
const FRAME_LIMIT: int = 20000


func test_the_check_works_over_drawn_frames_and_the_step_is_in_the_menu_part() -> String:
	if not AcceptanceCheckFiles.judges().has(CHECK.CHECK) or not AcceptanceCheckFiles.frame_work().has(CHECK.CHECK):
		return "no check file judges %s over drawn frames: %s" % [CHECK.CHECK, AcceptanceCheckFiles.problem()]
	return "" if FileAccess.get_file_as_string(PART_PATH).contains("\"id\": \"%s\"" % STEP_ID) \
		else "%s has no step %s" % [PART_PATH, STEP_ID]


func test_the_runner_passes_the_step_and_puts_the_screens_back() -> String:
	var runner: AcceptanceRunner = _run()
	var problem: String = ""
	if runner.reports.is_empty() or not runner.reports[0].passed():
		problem = "exit %d: %s" % [runner.exit_code, "\n".join(runner.messages)]
	else:
		var step: Dictionary = runner.reports[0].steps[0]
		var measured: Dictionary = step["measurements"]
		var wiring: DestroyedWiring = runner.main.get("destroyed") as DestroyedWiring
		if measured.get("won_banner", "") == "" or measured.get("lost_banner", "") == "":
			problem = "the step read the banners %s" % measured
		elif int(measured.get("won_rank_bars", 0)) < 1:
			problem = "the won run's rows carry no rank for the miners brought out (#2837): %s" % measured
		elif wiring.screen.visible:
			problem = "the step left the destroyed screen up"
		elif DisplayServer.get_name() == "headless":
			if not str(step["message"]).contains("not judged"):
				problem = "a headless run does not say its pictures were not judged: %s" % step["message"]
			for shot: String in SHOTS:
				if not str(measured.get("%s_screenshot" % shot, "")).begins_with("no frame was drawn"):
					problem = "a headless run claims the picture %s: %s" % [shot, measured]
	DOOR_STEP.new()._done(runner)
	return problem


## The check judges the rank mark too: rows drawn without it are a problem
## when the game's rows give the miners a rank, and none when both agree (#2837).
func test_the_check_finds_rows_drawn_without_the_miners_rank() -> String:
	var lists: EndScreenLists = EndScreenLists.load_shipped()
	var ranked: Array[Dictionary] = lists.escape_rows({}, 1, 2)
	if not (ranked[1]["entries"][0] as Dictionary).has(EndScreenLists.RANK):
		return "the shipped lists give the miners no rank: %s" % ranked
	var rows: EndScreenIconRows = lists.make_rows(Vector3(0.0, 0.0, -2.0), 0.05, 0.002)
	var problem: String = ""
	rows.show_rows(lists.escape_rows({}, 1))
	var found: String = CHECK._rows_problem(rows, ranked)
	if found == "" or CHECK.rank_bars(rows) != 0:
		problem = "rows without a rank pass against ranked rows (%d bars)" % CHECK.rank_bars(rows)
	rows.show_rows(ranked)
	if problem == "" and (CHECK._rows_problem(rows, ranked) != "" or CHECK.rank_bars(rows) < 1):
		problem = "ranked rows do not match themselves: %s, %d bars" % [CHECK._rows_problem(rows, ranked),
			CHECK.rank_bars(rows)]
	rows.free()
	return problem


func _run() -> AcceptanceRunner:
	var suite: AcceptanceSuite = AcceptanceSuite.load_file(SUITE_PATH)
	suite.steps = suite.steps.filter(func(found: AcceptanceStep) -> bool: return found.id == STEP_ID)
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
	return runner
