extends RefCounted

## The m6 `crew_rank_card` step (#2715, CRW-2, CRW-4, decision record 0005):
## run through the acceptance runner on the real scene, the Crew station's card
## shows every rank the surveyors hold with its count; the check fails when a
## held rank is missing from the card; the pilot's own files are never touched.

const PART_PATH: String = "res://acceptance/suites/m6/stations.json"
const CHECK: GDScript = preload("res://acceptance/checks/crew_rank_card_check.gd")
const Stations: GDScript = preload("res://tests/test_hub_stations.gd")
const Picture: GDScript = preload("res://tests/test_hub_crew_picture.gd")
## The replay is two seconds of idle input; the runner flies one tick per frame.
const FRAME_LIMIT: int = 5000


static func _step() -> AcceptanceStep:
	var suites: Array[AcceptanceSuite] = AcceptanceSuite.load_named("m6")
	if suites.size() != 1 or suites[0].error != "":
		return null
	for found: AcceptanceStep in suites[0].steps:
		if found.id == CHECK.CHECK:
			return found
	return null


static func _profile() -> Profile:
	return Profile.parse_json(FileAccess.get_file_as_string("res://acceptance/fittings/crew_rank_card_profile.json"))


func test_the_check_is_registered_and_the_step_is_in_the_stations_part() -> String:
	if not AcceptanceCheckFiles.judges().has(CHECK.CHECK):
		return "no check file judges %s: %s" % [CHECK.CHECK, AcceptanceCheckFiles.problem()]
	if not FileAccess.get_file_as_string(PART_PATH).contains("\"id\": \"%s\"" % CHECK.CHECK):
		return "%s has no step %s" % [PART_PATH, CHECK.CHECK]
	var found: AcceptanceStep = _step()
	if found == null or found.checks[-1] != CHECK.CHECK:
		return "the step's checks are %s; its own check must be last" % [found.checks if found != null else []]
	if _profile().error != "":
		return "the step's profile is refused: %s" % _profile().error
	return ""


func test_the_check_fails_when_a_held_rank_is_missing_from_the_card() -> String:
	var opened: Array = Picture._on_crew(_profile())
	var hub: HubText = opened[0]
	var stations: HubStations = opened[1]
	var view: HubBoardView = stations.board_view(HubBoard.CREW_STATION)
	var picture: HubCrewPicture = HubCrewPicture.of(view)
	var clean: String = CHECK.card_problem(view, hub.model)
	var shown: Array = picture.ranks._asked.duplicate(true)
	var short: Array = shown.duplicate(true)
	short.remove_at(2)
	picture.ranks.show_ranks(short, picture.ranks_top())
	var missing: String = CHECK.card_problem(view, hub.model)
	picture.ranks.show_ranks(shown, picture.ranks_top())
	Stations._tap(stations, DevMenuModel.DOWN)
	var other: String = CHECK.card_problem(view, hub.model)
	Stations._free(stations)
	if clean != "" or not missing.contains("rank 3") or other == "":
		return "the check said \"%s\" of the card, \"%s\" with rank 3 left off, \"%s\" on another role" % [
			clean, missing, other]
	return ""


func test_the_runner_passes_the_step_and_leaves_no_scratch_files() -> String:
	var found: AcceptanceStep = _step()
	if found == null:
		return "m6 stations has no %s step" % CHECK.CHECK
	var suite: AcceptanceSuite = AcceptanceSuite.new()
	suite.name = "m6"
	suite.steps.append(found)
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
	var problem: String = ""
	if not runner.finished or runner.exit_code != AcceptanceRunner.EXIT_PASS:
		problem = "exit %d: %s" % [runner.exit_code, "\n".join(runner.messages)]
	else:
		var measured: Dictionary = runner.reports[0].steps[0]["measurements"]
		if (measured.get("ranks", []) as Array).size() != CrewRanks.shipped().count():
			problem = "the step measured %s" % measured
	for path: String in [CHECK.PROFILE_FILE, CHECK.FITTING_FILE]:
		if FileAccess.file_exists(path):
			problem = "the step left %s behind" % path
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	if runner.main != null:
		runner.main.free()
	runner.free()
	return problem
