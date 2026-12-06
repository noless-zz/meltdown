extends RefCounted

## The base steps of the device suite set the state they need and do not
## inherit it (#1854, DEV-6, DEV-8, CRW-2, CRF-3, CRF-4, CMF-1). On the headset
## the runner flies every step in one scene, so a step finds the comfort
## preset the step before it left (m6's `map_dash` ends on preset 4) and the
## hub as the last visit left it. In CI each step runs alone from a fresh
## scene, which hid both. Here every base step and m4's craft_and_fit run one
## after another in one scene, after preset 4 and again after preset 1, with
## stale scratch files left behind, as on the headset.

const BASE_PATH: String = "res://acceptance/suites/m6/base.json"
const M4_PATH: String = "res://acceptance/suites/m4.json"
## The m6 base steps that choose stations and press rows (the ones the
## device run of 4 Dec failed on). Not here: launch_fade and launch_ask, which
## live in other lanes' suite parts and name no preset yet (#1891); logbook_look,
## folded into log_billboard when the Logbook's console lost its gauges (#1827).
const BASE_STEPS: Array[String] = ["hub_stations", "fit_move", "ship_summary", "fitting_ship", "fitting_look",
	"workbench_tree", "workbench_look", "workbench_compare", "locker_look", "craft_moment", "hub_boards",
	"fit_on_ship", "base_launch"]
## Run in one scene in this order: every base step above as the suite lists
## them, then m4's craft_and_fit. hub_stations ends with the aim on the needle
## gun's node, the node fit_move and workbench_tree point at next.
const LAST_STEP: String = "craft_and_fit"
const CHECK_SCRIPT: String = "res://acceptance/checks/%s_check.gd"
const CRAFT_AND_FIT_CHECK: String = "res://acceptance/acceptance_craft_and_fit_check.gd"
## Scratch files a check script may name; each is left stale before the run.
const SCRATCH_CONSTANTS: Array[String] = ["PROFILE_FILE", "FITTING_FILE", "SAVE_FILE"]
## Every step names preset 2, so any other starting preset tests inheritance:
## 4 is the one the device run left (m6's map_dash), 1 the furthest from it.
const PRESETS_BEFORE: Array[int] = [4, 1]
const FRAME_LIMIT: int = 200000
const FRAME: float = 1.0 / 90.0
const PROFILE_PATH: String = "user://t1854_profile.json"


static func _steps() -> Dictionary[String, AcceptanceStep]:
	var found: Dictionary[String, AcceptanceStep] = {}
	var all: Array[AcceptanceStep] = []
	var m6: Array[AcceptanceSuite] = AcceptanceSuite.load_named("m6")
	if m6.size() == 1:
		all.append_array(m6[0].steps)
	all.append_array(AcceptanceSuite.load_file(M4_PATH).steps)
	for step: AcceptanceStep in all:
		if (BASE_STEPS.has(step.id) or step.id == "craft_and_fit") and not found.has(step.id):
			found[step.id] = step
	return found


func test_every_base_step_names_its_own_comfort_preset() -> String:
	var found: Dictionary[String, AcceptanceStep] = _steps()
	for id: String in BASE_STEPS + (["craft_and_fit"] as Array[String]):
		if not found.has(id):
			return "no step %s in m6 or m4" % id
		if found[id].preset == AcceptanceStep.NO_PRESET:
			return "step %s names no comfort preset, so it flies the one the step before left" % id
	if not FileAccess.get_file_as_string(BASE_PATH).contains("\"hub_stations\""):
		return "m6 base has no hub_stations step"
	return ""


func test_every_base_step_passes_in_one_scene_after_preset_4_then_1_with_scratch_files_left() -> String:
	for preset: int in PRESETS_BEFORE:
		var problem: String = _run_sequence(preset)
		if problem != "":
			return "after preset %d: %s" % [preset, problem]
	return ""


## Flies every base step and craft_and_fit one after another in one scene that
## starts on `preset_before`, as the headset's runner does.
static func _run_sequence(preset_before: int) -> String:
	var found: Dictionary[String, AcceptanceStep] = _steps()
	var suite: AcceptanceSuite = AcceptanceSuite.new()
	suite.name = "m6"
	var scratch: Array[String] = []
	for id: String in BASE_STEPS + ([LAST_STEP] as Array[String]):
		if not found.has(id):
			return "no step %s" % id
		suite.steps.append(found[id])
		scratch.append_array(_scratch_files(found[id]))
	for path: String in scratch:  # Left by an earlier, stopped run: each step starts its own.
		_leave_scratch(path)
	var suites: Array[AcceptanceSuite] = [suite]
	var runner: AcceptanceRunner = AcceptanceRunner.new()
	runner.quit_callback = func(_code: int) -> void: pass
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	main.get_node("XRRig").call("build")
	main.call("_ready")
	main.call("set_comfort_preset", preset_before)
	runner.setup(main, suites, null)
	var frames: int = 0
	while not runner.finished and frames < FRAME_LIMIT:
		runner.process_frame()
		frames += 1
	var problem: String = ""
	if not runner.finished or runner.exit_code != AcceptanceRunner.EXIT_PASS:
		problem = "exit %d: %s" % [runner.exit_code, "\n".join(runner.messages)]
	elif (runner.main.get("comfort") as ComfortWiring).number != found[LAST_STEP].preset:
		problem = "the last step flew preset %d" % (runner.main.get("comfort") as ComfortWiring).number
	for path: String in scratch:
		if problem == "" and FileAccess.file_exists(path):
			problem = "a step left its scratch file %s behind" % path
		_remove(path)
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	if runner.main != null:
		runner.main.free()
	runner.free()
	return problem


## The scratch files the step's checks write, read from their scripts' constants.
static func _scratch_files(step: AcceptanceStep) -> Array[String]:
	var files: Array[String] = []
	for check: String in step.checks:
		var path: String = CRAFT_AND_FIT_CHECK if check == LAST_STEP else CHECK_SCRIPT % check
		if not ResourceLoader.exists(path):
			continue
		var constants: Dictionary = (load(path) as GDScript).get_script_constant_map()
		for name: String in SCRATCH_CONSTANTS:
			if constants.get(name) is String and not files.has(constants[name]):
				files.append(constants[name])
	return files


func test_a_missing_workbench_row_names_the_bank_and_what_the_workbench_offers() -> String:
	var main: Node = _hub_main()
	var hub: HubWiring = main.get("hub")
	var problem: String = ""
	if not hub.is_open():
		problem = "losing the run did not open the hub"
	else:
		var message: String = AcceptanceCraftAndFitCheck.no_row(hub, "glass_cannon")
		for part: String in ["glass_cannon", "scrap_alloy x3", "cell_salts x2", "offers [", "needle_gun"]:
			if not message.contains(part):
				problem = "the message does not name %s: %s" % [part, message]
				break
	main.free()
	_remove(PROFILE_PATH)
	return problem


## The main scene at the hub after losing level 1 of a run whose profile banks
## enough for the needle gun, saved to a scratch file.
func _hub_main() -> Node:
	_remove(PROFILE_PATH)
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	main.get_node("XRRig").call("build")
	main.call("_ready")
	var level_start: LevelStart = main.get("level_start")
	var run: RunWiring = RunWiring.new(12345, ProfileStore.new(PROFILE_PATH), func() -> int: return 77,
		"{\"first_levels\": 3, \"cap\": 3, \"curve\": \"plus_one\", \"seed_salt\": 2654435769}", false)
	run.profile.bank({"scrap_alloy": 3, "cell_salts": 2})
	level_start.run = run
	level_start.source = run.level_source()
	(main.get("destroyed") as DestroyedWiring).escape.run = run
	main.call("restart_level")
	_fly(main, 0.1, {})
	(main.get("session") as LocalSession).sim.ships[0].hull = 0.0
	_fly(main, 5.0, {})
	_fly(main, FRAME, {DestroyedWiring.RESTART_BUTTON: true})
	_fly(main, FRAME, {})
	return main


static func _fly(main: Node, seconds: float, buttons: Dictionary) -> void:
	var values: Dictionary = ControllerSampler.idle_values()
	values["buttons"] = buttons
	for i: int in ceili(seconds / FRAME):
		main.call("apply_controls", values)
		main.call("advance_frame", FRAME)


static func _leave_scratch(path: String) -> void:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file != null:
		file.store_string("{\"banked\": {\"scrap_alloy\": 99}, \"left\": \"by an earlier run\"}")
		file.close()


static func _remove(path: String) -> void:
	for each: String in [path, SafeFileWrite.temp_path(path)]:
		if FileAccess.file_exists(each):
			DirAccess.remove_absolute(each)
