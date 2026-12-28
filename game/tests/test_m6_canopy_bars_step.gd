extends RefCounted

## The m6 `canopy_bars` step (#2449, CMB-2, CMF-8, DEV-6, decision record
## 0005): it flies the low-hull replay through the scene's own frames, then
## on each preset the shield and energy bars on the canopy read the console's
## values outside the clear middle, and presets 1 and 4 are photographed full
## and low. Run through the acceptance runner in the main scene, as the suite
## runs it.

const PART_PATH: String = "res://acceptance/suites/m6/look.json"
const STEP_ID: String = "canopy_bars"
const CHECK_SCRIPT: String = "res://acceptance/checks/canopy_bars_check.gd"
const REPLAY: String = "res://acceptance/replays/low_hull_test_tunnel.replay"
const FRAME_LIMIT: int = 2400


static func _step() -> AcceptanceStep:
	if not FileAccess.get_file_as_string(PART_PATH).contains("\"%s\"" % STEP_ID):
		return null
	var suites: Array[AcceptanceSuite] = AcceptanceSuite.load_named("m6")
	if suites.size() != 1 or suites[0].error != "":
		return null
	for found: AcceptanceStep in suites[0].steps:
		if found.id == STEP_ID:
			return found
	return null


func test_the_step_is_in_the_look_part() -> String:
	var found: AcceptanceStep = _step()
	if found == null:
		return "m6 look has no %s step" % STEP_ID
	var want: Array[String] = ["final_hash", "outcome", STEP_ID, "no_script_errors"]
	if found.checks != want:
		return "the step checks %s" % [found.checks]
	if found.replay_path != REPLAY:
		return "the step flies %s, expected %s" % [found.replay_path, REPLAY]
	return ""


func test_the_runner_passes_the_step_on_every_preset() -> String:
	var found: AcceptanceStep = _step()
	if found == null:
		return "m6 look has no %s step" % STEP_ID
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
		if int(measured.get("frames_shown_in_flight", 0)) <= 0:
			problem = "the step measured %s" % measured
		for number: int in [1, 4]:
			for shot: String in ["full", "low"]:
				var file: String = "%s_preset%d_%s.png" % [STEP_ID, number, shot]
				if problem == "" and not str(measured.get("screenshots", "")).contains(file):
					problem = "no %s among the screenshots %s" % [file, measured.get("screenshots", "")]
		var flown: CockpitFrame = (main.get("comfort") as ComfortWiring).cockpit_frame
		if problem == "" and (not flown.visible or flown.get_parent().has_node(AcceptanceCockpitPictures.NODE_NAME)):
			problem = "the photographed cockpit was left in the place of the flown one"
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	main.free()
	runner.free()
	return problem


func test_the_check_fails_bars_never_fed_in_flight() -> String:
	var check: GDScript = load(CHECK_SCRIPT)
	var frame: CockpitFrame = CockpitFrame.new(CockpitSpec.for_preset(ComfortPresetFiles.load_number(1)))
	var session: LocalSession = LocalSession.new()
	var verdict: Array = check.judge_presets(frame, session, {},
		func(number: int) -> void: frame.set_spec(CockpitSpec.for_preset(ComfortPresetFiles.load_number(number))),
		1, func(_file: String) -> String: return "")
	frame.free()
	if verdict[0] != AcceptanceReport.RESULT_FAIL or not str(verdict[1]).contains("never fed"):
		return "unfed bars gave %s" % [verdict]
	return ""


func test_the_check_fails_a_bar_that_reads_otherwise_than_the_console() -> String:
	var check: GDScript = load(CHECK_SCRIPT)
	var frame: CockpitFrame = CockpitFrame.new(CockpitSpec.for_preset(ComfortPresetFiles.load_number(2)))
	ConsoleGauges.feed(frame, ShipGauges.of(1.0, 0.4, 0.9), 0.0)
	CanopyBars.feed(frame, ShipGauges.of(1.0, 0.6, 0.9))
	var measured: Dictionary = {}
	var found: String = check.preset_problem(frame, measured, 2)
	frame.free()
	if not found.begins_with("shield reads 0.600 on the canopy"):
		return "a bar reading 0.6 against the console's 0.4 gave \"%s\"" % found
	return ""


func test_the_check_finds_a_camera_above_the_bars() -> String:
	var check: GDScript = load(CHECK_SCRIPT)
	var camera: Camera3D = Camera3D.new()
	var frame: CockpitFrame = CockpitFrame.new(CockpitSpec.for_preset(ComfortPresetFiles.load_number(1)))
	camera.add_child(frame)
	var under: bool = check.under_camera(CanopyBars.of_frame(frame))
	camera.remove_child(frame)
	var free_standing: bool = check.under_camera(CanopyBars.of_frame(frame))
	camera.free()
	frame.free()
	if not under or free_standing:
		return "under a camera %s, standing free %s" % [under, free_standing]
	return ""
