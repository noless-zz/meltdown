extends RefCounted

## The m6 `workbench_compare` step (#1744, CRW-2, CRF-3, CRF-4, DEV-1,
## decision record 0005): run through the acceptance runner on the real scene,
## a shield upgrade's card on the Workbench compares it with what is fitted
## and with the default ship. The pilot's own files are never touched.

const StationPictures: GDScript = preload("res://tests/station_picture_checks.gd")
const PART_PATH: String = "res://acceptance/suites/m6/base.json"
const CHECK: GDScript = preload("res://acceptance/checks/workbench_compare_check.gd")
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
	var found: AcceptanceStep = _step()
	if found == null or found.checks[-1] != CHECK.CHECK:
		return "the step's checks are %s; its own check must be last" % [found.checks if found != null else []]
	return ""


func test_the_check_finds_a_missing_or_wrong_comparison() -> String:
	var opened: Array = TreeView._on_the_bench()
	var hub: HubText = opened[0]
	var stations: HubStations = opened[1]
	var view: HubTreeView = stations.tree_view(HubCraftTree.STATION)
	var card: HubItemCardView = view.picture.card
	var model: HubModel = hub.model
	model.parts = HubPartInfo.load_shipped()
	var wanted: Array[String] = HubCardCompare.lines(model, "glass_core_shield")
	var caption: Dictionary = HubTreeCaption.of(model, "glass_core_shield")
	card.show_card(caption)
	var clean: String = CHECK.card_problem(card, wanted, "Shield")
	var unnamed: String = CHECK.card_problem(card, wanted, "Nothing Such")
	var other: String = CHECK.card_problem(card, ["Vs fitted: another line"] as Array[String], "Shield")
	caption["compare"] = [] as Array[String]
	card.show_card(caption)
	var missing: String = CHECK.card_problem(card, wanted, "Shield")
	Stations._free(stations)
	if clean != "" or unnamed == "" or other == "" or missing == "":
		return "the check said \"%s\" of the card, \"%s\" with no shield word, \"%s\" with other lines, \"%s\" with none" % [
			clean, unnamed, other, missing]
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
		if (measured.get("compare", []) as Array).is_empty() or str(measured.get("node", "")) == "":
			problem = "the step measured %s" % measured
		if problem == "":
			problem = StationPictures.headless_problem(runner.reports[0].steps[0], ["card"] as Array[String])
	for path: String in [CHECK.PROFILE_FILE, CHECK.FITTING_FILE]:
		if FileAccess.file_exists(path):
			problem = "the step left %s behind" % path
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	if runner.main != null:
		runner.main.free()
	runner.free()
	return problem
