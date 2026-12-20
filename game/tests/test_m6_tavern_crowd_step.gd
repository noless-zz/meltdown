extends RefCounted

## The m6 `tavern_crowd` step (#1769, part 2 of #1757; CRW-1, CRW-2, GFX-2,
## decision record 0005): a lost run opens the hub in the home base room, and
## crews of 0, 1, 5 and 60 miners each show exactly that many figures in the
## tavern, pictured through its doorway; some of the sixty then walk, and the
## hall is pictured before and after (#2789). Headless, the pictures are noted as
## skipped and never fail the step. `m6/perf.json` times the base with a
## profile that fills every place in the tavern (PRF-1, #2418), a full hall of
## 1000 since #2536.

const SUITE_PATH: String = "res://acceptance/suites/m6.json"
const PERF_PART: String = "res://acceptance/suites/m6/perf.json"
const STEP_ID: String = "tavern_crowd"
const PERF_STEP_ID: String = "tavern_crowd_frames"
## The idle replay, the destroyed screen's fade and the restart.
const FRAME_LIMIT: int = 20000


func test_the_step_passes_and_notes_a_picture_per_crew() -> String:
	var runner: AcceptanceRunner = _run()
	var problem: String = ""
	if runner.reports.is_empty() or not runner.reports[0].passed():
		problem = "exit %d: %s" % [runner.exit_code, "\n".join(runner.messages)]
	else:
		var measured: Dictionary = runner.reports[0].steps[0]["measurements"]
		var shown: Dictionary = measured.get("shown", {})
		for count: int in [0, 1, 5, 60]:
			if int(shown.get(str(count), -1)) != count:
				problem = "a crew of %d showed %s figures: %s" % [count, shown.get(str(count)), measured]
			var got: String = str(measured.get("screenshot_%d" % count, ""))
			if DisplayServer.get_name() == "headless" and not got.begins_with("skipped"):
				problem = "a headless run claims a picture of %d: %s" % [count, got]
			elif DisplayServer.get_name() != "headless" and not (got.begins_with("skipped")
					or got.ends_with("%s_%d.png" % [STEP_ID, count])):
				problem = "the picture of %d was saved under another name: %s" % [count, got]
		if problem == "" and int(measured.get("walked", 0)) < 1:
			problem = "no miner walked: %s" % measured
		if problem == "" and not (measured.has("screenshot_hall") and measured.has("screenshot_hall_walked")):
			problem = "the hall is not pictured before and after the walk"
		var hub: HubWiring = runner.main.get("hub") as HubWiring
		if problem == "" and hub.is_open():
			problem = "the check left the hub open"
		var run: RunWiring = (runner.main.get("level_start") as LevelStart).run
		var cap: int = mini(hub.room.crowd.places.size(), hub.room.crowd.spec.hall.max_miners)
		if problem == "" and hub.room.crowd.shown() != mini(run.profile.crew.size(), cap):
			problem = "the check left %d figures for a crew of %d" % [hub.room.crowd.shown(), run.profile.crew.size()]
	_done(runner)
	return problem


func test_the_perf_part_times_the_base_with_a_full_tavern() -> String:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PERF_PART))
	for step: Variant in (parsed as Dictionary).get("steps", []):
		if step["id"] != PERF_STEP_ID:
			continue
		if not (step["checks"] as Array).has("base_station_frames"):
			return "%s does not time the base's frames" % PERF_STEP_ID
		var profile: Profile = Profile.parse_json(FileAccess.get_file_as_string(step["profile"]))
		var planned: Variant = HubTavernPlaces.plan(HubTavernCrowdSpec.load_shipped(), HubRoomSpec.load_shipped())
		var spec: HubTavernCrowdSpec = HubTavernCrowdSpec.load_shipped()
		var places: int = mini((planned as Array).size(), spec.hall.max_miners) if planned is Array else 0
		# A full hall (#2536): the profile fills every place the cap allows, 1000 as shipped.
		if profile.error != "" or places < 1000 or profile.crew.size() < places:
			return "%s's profile holds %d crew for %d places (%s)" % [PERF_STEP_ID, profile.crew.size(), places, profile.error]
		return ""
	return "m6/perf.json has no %s step" % PERF_STEP_ID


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
	var frames: int = 0
	while not runner.finished and frames < FRAME_LIMIT:
		runner.process_frame()
		frames += 1
	return runner


func _done(runner: AcceptanceRunner) -> void:
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	if runner.main != null:
		runner.main.free()
	runner.free()
