extends RefCounted

## The hit-shake data file and the effect's boundary with the simulation
## (CMF-1, CMF-3, ARC-3, ARC-4): the file loads, its keys match the fields and
## are range-checked, and the effect reads nothing from `core/` but `SimEvent`.
## Split from `test_hit_shake.gd` (#2150) to keep that file under the 300-line
## limit; the motion tests per preset stay there.

const SCRIPT_PATH: String = "res://xr/hit_shake.gd"
const CORE_DIR: String = "res://core"


func _valid_data() -> Dictionary:
	return {
		"max_offset_m": 0.02, "max_roll_deg": 6.0, "decay_s": 0.4,
		"full_impact_speed_m_per_s": 15.0, "shake_frequency_hz": 18.0,
		"full_hit_damage": 16.0,
	}


func test_data_file_loads() -> String:
	var shake: HitShake = HitShake.load_file()
	if shake.error != "":
		return shake.error
	if shake.max_offset_m <= 0.0 or shake.decay_s <= 0.0:
		return "shipped file shows no shake: offset %f, decay %f" % [shake.max_offset_m, shake.decay_s]
	return ""


func test_keys_match_the_fields() -> String:
	var fields: Array[String] = []
	for property: Dictionary in load(SCRIPT_PATH).get_script_property_list():
		if property["type"] == TYPE_FLOAT and not property["name"].begins_with("_"):
			fields.append(property["name"])
	for key: String in HitShake.KEYS:
		if not fields.has(key):
			return "key %s has no field" % key
		if not HitShake.RANGES.has(key):
			return "key %s has no range" % key
	if fields.size() != HitShake.KEYS.size():
		return "fields %s do not match keys %s" % [fields, HitShake.KEYS]
	return ""


func test_bad_values_are_rejected_with_the_field_named() -> String:
	for key: String in HitShake.KEYS:
		var high: Dictionary = _valid_data()
		high[key] = float(HitShake.RANGES[key][1]) + 1.0
		var shake: HitShake = HitShake.parse_json(JSON.stringify(high))
		if shake.error == "" or not key in shake.error:
			return "%s above its range gave error \"%s\"" % [key, shake.error]
		var missing: Dictionary = _valid_data()
		missing.erase(key)
		shake = HitShake.parse_json(JSON.stringify(missing))
		if shake.error == "" or not key in shake.error:
			return "missing %s gave error \"%s\"" % [key, shake.error]
		var wrong_type: Dictionary = _valid_data()
		wrong_type[key] = true
		shake = HitShake.parse_json(JSON.stringify(wrong_type))
		if shake.error == "" or not key in shake.error:
			return "%s as a bool gave error \"%s\"" % [key, shake.error]
	var unknown: Dictionary = _valid_data()
	unknown["shake_amount"] = 1.0
	var rejected: HitShake = HitShake.parse_json(JSON.stringify(unknown))
	if not "shake_amount" in rejected.error:
		return "unknown key gave error \"%s\"" % rejected.error
	if HitShake.parse_json(JSON.stringify(_valid_data())).error != "":
		return "valid data was rejected"
	if HitShake.load_file("res://xr/no_such_file.json").error == "":
		return "missing file was accepted"
	return ""


## ARC-3, CMF-6: the effect may read `SimEvent` and nothing else from the
## simulation, so it has no way to write ship or sim state.
func test_reads_only_sim_events_from_core() -> String:
	var core_names: Array[String] = []
	for file: String in DirAccess.get_files_at(CORE_DIR):
		if not file.ends_with(".gd"):
			continue
		var found: RegExMatch = RegEx.create_from_string("class_name\\s+(\\w+)") \
			.search(FileAccess.get_file_as_string(CORE_DIR.path_join(file)))
		if found != null:
			core_names.append(found.get_string(1))
	if not core_names.has("Sim") or not core_names.has("SimEvent"):
		return "core classes were not read"
	var source: String = FileAccess.get_file_as_string(SCRIPT_PATH)
	for core_name: String in core_names:
		if core_name == "SimEvent":
			continue
		if RegEx.create_from_string("\\b%s\\b" % core_name).search(source) != null:
			return "%s references core class %s" % [SCRIPT_PATH, core_name]
	return ""
