extends RefCounted

## The m6 `station_distance` step (#2232; CMF-1, CMF-8, decision record 0005),
## lane-a's `m6/stations` part: on preset 1 a lost run opens the home base,
## the stick hops the pilot through every station's place, and from each the
## lower screen is at least the places file's distance from the eye, with a
## picture of the terminal at each, whose words stood before it was taken
## (#3303). Headless, the pictures are noted as skipped and never fail the step.

const SUITE_PATH: String = "res://acceptance/suites/m6.json"
const PART_PATH: String = "res://acceptance/suites/m6/stations.json"
const STEP_ID: String = "station_distance"
## The idle replay, the destroyed screen's fade, the restart and the hops.
const FRAME_LIMIT: int = 20000

var _words: PictureWordsStood = null


func test_the_step_measures_every_place_on_preset_1() -> String:
	var runner: AcceptanceRunner = _run()
	var problem: String = ""
	if runner.reports.is_empty() or not runner.reports[0].passed():
		problem = "exit %d: %s" % [runner.exit_code, "\n".join(runner.messages)]
	else:
		var step: Dictionary = runner.reports[0].steps[0]
		var measured: Dictionary = step["measurements"].get("screen_m", {})
		var places: HubPlaces = HubPlaces.load_for(HubRoomSpec.load_shipped())
		if measured.size() != places.places.size():
			problem = "measured %s, the places are %s" % [measured.keys(), places.order()]
		for id: Variant in measured:
			if problem == "" and float(measured[id]) < places.lower_screen_min - 0.001:
				problem = "%s's screen is %.3f m away" % [id, float(measured[id])]
		if problem == "":
			problem = _words.problem(places.places.size())
		for id: String in places.order():
			var shot: String = str(step["measurements"].get("screenshot_%s" % id, "none"))
			if problem == "" and DisplayServer.get_name() == "headless" and not shot.begins_with("skipped station_distance_%s.png" % id):
				problem = "a headless run says of the picture at %s: %s" % [id, shot]
		if problem == "" and (runner.main.get("hub") as HubWiring).is_open():
			problem = "the check left the hub open"
	_done(runner)
	return problem


func test_the_step_is_on_preset_1_in_the_stations_part() -> String:
	if not AcceptanceSuite.load_named("m6")[0].includes.has("m6/stations"):
		return "m6 does not include m6/stations"
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(PART_PATH))
	# The Crew station's `crew_rank_card` (#2715) joined it in lane-a's part.
	if typeof(data) != TYPE_DICTIONARY or (data["steps"] as Array).is_empty() or data["steps"][0]["id"] != STEP_ID:
		return "m6/stations does not open with the %s step" % STEP_ID
	for found: AcceptanceStep in AcceptanceSuite.load_file(SUITE_PATH).steps:
		if found.id == STEP_ID:
			return "" if found.preset == 1 else "the step flies preset %d" % found.preset
	return "m6 has no %s step" % STEP_ID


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
	_words = PictureWordsStood.new(runner)
	var frames: int = 0
	while not runner.finished and frames < FRAME_LIMIT:
		runner.process_frame()
		_words.frame_ended()
		frames += 1
	return runner


func _done(runner: AcceptanceRunner) -> void:
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	if runner.main != null:
		runner.main.free()
	runner.free()
