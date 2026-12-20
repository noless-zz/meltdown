extends RefCounted

## The m6 `tavern_crowd` step (#1769, part 2 of #1757; CRW-1, CRW-2, GFX-2,
## decision record 0005): the hub opens in the home base room, and
## crews of 0, 1, 5 and 60 miners each show exactly that many figures in the
## tavern, pictured through its doorway; some of the sixty then walk, and the
## hall is pictured before and after (#2789), and last the hall is filled and
## pictured from inside (#2718). Headless, the pictures are noted as
## skipped and never fail the step. `m6/perf.json` times the base with a
## profile that fills every place in the tavern (PRF-1, #2418), a full hall of
## 1000 since #2536.

const CHECK: GDScript = preload("res://acceptance/checks/tavern_crowd_check.gd")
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
		var full: int = hub.room.crowd.spec.hall.max_miners
		var figures: int = int(measured.get("full_figures", 0))
		if problem == "" and (figures < 1 or figures + int(measured.get("full_stand_ins", 0)) != full
				or not measured.has("screenshot_full")):
			problem = "a full hall of %d is not reported and pictured: %s" % [full, measured]
		if problem == "" and not hub.room.crowd.is_processing():
			problem = "the check left the crowd standing still"
		if problem == "" and hub.is_open():
			problem = "the check left the hub open"
		var run: RunWiring = (runner.main.get("level_start") as LevelStart).run
		var cap: int = mini(hub.room.crowd.places.size(), hub.room.crowd.spec.hall.max_miners)
		if problem == "" and hub.room.crowd.shown() != mini(run.profile.crew.size(), cap):
			problem = "the check left %d figures for a crew of %d" % [hub.room.crowd.shown(), run.profile.crew.size()]
	_done(runner)
	return problem


func test_the_pictures_wait_for_drawn_frames() -> String:
	for check: String in ["base_layout", "tavern_crowd", "hub_icons", "crew_look"]:
		if not AcceptanceCheckFiles.frame_work().has(check):
			return "%s opens the base in its judge (#2687)" % check
	return ""


func test_a_crew_of_four_or_more_holds_every_role_and_rank() -> String:
	var role_ids: Array[String] = []
	role_ids.assign(HubTavernCrowdSpec.load_shipped().roles.keys())
	var rank_count: int = CrewRanks.shipped().count()
	var sizes: Array[int] = CHECK.COUNTS.duplicate()
	sizes.append_array([4, HubTavernCrowdSpec.load_shipped().hall.max_miners])
	for count: int in sizes:
		var crew: Dictionary = CHECK.crew_of(count, role_ids, rank_count)
		var ranks: Array[int] = crew["ranks"]
		var roles: Array[String] = crew["roles"]
		if roles.size() != count or ranks.size() != count:
			return "a crew of %d has %d roles and %d ranks" % [count, roles.size(), ranks.size()]
		for rank: int in range(1, rank_count + 1):
			if count >= 4 and not ranks.has(rank):
				return "a crew of %d has nobody of rank %d" % [count, rank]
		if ranks.any(func(rank: int) -> bool: return rank < 1 or rank > rank_count):
			return "a crew of %d has a rank outside 1 to %d" % [count, rank_count]
		if count >= 4 and not role_ids.all(func(role: String) -> bool: return roles.has(role)):
			return "a crew of %d lacks a role" % count
	return ""


func test_a_full_hall_of_one_flat_colour_is_a_problem() -> String:
	var measured: Dictionary = {}
	var image: Image = Image.create(128, 72, false, Image.FORMAT_RGB8)
	image.fill(Color(0.1, 0.1, 0.12))
	var flat: String = CHECK.flat_problem(image, measured)
	for x: int in 128:
		for y: int in 72:
			image.set_pixel(x, y, Color.from_hsv(float(x) / 128.0, 0.8, float(y) / 72.0))
	var varied: String = CHECK.flat_problem(image, measured)
	if not flat.contains("one flat colour") or varied != "" or not measured.has("full_stddev"):
		return "flat gave \"%s\", a picture with much in it \"%s\"" % [flat, varied]
	return "" if CHECK.flat_problem(null, measured) != "" else "a picture that cannot be read passes"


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
