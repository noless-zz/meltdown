extends RefCounted

## The `caveins` section of `debris.json` reads key by key (#514, RUN-4, GEN-3,
## ARC-4): the shipped values, a full section, and every bad or missing key
## rejected by name. Separate from `test_generated_caveins.gd` (#2076) because
## these check only the data file, not generated levels, and that file had
## grown past the 300-line limit.

const DEBRIS_FILE: String = "res://data/gen/debris.json"
const CAVEINS: Dictionary = {"count": [1, 2], "thickness": 1.5, "after_seconds": [5, 40],
		"min_start_distance": 10, "min_reactor_distance": 4, "min_robot_distance": 1}


func _file() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(DEBRIS_FILE))


func _plan(data: Dictionary) -> DebrisPlan:
	return DebrisPlan.parse_json(JSON.stringify(data))


## The shipped file without its cave-ins, as before #514.
func _without_caveins() -> DebrisPlan:
	var data: Dictionary = _file()
	data.erase(DebrisPlan.CAVEINS_KEY)
	return _plan(data)


func test_the_caveins_section_reads() -> String:
	var plan: DebrisPlan = _plan(_file())
	if plan.error != "" or plan.caveins == null:
		return "debris.json: %s, caveins %s" % [plan.error, plan.caveins]
	var shipped: DebrisCaveins = plan.caveins
	if shipped.min_count != 0 or shipped.max_count != 1 or shipped.thickness_mm != 1000:
		return "shipped caveins count %d..%d, thickness %d mm" % [shipped.min_count,
				shipped.max_count, shipped.thickness_mm]
	var data: Dictionary = _file()
	data[DebrisPlan.CAVEINS_KEY] = CAVEINS.duplicate(true)
	var parsed: DebrisPlan = _plan(data)
	if parsed.error != "":
		return "CAVEINS read as \"%s\"" % parsed.error
	var read: DebrisCaveins = parsed.caveins
	if read.min_count != 1 or read.max_count != 2 or read.thickness_mm != 1500 \
			or read.min_after_ticks != 5 * MeltdownDebris.TICKS_PER_SECOND \
			or read.max_after_ticks != 40 * MeltdownDebris.TICKS_PER_SECOND \
			or read.min_start_distance_mm != 10000 or read.min_reactor_distance_mm != 4000 \
			or read.min_robot_distance_mm != 1000:
		return "CAVEINS read with the wrong values"
	return "" if _without_caveins().caveins == null else "a file without caveins has cave-ins"


func test_a_bad_caveins_section_is_rejected_naming_the_key() -> String:
	var cases: Array = [
		["count", [2, 1], "caveins.count"], ["count", [0.5, 1], "caveins.count"],
		["count", 1, "caveins.count"], ["thickness", 0, "caveins.thickness"],
		["thickness", 11, "caveins.thickness"], ["thickness", "thick", "caveins.thickness"],
		["after_seconds", [0, 10], "caveins.after_seconds"],
		["after_seconds", [20, 10], "caveins.after_seconds"],
		["after_seconds", 10, "caveins.after_seconds"],
		["min_start_distance", -1, "caveins.min_start_distance"],
		["min_reactor_distance", "far", "caveins.min_reactor_distance"],
		["min_robot_distance", [2], "caveins.min_robot_distance"],
		["loop_weight", 2, "caveins.loop_weight"],
	]
	for case: Array in cases:
		var section: Dictionary = CAVEINS.duplicate(true)
		section[case[0]] = case[1]
		var problem: String = _rejects(section, [case[2]])
		if problem != "":
			return problem
	for key: String in CAVEINS:
		var section: Dictionary = CAVEINS.duplicate(true)
		section.erase(key)
		var problem: String = _rejects(section, ["\"caveins.%s\"" % key])
		if problem != "":
			return problem
	var names: Array = []
	for key: String in DebrisCaveins.KEYS:
		names.append("\"caveins.%s\"" % key)
	var empty: String = _rejects({}, names)
	if empty != "":
		return empty
	return _rejects([], ["caveins"])


func _rejects(section: Variant, names: Array) -> String:
	var data: Dictionary = _file()
	data[DebrisPlan.CAVEINS_KEY] = section
	var plan: DebrisPlan = _plan(data)
	if plan.error == "":
		return "caveins %s accepted" % JSON.stringify(section)
	for name: String in names:
		if not plan.error.contains(name):
			return "error \"%s\" does not name %s" % [plan.error, name]
	return ""
