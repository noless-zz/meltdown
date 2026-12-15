extends RefCounted

## The m6 `console_readouts` step (#1462, GFX-2, CMF-8, PLT-5, SLV-1, DEV-6,
## decision record 0005): it flies the m2 slotting replay through the scene's
## own frames, then on each of the four presets the console's slots, held part
## and carried count read the core's in the same place, and no floating panel
## draws. Run through the acceptance runner in the main scene, as the suite runs it.

const PART_PATH: String = "res://acceptance/suites/m6/look.json"
const STEP_ID: String = "console_readouts"
const CHECK_SCRIPT: String = "res://acceptance/checks/console_readouts_check.gd"
const REPLAY: String = "res://acceptance/replays/slot_choice_replace.replay"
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


static func _frame(number: int) -> CockpitFrame:
	return CockpitFrame.new(CockpitSpec.for_preset(ComfortPresetFiles.load_number(number)))


func test_the_step_is_in_the_look_part() -> String:
	var found: AcceptanceStep = _step()
	if found == null:
		return "m6 look has no %s step" % STEP_ID
	var want: Array[String] = ["final_hash", "ship_alive", "canopy_weapons", STEP_ID, "no_script_errors"]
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
		var slot: Array = measured.get("preset4_primary_1", [])
		if int(measured.get("frames_shown_in_flight", 0)) <= 0 or slot.is_empty() or slot[0] == "empty":
			problem = "the step measured %s" % measured
		elif str(measured.get("panel_nodes_drawn", "x")) != "":
			problem = "the panel drew %s" % measured["panel_nodes_drawn"]
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	main.free()
	runner.free()
	return problem


func test_the_check_fails_a_console_never_fed_in_flight() -> String:
	var check: GDScript = load(CHECK_SCRIPT)
	var frame: CockpitFrame = _frame(1)
	var verdict: Array = check.judge_presets(frame, LocalSession.new(), null, {},
		func(number: int) -> void: frame.set_spec(CockpitSpec.for_preset(ComfortPresetFiles.load_number(number))),
		1, func(_n: int) -> String: return "")
	frame.free()
	if verdict[0] != AcceptanceReport.RESULT_FAIL or not str(verdict[1]).contains("never fed"):
		return "an unfed console gave %s" % [verdict]
	return ""


func test_the_check_fails_a_drawn_panel_a_moved_read_out_a_spilling_caption_and_crowded_plates() -> String:
	var check: GDScript = load(CHECK_SCRIPT)
	var session: LocalSession = LocalSession.new()
	var weapon: WeaponDef = WeaponDef.new()
	weapon.name = "Pulse Cannon"
	session.current_ship().primary_slots[0] = weapon
	var frame: CockpitFrame = _frame(1)
	ConsoleReadouts.of_frame(frame).show_values(ConsoleReadoutValues.new())  # A flown frame.
	var panel: StatusPanel = StatusPanel.new()
	panel.show_rows(["hull"] as Array[String])
	var reset: Callable = func(number: int) -> void: frame.set_spec(CockpitSpec.for_preset(ComfortPresetFiles.load_number(number)))
	var drawn: Array = check.judge_presets(frame, session, panel, {}, reset, 1, func(_n: int) -> String: return "")
	panel.show_rows([] as Array[String])
	ConsoleReadouts.of_frame(frame).show_values(ConsoleReadoutValues.new())
	var moved: Callable = func(number: int) -> void:
		var spec: CockpitSpec = CockpitSpec.for_preset(ComfortPresetFiles.load_number(number))
		if number == 3:
			spec.readouts[0].yaw_deg += 5.0
		frame.set_spec(spec)
	var shifted: Array = check.judge_presets(frame, session, panel, {}, moved, 1, func(_n: int) -> String: return "")
	ConsoleReadouts.of_frame(frame).show_values(ConsoleReadoutValues.new())
	var wide: Callable = func(number: int) -> void:
		var spec: CockpitSpec = CockpitSpec.for_preset(ComfortPresetFiles.load_number(number))
		if number == 2:
			spec.readouts[0].label = "PRIMARY GUNS"  # Wider than its plate (#1684).
		frame.set_spec(spec)
	var spilled: Array = check.judge_presets(frame, session, panel, {}, wide, 1, func(_n: int) -> String: return "")
	ConsoleReadouts.of_frame(frame).show_values(ConsoleReadoutValues.new())
	var crowded: Callable = func(number: int) -> void:
		var spec: CockpitSpec = CockpitSpec.for_preset(ComfortPresetFiles.load_number(number))
		if number == 4:
			for readout: CockpitReadout in spec.readouts:
				if readout.id == "miners":
					readout.yaw_deg -= 3.0  # Onto the carried plate (#1689).
		frame.set_spec(spec)
	var crowd: Array = check.judge_presets(frame, session, panel, {}, crowded, 1, func(_n: int) -> String: return "")
	ConsoleReadouts.of_frame(frame).show_values(ConsoleReadoutValues.new())
	var passed: Array = check.judge_presets(frame, session, panel, {}, reset, 1, func(_n: int) -> String: return "")
	panel.free()
	frame.free()
	if drawn[0] != AcceptanceReport.RESULT_FAIL or not str(drawn[1]).contains("still draws HullLabel"):
		return "a drawn hull row gave %s" % [drawn]
	if shifted[0] != AcceptanceReport.RESULT_FAIL or not str(shifted[1]).begins_with("preset 3: primary_1 sits at"):
		return "a moved slot gave %s" % [shifted]
	if spilled[0] != AcceptanceReport.RESULT_FAIL or str(spilled[1]) != "preset 2: primary_1 caption reaches outside its plate":
		return "a caption wider than its plate gave %s" % [spilled]
	if crowd[0] != AcceptanceReport.RESULT_FAIL or str(crowd[1]) != "preset 4: carried plate and miners plate overlap":
		return "plates moved onto each other gave %s" % [crowd]
	if passed[0] != AcceptanceReport.RESULT_PASS:
		return "a console in place with no panel drawn gave %s" % [passed]
	return ""
