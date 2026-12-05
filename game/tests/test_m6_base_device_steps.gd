extends RefCounted

## Four m6 base steps that failed on the headset on 4 Dec (#1862, CRW-2,
## CMF-1, CMF-3, CMF-8, AUD-1, DEV-6, ARC-3, decision records 0005 and 0009),
## each flown through the acceptance runner on the real scene on every preset
## it applies to:
##
## - `checklist_at_base`: the suite flies over half an hour on the headset,
##   the take-a-break prompt's interval on presets 1 to 3, and the prompt takes
##   a menu tap first (0009). The step's tap went to the prompt; the step now
##   taps a showing prompt away first. The hub never took the tap.
## - `base_walk`: the resting hand's aim chose stations mid-walk and choosing
##   hopped (`test_hub_walk_aim_no_hop.gd` has the unit tests).
## - `hub_stations`: taking a station into use requests the select sound.
## - `hub_screens`: "No crew yet" and the other small words were read while
##   the stations built their pictures under the arrival cover; the step now
##   waits the arrival out, and the empty-state lines read at the step's size.

const STEP_IDS: Array[String] = ["checklist_at_base", "base_walk", "hub_stations", "hub_screens"]
const PRESETS: Array[int] = [1, 2, 3, 4]
## base_walk walks on presets 2 to 4 only; preset 1 hops (CMF-8, `base_hops`).
const WALK_PRESETS: Array[int] = [2, 3, 4]
const FRAME_LIMIT: int = 200000
## The take-a-break interval on presets 1 to 3: the prompt is due as the
## step starts, as it was after the headset's earlier steps.
const BREAK_DUE_SECONDS: float = 30.0 * 60.0
const ROOM_CHECK: GDScript = preload("res://acceptance/checks/hub_room_check.gd")
const EMPTY_PROFILE: String = "user://t1862_empty_profile.json"
const EMPTY_FITTING: String = "user://t1862_empty_fitting.json"
const HUB_FILE: String = "res://data/hub/hub.json"


static func _step(id: String) -> AcceptanceStep:
	var suites: Array[AcceptanceSuite] = AcceptanceSuite.load_named("m6")
	if suites.size() != 1 or suites[0].error != "":
		return null
	for found: AcceptanceStep in suites[0].steps:
		if found.id == id:
			return found
	return null


## Flies step `id` on `preset` in a fresh scene; `before` gets the scene first.
## [runner's exit message or "", the step's report entry].
static func _fly(id: String, preset: int, before: Callable = Callable()) -> Array:
	var step: AcceptanceStep = _step(id)
	if step == null:
		return ["m6 has no %s step" % id, {}]
	step.preset = preset
	var suite: AcceptanceSuite = AcceptanceSuite.new()
	suite.name = "m6"
	suite.steps.append(step)
	var suites: Array[AcceptanceSuite] = [suite]
	var runner: AcceptanceRunner = AcceptanceRunner.new()
	runner.quit_callback = func(_code: int) -> void: pass
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	main.get_node("XRRig").call("build")
	main.call("_ready")
	if before.is_valid():
		before.call(main)
	runner.setup(main, suites, null)
	var frames: int = 0
	while not runner.finished and frames < FRAME_LIMIT:
		runner.process_frame()
		frames += 1
	var problem: String = ""
	var entry: Dictionary = {}
	if not runner.reports.is_empty() and not runner.reports[0].steps.is_empty():
		entry = runner.reports[0].steps[0]
	if not runner.finished or runner.exit_code != AcceptanceRunner.EXIT_PASS:
		problem = "%s on preset %d: %s" % [id, preset, entry.get("message", "exit %d" % runner.exit_code)]
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	if runner.main != null:
		runner.main.free()
	runner.free()
	return [problem, entry]


func test_each_step_names_its_own_comfort_preset() -> String:
	for id: String in STEP_IDS:
		var found: AcceptanceStep = _step(id)
		if found == null:
			return "m6 has no %s step" % id
		if found.preset == AcceptanceStep.NO_PRESET:
			return "%s names no comfort preset, so it flies the one the step before left" % id
	return ""


func test_a_tap_at_the_base_opens_the_menu_on_every_preset_with_the_break_prompt_due() -> String:
	for preset: int in PRESETS:
		var flown: Array = _fly("checklist_at_base", preset, func(main: Node) -> void:
			var reminder: BreakReminder = (main.get("break_prompt") as BreakPromptWiring).reminder
			reminder.set_enabled(true)
			reminder.advance(BREAK_DUE_SECONDS, true))
		if flown[0] != "":
			return flown[0]
		var dismissed: bool = (flown[1]["measurements"] as Dictionary).get("break_prompt", "") == "dismissed"
		if dismissed != (preset != 4):  # Preset 4 sets no reminder.
			return "preset %d: the prompt was %s" % [preset, "dismissed" if dismissed else "never shown"]
	return ""


func test_a_tap_at_the_base_opens_the_menu_on_every_preset_without_a_prompt() -> String:
	for preset: int in PRESETS:
		var flown: Array = _fly("checklist_at_base", preset, func(main: Node) -> void:
			(main.get("break_prompt") as BreakPromptWiring).reminder.set_enabled(false))
		if flown[0] != "":
			return flown[0]
	return ""


func test_walking_to_the_seat_passes_on_every_walking_preset() -> String:
	for preset: int in WALK_PRESETS:
		var flown: Array = _fly("base_walk", preset)
		if flown[0] != "":
			return flown[0]
	return ""


func test_taking_a_station_into_use_requests_the_select_sound_on_every_preset() -> String:
	for preset: int in PRESETS:
		var flown: Array = _fly("hub_stations", preset)
		if flown[0] != "":
			return flown[0]
		var heard: String = str((flown[1]["measurements"] as Dictionary).get("hub_sounds", ""))
		if not heard.split(",").has(HubSoundTable.SELECT):
			return "preset %d requested %s, no select" % [preset, heard]
	return ""


func test_the_base_screens_read_at_the_least_size_on_every_preset() -> String:
	for preset: int in PRESETS:
		var flown: Array = _fly("hub_screens", preset)
		if flown[0] != "":
			return flown[0]
	return ""


func test_the_empty_crew_lines_read_at_the_least_size_at_the_crew_station() -> String:
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	main.get_node("XRRig").call("build")
	main.call("_ready")
	main.call("set_comfort_preset", 2)
	var problem: String = _empty_crew_problem(main)
	main.free()
	for path: String in [EMPTY_PROFILE, EMPTY_FITTING]:
		for each: String in [path, SafeFileWrite.temp_path(path)]:
			if FileAccess.file_exists(each):
				DirAccess.remove_absolute(each)
	return problem


## The hub file's empty-crew line and its note ("No crew yet", "Rescue miners to sign on").
static func _empty_crew_lines() -> Array[String]:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(HUB_FILE))
	return [str(data["empty_crew"]), str(data["text"]["empty_crew_note"])]


## Opens the base after losing a run of a pilot with no crew, takes the crew
## station into use and measures its empty-state lines from the pilot's eye.
static func _empty_crew_problem(main: Node) -> String:
	var level_start: LevelStart = main.get("level_start")
	var run: RunWiring = RunWiring.new(12345, ProfileStore.new(EMPTY_PROFILE), func() -> int: return 77,
		"{\"first_levels\": 3, \"cap\": 3, \"curve\": \"plus_one\", \"seed_salt\": 2654435769}", false)
	run.ship.fittings = FittingStore.new(EMPTY_FITTING)
	level_start.run = run
	level_start.source = run.level_source()
	(main.get("destroyed") as DestroyedWiring).escape.run = run
	main.call("restart_level")
	ROOM_CHECK._frame(main, {})
	var hub: HubWiring = main.get("hub")
	var opened: Array = ROOM_CHECK.judge_open_room(main, hub, {})
	if opened[0] != AcceptanceReport.RESULT_PASS:
		return str(opened[1])
	var arrival: String = ROOM_CHECK.wait_for_arrival(main, hub)
	if arrival != "":
		return arrival
	if not AcceptanceCraftAndFitCheck.choose_station(main, hub, "crew"):
		return "the crew station was not taken into use (highlighted %s, in use %s, opening %s, hopping %s)" % [
			hub.stations.highlighted_id(), hub.stations.in_use, hub.stations.opening(), hub.hop.hopping()]
	hub.stations.advance(HubStations.SETTLE_SECONDS)
	var look: Dictionary = HubScreenLook.load_file()
	var wanted: Array[String] = _empty_crew_lines()
	var seen: Array[String] = []
	for sized: Dictionary in HubScreenMeasure.label_sizes(hub.room.get_node("Station_crew"), hub.room,
			look["cap_height_ratio"], look["vertical_fov_deg"], look["eye_height_px"]):
		var text: String = str(sized["text"])
		if not wanted.has(text):
			continue
		seen.append(text)
		if float(sized["deg"]) < float(look["min_text_deg"]) or float(sized["px"]) < float(look["min_text_px"]):
			return "\"%s\" is %.2f deg, %.1f px at the crew station; the least is %s deg, %s px" % [text,
				sized["deg"], sized["px"], look["min_text_deg"], look["min_text_px"]]
	for text: String in wanted:
		if not seen.has(text):
			return "the crew station in use with no crew shows no \"%s\" line" % text
	return ""
