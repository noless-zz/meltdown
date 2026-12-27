extends RefCounted

## The m6 `fitting_look` step (#1555, CRW-2, GFX-2, DEV-1, decision record
## 0005): run through the acceptance runner on the real scene, the weapon floats
## at the pin chosen and is named (#3039), and the dialog over the pin compares it
## with what is fitted and says it once mounted (#3089). The pilot's own files
## are never touched.

const StationPictures: GDScript = preload("res://tests/station_picture_checks.gd")
const PART_PATH: String = "res://acceptance/suites/m6/base.json"
const CHECK: GDScript = preload("res://acceptance/checks/fitting_look_check.gd")
const View: GDScript = preload("res://tests/test_hub_fit_dialog.gd")
const Stations: GDScript = preload("res://tests/test_hub_stations.gd")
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


func test_the_check_finds_a_wrong_dialog_and_a_wrong_choice() -> String:
	var opened: Array = View._on_the_bay()
	var hub: HubText = opened[0]
	var stations: HubStations = opened[1]
	var room: HubRoom = stations.room()
	hub.point_mount("primary[0]")
	stations.redraw()
	var held: String = HubFitCaption.of(hub.model, "primary[0]")["name"]
	var clean: String = CHECK.dialog_problem(room, stations, ["Primary 1", held] as Array[String])
	var misnamed: String = CHECK.dialog_problem(room, stations, ["Primary 1", "Another Part"] as Array[String])
	var unchosen: String = CHECK.choices_problem(room, "needle_gun", held, {})
	Stations._press(stations, hub, {"action": HubFitBay.ACTION_SLOT, "slot": "primary[0]"})
	var item: String = str(hub.selected()["id"])
	var named: String = hub.model.tree.get_upgrade(item).display_name
	var compared: String = CHECK.dialog_problem(room, stations, ["Primary 1", held, named] as Array[String])
	var choice: String = CHECK.choices_problem(room, item, named, {})
	var other: String = CHECK.choices_problem(room, item, "Another Part", {})
	Stations._free(stations)
	if clean != "" or misnamed == "" or unchosen == "" or compared != "" or choice != "" or other == "":
		return "the check said \"%s\" of the dialog, \"%s\" with another name, \"%s\" with no pin chosen, \"%s\" comparing, \"%s\" of a choice, \"%s\" of a misnamed one" % [
			clean, misnamed, unchosen, compared, choice, other]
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
		if (measured.get("dialog", []) as Array).is_empty() or (measured.get("compare", []) as Array).size() < 6 \
				or int(measured.get("choices", 0)) < 1 \
				or float(measured.get("target_deg", 0.0)) <= 0.0:
			problem = "the step measured %s" % measured
		if problem == "":
			problem = StationPictures.headless_problem(runner.reports[0].steps[0], ["compare", "ship"] as Array[String])
	for path: String in [CHECK.PROFILE_FILE, CHECK.FITTING_FILE]:
		if FileAccess.file_exists(path):
			problem = "the step left %s behind" % path
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	if runner.main != null:
		runner.main.free()
	runner.free()
	return problem
