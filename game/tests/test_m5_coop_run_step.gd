extends RefCounted

## The m5 `coop_run` step (#2391, RUN-1, MP-1, decision record 0005): it is
## in the m5 suite, the runner flies it headless and it passes with a host
## and a bot joiner reaching one shaft offer, their two votes settled by lot,
## both flying level 2 on one seed, the panel showing both votes, the time and the draw (#3155), the screenshots skipped and the panel closed.
## Before that the escape screen of level 2 has its rows on the board (#3078). Last,
## the scene hosts the run from its base (#3112): its length, what the profile
## counts and the Surveyor's map are read, and nothing is left on disk.

const TreeStep: GDScript = preload("res://tests/test_m6_workbench_tree_step.gd")
const Check: GDScript = preload("res://acceptance/checks/coop_run_check.gd")
const BoardCheck: GDScript = preload("res://acceptance/checks/coop_escape_board_check.gd")
const VotesCheck: GDScript = preload("res://acceptance/checks/coop_votes_look_check.gd")
const CountsCheck: GDScript = preload("res://acceptance/checks/coop_run_counts_check.gd")
const STEP_ID: String = "coop_run"


static func _step() -> AcceptanceStep:
	var suites: Array[AcceptanceSuite] = AcceptanceSuite.load_named("m5")
	if suites.size() != 1 or suites[0].error != "":
		return null
	for found: AcceptanceStep in suites[0].steps:
		if found.id == STEP_ID:
			return found
	return null


func test_the_runner_passes_the_step_with_one_offer_and_one_seed() -> String:
	var found: AcceptanceStep = _step()
	if found == null:
		return "m5 has no %s step" % STEP_ID
	if found.checks.slice(-4) != [BoardCheck.CHECK, VotesCheck.CHECK, Check.CHECK, CountsCheck.CHECK]:
		return "the step checks %s" % [found.checks]
	var suite: AcceptanceSuite = AcceptanceSuite.new()
	suite.name = "m5"
	suite.steps.append(found)
	var suites: Array[AcceptanceSuite] = [suite]
	var runner: AcceptanceRunner = AcceptanceRunner.new()
	runner.quit_callback = func(_code: int) -> void: pass
	var main: Node = _scene()
	runner.setup(main, suites, null)
	var frames: int = 0
	while not runner.finished and frames < TreeStep.FRAME_LIMIT * 4:
		runner.process_frame()
		frames += 1
	var problem: String = ""
	var destroyed: DestroyedWiring = main.get("destroyed") as DestroyedWiring
	if not runner.finished or runner.exit_code != AcceptanceRunner.EXIT_PASS:
		problem = "exit %d: %s" % [runner.exit_code, "\n".join(runner.messages)]
	else:
		var measured: Dictionary = runner.reports[0].steps[0]["measurements"]
		if not str(measured.get("screenshot_offer", "")).begins_with("skipped"):
			problem = "a headless run saved a screenshot: %s" % measured
		elif measured.get("rows_2_pilots") != 4 or measured.get("rows_4_pilots") != 6 \
				or measured.get("rows_flown_on") != 6:
			problem = "the escapes of level 2 and of a run flown on were not measured: %s" % measured
		elif not str(measured.get("escape_two_pilots_screenshot", "")).begins_with("no frame was drawn") \
				or not str(measured.get("escape_four_pilots_screenshot", "")).begins_with("no frame was drawn") \
				or not str(measured.get("escape_flown_on_screenshot", "")).begins_with("no frame was drawn"):
			problem = "a headless run claims a picture of the escape: %s" % measured
		elif not str(measured.get("votes_open_screenshot", "")).begins_with("no frame was drawn") \
				or not str(measured.get("votes_open", "")).contains("7 s left") \
				or not str(measured.get("votes_taken", "")).contains("Tie: drawn by lot"):
			problem = "the votes of a team of three were not read: %s" % measured
		elif str(measured.get("offered", "")) == "" or measured.get("offered") != measured.get("bot_offered"):
			problem = "the offers were %s" % measured
		elif str(measured.get("chosen", "")) == "":
			problem = "no shaft was chosen: %s" % measured
		elif str(measured.get("voted_text", "")) != "Your vote" or not str(measured.get("votes", "")).contains(", "):
			problem = "the two votes were not cast: %s" % measured
		elif measured.get("picked_text") != "Tie: drawn by lot" or not str(measured.get("seconds_text", "")).ends_with(" s left") \
				or str(measured.get("votes_on_cards", "")) != "[[\"P1\"], [\"P2\"]]":
			problem = "the host's panel did not show the vote: %s" % measured
		elif destroyed.escape.choice.is_open():
			problem = "the step left the shaft panel open"
		elif measured.get("run_levels") != 7 or not str(measured.get("panel_place", "")).contains("OF 7"):
			problem = "the run was not as long as the host's next: %s" % measured
		elif not measured.has("stats") or int(measured.get("level_two_boxes", 0)) < 2:
			problem = "the profile or the map was not read: %s" % measured
	if problem == "":
		problem = _left_behind()
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	if runner.main != null:
		runner.main.free()
	runner.free()
	return problem


## The same flight with the Surveyor taken out: the check must fail, and on the
## map alone, which then shows only where the ship has been.
func test_without_the_surveyor_level_two_is_not_drawn() -> String:
	var main: Node = _scene()
	var level_start: LevelStart = main.get("level_start") as LevelStart
	var own: RunWiring = RunWiring.new(_step().run_seed)
	level_start.run = own
	var measured: Dictionary = {}
	var said: String = CountsCheck.fly(main, [] as Array[String], measured)
	var problem: String = ""
	var drawn: int = measured.get("map_start_boxes", 0)
	if not said.begins_with("the map draws %d of level 2's" % drawn):
		problem = "without a Surveyor the check says \"%s\"" % said
	elif drawn < 1 or drawn >= int(measured["level_two_boxes"]):
		problem = "without a Surveyor %d of %d boxes are drawn" % [drawn, measured["level_two_boxes"]]
	elif level_start.run != own or level_start.coop_flown != null:
		problem = "the check did not give the scene its run back"
	else:
		problem = _left_behind()
	main.free()
	return problem


static func _scene() -> Node:
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	main.get_node("XRRig").call("build")
	main.call("_ready")
	return main


## The check's scratch files still on disk, or "".
static func _left_behind() -> String:
	for path: String in [CountsCheck.PROFILE_FILE, CountsCheck.FITTING_FILE]:
		for each: String in [path, SafeFileWrite.temp_path(path)]:
			if FileAccess.file_exists(each):
				return "the step left %s behind" % each
	return ""
