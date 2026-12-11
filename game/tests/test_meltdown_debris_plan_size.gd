extends RefCounted

## Keeps `core/meltdown_debris.gd` and `gen/debris_plan.gd` under 260 lines
## (#2127), since each new mine theme (GEN-4) brings its own debris, and checks
## that what moved to `MeltdownDebrisEntries` and `DebrisPlanFields` is still
## reached through `MeltdownDebris` and `DebrisPlan`. A file of its own so the
## existing debris tests keep their tests as they were.

const MAX_LINES: int = 260
const PATHS: Array[String] = ["res://core/meltdown_debris.gd", "res://gen/debris_plan.gd"]


func test_debris_files_stay_under_260_lines() -> String:
	for path: String in PATHS:
		var text: String = FileAccess.get_file_as_string(path)
		if text == "":
			return "could not read %s" % path
		var lines: int = text.split("\n").size()
		if text.ends_with("\n"):
			lines -= 1
		if lines > MAX_LINES:
			return "%s is %d lines, over %d" % [path, lines, MAX_LINES]
	return ""


func test_meltdown_debris_still_answers_for_its_entries() -> String:
	if not (MeltdownDebris.new() is MeltdownDebrisEntries):
		return "MeltdownDebris no longer extends MeltdownDebrisEntries"
	if MeltdownDebris.TICKS_PER_SECOND != 60 or MeltdownDebris.MIN_SIZE_MM != 100:
		return "the debris constants are not reached through MeltdownDebris"
	if not MeltdownDebris.KEYS.has("damage_per_second"):
		return "MeltdownDebris.KEYS lost a key"
	var debris: MeltdownDebris = MeltdownDebris.parse_json(
			"[{\"position\": [0, -15, -45], \"radius\": 1.5, \"after_seconds\": 10},"
			+ " {\"position\": [0, 0, -80], \"size\": [6, 6, 0.5], \"after_seconds\": 20}]")
	if debris.error != "":
		return "a valid list no longer parses: %s" % debris.error
	if debris.size() != 2 or debris.radii_mm[0] != 1500 or debris.after_ticks[1] != 1200:
		return "parsed entries are not as before"
	if debris.sizes_mm[1] != Vector3i(6000, 6000, 500) or debris.is_box(0):
		return "a box entry is not read as before"
	if debris.state_hash() != hash(["debris", 0]):
		return "fresh debris no longer hashes as before"
	var bad: MeltdownDebris = MeltdownDebris.parse([{"position": [0, 0, 0]}])
	if bad.error != "debris 0: missing key \"after_seconds\"" or bad.size() != 0:
		return "a rejected list reports \"%s\"" % bad.error
	return ""


func test_debris_plan_still_answers_for_its_fields() -> String:
	var plan: DebrisPlan = DebrisPlan.parse_json(
			"{\"count\": [2, 5], \"radius\": [1.5, 3], \"after_seconds\": [8, 60],"
			+ " \"min_start_distance\": 15, \"min_reactor_distance\": 6, \"min_robot_distance\": 2,"
			+ " \"latest_fall_fraction\": 0.8}")
	if not (plan is DebrisPlanFields):
		return "DebrisPlan no longer extends DebrisPlanFields"
	if plan.error != "":
		return "a valid plan no longer parses: %s" % plan.error
	if plan.min_count != 2 or plan.max_count != 5 or plan.min_radius_mm != 1500 \
			or plan.max_after_ticks != 3600 or plan.min_start_distance_mm != 15000:
		return "plan fields are not read as before"
	if DebrisPlan.TRIES != 64 or DebrisPlan.DOORS_KEY != "doors" \
			or DebrisPlan.MIN_FALL_FRACTION != 0.1:
		return "the plan constants are not reached through DebrisPlan"
	if plan.escape_validator == null or plan.doors != null:
		return "plan defaults are not as before"
	return ""
