extends RefCounted

## The suite the foveation sweep runs once per setting (#1524; PRF-1, PRF-2,
## GFX-1, DEV-6): first that the level is drawn with the headset's density map
## (`foveation_mode`, #2792), then m1's test-tunnel steps `view_not_flat` and `frame_budget`
## with the same checks and limits, so a row of the sweep's table means what
## those m1 steps mean, and kept out of `all` and `nightly`.

const SUITE_NAME: String = "foveation"
const MODE_STEP_ID: String = "foveation_mode"
const M1_STEP_IDS: Array[String] = ["view_not_flat", "frame_budget"]


static func _raw_steps(suite_name: String) -> Dictionary:
	var path: String = AcceptanceSuite.SUITES_DIR.path_join(suite_name + AcceptanceSuite.SUITE_EXTENSION)
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var by_id: Dictionary = {}
	if data is Dictionary and (data as Dictionary).get("steps") is Array:
		for step: Variant in (data as Dictionary)["steps"]:
			if step is Dictionary:
				by_id[str((step as Dictionary).get("id", ""))] = step
	return by_id


func test_the_suite_loads_by_name_with_its_three_steps() -> String:
	var found: Array[AcceptanceSuite] = AcceptanceSuite.load_named(SUITE_NAME)
	if found.size() != 1 or found[0].error != "":
		return "foveation did not load: %s" % (found[0].error if found.size() == 1 else str(found.size()))
	var ids: Array[String] = []
	for step: AcceptanceStep in found[0].steps:
		ids.append(step.id)
	if ids != [MODE_STEP_ID] + M1_STEP_IDS:
		return "foveation has steps %s" % [ids]
	if found[0].steps[0].checks != ["xr_session", "foveation_mode"]:
		return "the mode step checks %s" % [found[0].steps[0].checks]
	if not found[0].by_name_only:
		return "foveation is not by_name_only"
	return ""


## Field for field, so a limit changed in m1 and not here (or the reverse) fails.
func test_its_flown_steps_are_m1s_steps_unchanged() -> String:
	var ours: Dictionary = _raw_steps(SUITE_NAME)
	var m1: Dictionary = _raw_steps("m1")
	for id: String in M1_STEP_IDS:
		if not m1.has(id):
			return "m1 has no step %s" % id
		if ours.get(id) != m1[id]:
			return "%s differs from m1: %s against %s" % [id, ours.get(id), m1[id]]
	return ""


func test_all_and_nightly_leave_it_out() -> String:
	for asked: String in [AcceptanceSuite.ALL, AcceptanceSuite.NIGHTLY]:
		for suite: AcceptanceSuite in AcceptanceSuite.load_named(asked):
			if suite.name == SUITE_NAME:
				return "%s includes foveation" % asked
	return ""
