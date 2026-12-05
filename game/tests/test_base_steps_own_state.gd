extends RefCounted

## The base steps of the device suite set the state they need and do not
## inherit it (#1854, DEV-6, DEV-8, CRW-2, CRF-3, CRF-4, CMF-1). On the headset
## the runner flies every step in one scene, so a step finds the comfort
## preset the step before it left (m6's `map_dash` ends on preset 4) and the
## hub as the last visit left it. In CI each step runs alone from a fresh
## scene, which hid both. Here the steps run one after another in one scene,
## after preset 4 and with scratch files left behind, as on the headset.

const BASE_PATH: String = "res://acceptance/suites/m6/base.json"
const M4_PATH: String = "res://acceptance/suites/m4.json"
## The m6 base steps that choose stations and press rows (the ones the
## device run of 4 Dec failed on), and m4's craft_and_fit.
const BASE_STEPS: Array[String] = ["hub_stations", "fit_move", "ship_summary", "fitting_ship", "fitting_look",
	"workbench_tree", "workbench_look", "workbench_compare", "locker_look", "craft_moment", "hub_boards",
	"logbook_look", "base_launch"]
## Run in one scene in this order: hub_stations ends with the aim on the
## needle gun's node, the node fit_move and workbench_tree point at next.
const SEQUENCE: Array[String] = ["hub_stations", "fit_move", "workbench_tree", "craft_and_fit"]
const CHECKS: Dictionary[String, String] = {
	"hub_stations": "res://acceptance/checks/hub_stations_check.gd",
	"fit_move": "res://acceptance/checks/fit_move_check.gd",
	"workbench_tree": "res://acceptance/checks/workbench_tree_check.gd",
	"craft_and_fit": "res://acceptance/acceptance_craft_and_fit_check.gd",
}
const PRESET_BEFORE: int = 4
const FRAME_LIMIT: int = 40000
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


func test_the_steps_pass_one_after_another_after_preset_4_with_scratch_files_left() -> String:
	var found: Dictionary[String, AcceptanceStep] = _steps()
	var suite: AcceptanceSuite = AcceptanceSuite.new()
	suite.name = "m6"
	for id: String in SEQUENCE:
		if not found.has(id):
			return "no step %s" % id
		suite.steps.append(found[id])
	for id: String in SEQUENCE:  # Left by an earlier, stopped run: each step starts its own.
		_leave_scratch(load(CHECKS[id]).PROFILE_FILE)
	var suites: Array[AcceptanceSuite] = [suite]
	var runner: AcceptanceRunner = AcceptanceRunner.new()
	runner.quit_callback = func(_code: int) -> void: pass
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	main.get_node("XRRig").call("build")
	main.call("_ready")
	main.call("set_comfort_preset", PRESET_BEFORE)
	runner.setup(main, suites, null)
	var frames: int = 0
	while not runner.finished and frames < FRAME_LIMIT:
		runner.process_frame()
		frames += 1
	var problem: String = ""
	if not runner.finished or runner.exit_code != AcceptanceRunner.EXIT_PASS:
		problem = "exit %d: %s" % [runner.exit_code, "\n".join(runner.messages)]
	elif (main.get("comfort") as ComfortWiring).number != found[SEQUENCE[-1]].preset:
		problem = "the last step flew preset %d" % (main.get("comfort") as ComfortWiring).number
	for id: String in SEQUENCE:
		if problem == "" and FileAccess.file_exists(load(CHECKS[id]).PROFILE_FILE):
			problem = "step %s left its scratch profile behind" % id
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	if runner.main != null:
		runner.main.free()
	runner.free()
	return problem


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
		"{\"min_levels\": 3, \"max_levels\": 3, \"seed_salt\": 2654435769}", false)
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
