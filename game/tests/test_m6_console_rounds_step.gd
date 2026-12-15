extends RefCounted

## The m6 `console_rounds` step (#1686, CMB-1, SLV-1, GFX-2, DEV-6, decision
## record 0005): it flies the m2 `secondary_empty` replay, which fires the
## secondaries until empty, through the scene's own frames, and the console's
## secondary read-outs must draw 0 rounds in the empty look. Run through the
## acceptance runner in the main scene, as the suite runs it.

const PART_PATH: String = "res://acceptance/suites/m6/look.json"
const STEP_ID: String = "console_rounds"
const CHECK_SCRIPT: String = "res://acceptance/checks/console_rounds_check.gd"
const REPLAY: String = "res://acceptance/replays/secondary_empty.replay"
const FRAME_LIMIT: int = 4000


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


static func _seeker() -> WeaponDef:
	return WeaponDef.parse_json(FileAccess.get_file_as_string("res://data/weapons/wisp_seeker.json"))


func test_the_step_is_in_the_look_part() -> String:
	var found: AcceptanceStep = _step()
	if found == null:
		return "m6 look has no %s step" % STEP_ID
	var want: Array[String] = ["final_hash", STEP_ID, "canopy_weapons", "no_script_errors"]
	if found.checks != want:
		return "the step checks %s" % [found.checks]
	if found.replay_path != REPLAY:
		return "the step flies %s, expected %s" % [found.replay_path, REPLAY]
	return ""


func test_the_runner_passes_the_step() -> String:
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
		if int(measured.get("frames_shown_in_flight", 0)) <= 0 or not measured.has("secondary1"):
			problem = "the step measured %s" % measured
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	main.free()
	runner.free()
	return problem


func test_the_check_fails_an_unfed_console_rounds_left_and_a_wrong_drawing() -> String:
	var check: GDScript = load(CHECK_SCRIPT)
	var ship: ShipState = ShipState.new()
	ship.secondary_slots[0] = _seeker()
	ship.secondary.ids[0] = "wisp_seeker"
	var console: ConsoleReadouts = ConsoleReadouts.new(CockpitSpec.for_preset(ComfortPresetFiles.load_number(1)).readouts)
	var unfed: Array = check.judge(console, ship, {})
	ship.secondary.ammo[0] = 2
	console.show_values(ConsoleReadoutValues.take(ship, null, null))
	var left: Array = check.judge(console, ship, {})
	ship.secondary.ammo[0] = 0
	var stale: Array = check.judge(console, ship, {})  # The console still draws 2.
	console.show_values(ConsoleReadoutValues.take(ship, null, null))
	var passed: Array = check.judge(console, ship, {})
	console.free()
	if unfed[0] != AcceptanceReport.RESULT_FAIL or not str(unfed[1]).contains("never fed"):
		return "an unfed console gave %s" % [unfed]
	if left[0] != AcceptanceReport.RESULT_FAIL or not str(left[1]).contains("2 left"):
		return "rounds left gave %s" % [left]
	if stale[0] != AcceptanceReport.RESULT_FAIL or not str(stale[1]).contains("draws"):
		return "a console drawing 2 with the core at 0 gave %s" % [stale]
	if passed[0] != AcceptanceReport.RESULT_PASS:
		return "an emptied secondary drawn at 0 gave %s" % [passed]
	return ""
