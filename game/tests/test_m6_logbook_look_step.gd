extends RefCounted

## The m6 `logbook_look` step (#1558, CRW-2, DEV-1, decision record 0005): run
## through the acceptance runner on the real scene, the Logbook's gauges
## fill the station template's picture side and the selected counter's card
## stands in the template's card box. The pilot's own files are never touched.

const PART_PATH: String = "res://acceptance/suites/m6/base.json"
const CHECK: GDScript = preload("res://acceptance/checks/logbook_look_check.gd")
const Stations: GDScript = preload("res://tests/test_hub_stations.gd")
const LOG_TEST: GDScript = preload("res://tests/test_hub_log_picture.gd")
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


func test_the_check_is_registered_and_the_step_is_in_the_base_part() -> String:
	if not AcceptanceCheckFiles.judges().has(CHECK.CHECK):
		return "no check file judges %s: %s" % [CHECK.CHECK, AcceptanceCheckFiles.problem()]
	if not FileAccess.get_file_as_string(PART_PATH).contains("\"id\": \"%s\"" % CHECK.CHECK):
		return "%s has no step %s" % [PART_PATH, CHECK.CHECK]
	var found: AcceptanceStep = _step()
	if found == null or found.checks[-1] != CHECK.CHECK:
		return "the step's checks are %s; its own check must be last" % [found.checks if found != null else []]
	return ""


func test_the_check_finds_a_word_on_a_gauge_and_a_short_picture() -> String:
	var profile: Profile = LOG_TEST._flown()
	var hub: HubText = Stations._hub(profile)
	var stations: HubStations = Stations._open(hub)
	Stations._use(stations, HubBoard.LOG_STATION)
	var view: HubBoardView = stations.board_view(HubBoard.LOG_STATION)
	var clean: String = CHECK.screen_problem(stations, view, hub.model)
	var stray: Label3D = Label3D.new()
	stray.text = "Runs started"
	view.items["stats:runs_won"].add_child(stray)
	var worded: String = CHECK.screen_problem(stations, view, hub.model)
	stray.free()
	var plate: Node3D = view.items["stats:runs_won"].get_node("Back") as Node3D
	var was: Vector3 = plate.scale
	var picture: HubLogPicture = HubLogPicture.of(view)
	for id: String in view.items:
		(view.items[id].get_node("Back") as Node3D).scale = was * Vector3(0.3, 0.3, 1.0)
	picture.fit(view, hub.drawing(), stations.screen(HubBoard.LOG_STATION).face_size())
	var small: String = CHECK.screen_problem(stations, view, hub.model)
	Stations._free(stations)
	if clean != "" or worded == "" or not small.contains("cover"):
		return "the check said \"%s\" of the gauges, \"%s\" with a word on a gauge, \"%s\" on small plates" % [
			clean, worded, small]
	return ""


func test_the_runner_passes_the_step_and_leaves_no_scratch_files() -> String:
	var found: AcceptanceStep = _step()
	if found == null:
		return "m6 base has no %s step" % CHECK.CHECK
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
		if float(measured.get("picture_share", 0.0)) < float(measured.get("min_picture_share", 1.0)) \
				or (measured.get("card", []) as Array).is_empty() or float(measured.get("icon_deg", 0.0)) <= 0.0:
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
