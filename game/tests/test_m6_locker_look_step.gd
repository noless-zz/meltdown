extends RefCounted

## The m6 `locker_look` step (#1669, CRW-2, CRF-4, DEV-1, decision record
## 0005): run through the acceptance runner on the real scene, the Parts
## Locker keeps its rows and tiles to the station template's picture side and
## the selected component's card stands in the template's card box. The
## pilot's own files are never touched.

const StationPictures: GDScript = preload("res://tests/station_picture_checks.gd")
const PART_PATH: String = "res://acceptance/suites/m6/base.json"
const CHECK: GDScript = preload("res://acceptance/checks/locker_look_check.gd")
const Lists: GDScript = preload("res://tests/test_hub_template_lists.gd")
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


func test_the_check_finds_a_word_past_the_picture_side_and_a_wrong_card() -> String:
	var opened: Array = Lists._in_the_locker()
	var hub: HubText = opened[0]
	var stations: HubStations = opened[1]
	var screen: HubStationScreen = stations.screen(HubLocker.STATION)
	var view: HubTreeView = stations.tree_view(HubLocker.STATION)
	var template: Dictionary = HubStationTemplate.load_file()
	var clean: String = CHECK.screen_problem(hub.model, screen, view, template)
	var stray: Label3D = Label3D.new()
	stray.text = "a word on the card's side"
	stray.position.x = float(template["card_left_m"]) - view.position.x
	view.add_child(stray)
	var worded: String = CHECK.screen_problem(hub.model, screen, view, template)
	stray.free()
	HubStationList.card_of(view).show_card({"name": "Another Part", "numbers": [], "costs": [], "needs_text": "",
		"have_text": "", "status": "", "can_craft": false})
	var misnamed: String = CHECK.screen_problem(hub.model, screen, view, template)
	HubStationList.card_of(view).show_card({})
	var hidden: String = CHECK.screen_problem(hub.model, screen, view, template)
	Stations._free(stations)
	if clean != "" or worded == "" or misnamed == "" or hidden == "":
		return "the check said \"%s\" of the Locker, \"%s\" with a stray word, \"%s\" with another card, \"%s\" with none" % [
			clean, worded, misnamed, hidden]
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
		if (measured.get("card", []) as Array).size() != 3 or int(measured.get("tiles", 0)) < 1 \
				or float(measured.get("target_deg", 0.0)) <= 0.0:
			problem = "the step measured %s" % measured
		if problem == "":
			problem = StationPictures.headless_problem(runner.reports[0].steps[0], ["locker"] as Array[String])
	for path: String in [CHECK.PROFILE_FILE, CHECK.FITTING_FILE]:
		if FileAccess.file_exists(path):
			problem = "the step left %s behind" % path
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	if runner.main != null:
		runner.main.free()
	runner.free()
	return problem
