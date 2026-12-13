extends "res://tests/base_steps_own_state_checks.gd"

## The base steps of the device suite set the state they need and do not
## inherit it (#1854, #1878, DEV-6, DEV-8, CRW-2, CRF-3, CRF-4, CMF-1). On the
## headset the runner flies every step in one scene, so a step finds the comfort
## preset the step before it left (m6's `map_dash` ends on preset 4) and the
## hub as the last visit left it. In CI each step runs alone from a fresh
## scene, which hid both. Here every step of `suites/m6/base.json`, in the
## suite's order, and then m4's craft_and_fit run one after another in one
## scene, after preset 4 and again after preset 1, with stale scratch files left
## behind, as on the headset. Slow (about a minute and a half per preset), so it
## runs in CI's last shard (`shard_rule.gd`'s SOLO).
## The shared constants and helpers are in `base_steps_own_state_checks.gd`
## (issue #2195).


func test_every_base_step_names_its_own_comfort_preset() -> String:
	var found: Dictionary[String, AcceptanceStep] = _steps()
	for id: String in PRESET_STEPS + LAUNCH_STEPS + ([LAST_STEP] as Array[String]):
		if not found.has(id):
			return "no step %s in m6 or m4" % id
		if found[id].preset == AcceptanceStep.NO_PRESET:
			return "step %s names no comfort preset, so it flies the one the step before left" % id
	if not FileAccess.get_file_as_string(BASE_PATH).contains("\"hub_stations\""):
		return "m6 base has no hub_stations step"
	return ""


func test_every_base_step_passes_in_one_scene_after_preset_4_then_1_with_scratch_files_left() -> String:
	var ids: Array[String] = base_ids() + ([LAST_STEP] as Array[String])
	for preset: int in PRESETS_BEFORE:
		var problem: String = _run_sequence(preset, ids)
		if problem != "":
			return "after preset %d: %s" % [preset, problem]
	return ""


## launch_fade and launch_ask fly the preset they name, not the one left by
## the scene before, and leave no scratch files (#1891 criterion 2).
func test_the_launch_steps_pass_in_one_scene_after_preset_4_then_1_with_scratch_files_left() -> String:
	for preset: int in PRESETS_BEFORE:
		var problem: String = _run_sequence(preset, LAUNCH_STEPS)
		if problem != "":
			return "after preset %d: %s" % [preset, problem]
	return ""


func test_every_left_out_step_is_a_base_step_with_a_reason_and_an_issue() -> String:
	var ids: Array[String] = base_ids()
	if ids.size() < PRESET_STEPS.size():
		return "%s lists %d steps" % [BASE_PATH, ids.size()]
	for id: String in LEFT_OUT:
		if not ids.has(id):
			return "left out %s is not a base step" % id
		if not LEFT_OUT[id].contains("#"):
			return "left out %s names no issue: %s" % [id, LEFT_OUT[id]]
	return ""


## The launch sound counts from the step's own launch, not from earlier
## launches in the same scene (#1878 criterion 2): hub_stations launches first.
func test_the_aim_ray_step_hears_one_launch_after_an_earlier_launch_in_the_scene() -> String:
	var ids: Array[String] = ["hub_stations", LAUNCH_STEP]
	return _run_sequence(PRESETS_BEFORE[0], ids)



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
