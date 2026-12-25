extends RefCounted

## The m6 `log_billboard_reading` step (#2589; CRW-2, CMF-6, decision record
## 0005): run through the acceptance runner on the real scene on preset 1, a
## lost run opens the hub and the Logbook billboard's smallest letters read at
## #1359's size from the seat and every place preset 1 hops to, with nothing
## covered from the seat and a picture from the seat. Headless, the picture is
## noted as skipped and never fails the step.

const PART_PATH: String = "res://acceptance/suites/m6/base.json"
const SUITE_PATH: String = "res://acceptance/suites/m6.json"
const CHECK: GDScript = preload("res://acceptance/checks/log_billboard_reading_check.gd")
const Step: GDScript = preload("res://tests/test_m6_log_billboard_step.gd")


func test_the_check_is_registered_and_the_step_is_in_the_base_part() -> String:
	if not AcceptanceCheckFiles.judges().has(CHECK.CHECK):
		return "no check file judges %s: %s" % [CHECK.CHECK, AcceptanceCheckFiles.problem()]
	if not FileAccess.get_file_as_string(PART_PATH).contains("\"id\": \"%s\"" % CHECK.CHECK):
		return "%s has no step %s" % [PART_PATH, CHECK.CHECK]
	return "" if AcceptanceCheckFiles.frame_work().has(CHECK.CHECK) else "the check opens the base in its judge (#2687)"


func test_the_step_reads_the_board_from_the_seat_and_every_place() -> String:
	var runner: AcceptanceRunner = _run()
	var problem: String = ""
	if runner.reports.is_empty() or not runner.reports[0].passed():
		problem = "exit %d: %s" % [runner.exit_code, "\n".join(runner.messages)]
	else:
		var measured: Dictionary = runner.reports[0].steps[0]["measurements"]
		var smallest: Dictionary = measured.get("smallest_text_deg", {})
		var places: HubPlaces = HubPlaces.load_for((runner.main.get("hub") as HubWiring).room.spec)
		var here: int = places.places.filter(func(place: Dictionary) -> bool: return place["room"] == HubRoomFloor.MAIN).size()
		if smallest.size() != here + 1 or not smallest.has(HubLogBillboardReading.SEAT):
			problem = "the step measured from %s" % [smallest.keys()]
		for name: Variant in smallest:
			if problem == "" and float(smallest[name]) < float(HubScreenLook.load_file()["min_text_deg"]):
				problem = "the step passed %.2f° from the %s" % [smallest[name], name]
		if problem == "" and not measured.has("screenshot_seat"):
			problem = "the step saved no picture from the seat"
		elif problem == "" and DisplayServer.get_name() == "headless" \
				and not str(measured["screenshot_seat"]).begins_with("skipped"):
			problem = "a headless run claims a screenshot: %s" % measured["screenshot_seat"]
		if problem == "" and DisplayServer.get_name() == "headless" \
				and not str(runner.reports[0].steps[0]["message"]).contains("the pictures were not judged"):
			problem = "the message hides that no picture was judged: %s" % runner.reports[0].steps[0]["message"]
		if problem == "" and (runner.main.get("hub") as HubWiring).is_open():
			problem = "the check left the hub open"
	Step.new()._done(runner)
	return problem


func _run() -> AcceptanceRunner:
	var suite: AcceptanceSuite = AcceptanceSuite.load_file(SUITE_PATH)
	var kept: Array[AcceptanceStep] = []
	for found: AcceptanceStep in suite.steps:
		if found.id == CHECK.CHECK:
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
	while not runner.finished and frames < Step.FRAME_LIMIT:
		runner.process_frame()
		frames += 1
	return runner
