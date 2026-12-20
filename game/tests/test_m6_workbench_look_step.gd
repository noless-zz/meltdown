extends RefCounted

## The m6 `workbench_look` step (#1556, CRW-2, GFX-2, DEV-1, decision record
## 0005): run through the acceptance runner on the real scene, the
## Workbench's tree fills its screen and the selected node's caption stands
## under it. The pilot's own files are never touched.

const StationPictures: GDScript = preload("res://tests/station_picture_checks.gd")
const PART_PATH: String = "res://acceptance/suites/m6/base.json"
const CHECK: GDScript = preload("res://acceptance/checks/workbench_look_check.gd")
const TreeView: GDScript = preload("res://tests/test_hub_tree_view.gd")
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


func test_the_check_finds_rows_left_a_word_on_the_tree_and_a_wrong_caption() -> String:
	var opened: Array = TreeView._on_the_bench()
	var hub: HubText = opened[0]
	var stations: HubStations = opened[1]
	Stations._tap(stations, DevMenuModel.DOWN)
	var view: HubTreeView = stations.tree_view(HubCraftTree.STATION)
	var size: float = hub.model.config.craft_tree.node_size_m
	var named: String = hub.model.tree.get_upgrade(view.selected_node).display_name
	var clean: String = CHECK.screen_problem(stations, view, named, size)
	var misnamed: String = CHECK.screen_problem(stations, view, "Another Part", size)
	var stray: Label3D = Label3D.new()
	stray.text = "locked"
	view.nodes[view.selected_node].add_child(stray)
	var worded: String = CHECK.screen_problem(stations, view, named, size)
	stray.free()
	var tiny: String = CHECK.screen_problem(stations, view, named, 0.01)
	view.picture.card.show_card({})
	var no_card: String = CHECK.screen_problem(stations, view, named, size)
	stations.screen(HubCraftTree.STATION).show_rows("Workbench", ["a row"], 0, "", "")
	var listing: String = CHECK.screen_problem(stations, view, named, size)
	Stations._free(stations)
	if clean != "" or misnamed == "" or worded == "" or tiny == "" or listing == "" or no_card == "":
		return "the check said \"%s\" of the filled tree, \"%s\" with another name, \"%s\" with a word on a node, \"%s\" with tiny nodes, \"%s\" with a row, \"%s\" with no card" % [
			clean, misnamed, worded, tiny, listing, no_card]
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
				or (measured.get("card", []) as Array).is_empty() or float(measured.get("icon_deg", 0.0)) <= 0.0 \
				or measured.get("card_rows", []) != Array(HubItemCardView.ROWS) \
				or (measured.get("sources", []) as Array).is_empty() \
				or float(measured.get("target_deg", 0.0)) <= 0.0:
			problem = "the step measured %s" % measured
		if problem == "":
			problem = StationPictures.headless_problem(runner.reports[0].steps[0], ["tree"] as Array[String])
	for path: String in [CHECK.PROFILE_FILE, CHECK.FITTING_FILE]:
		if FileAccess.file_exists(path):
			problem = "the step left %s behind" % path
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	if runner.main != null:
		runner.main.free()
	runner.free()
	return problem
