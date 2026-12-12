class_name RobotPlanRead
extends RefCounted

## The reading half of `RobotPlan` (#2146): the keys of `data/gen/robots.json`,
## the fields they fill and the checks on them. A base class of its own so
## `robot_plan.gd` stays under 300 lines as each mine theme brings its own
## robot mix (GEN-4); `RobotPlan` extends it, so every name here still answers
## through `RobotPlan`. The file format is described on `RobotPlan`.

const KEYS: Array[String] = ["types", "min_per_level", "max_per_level", "max_per_module",
		"min_start_distance", "min_reactor_distance", "near_start_distance", "max_near_start"]
## Furthest a distance key may be, metres: far beyond any level.
const MAX_DISTANCE_M: float = 10000.0
## The optional key; see the class comment.
const FIRST_LEVEL_KEY: String = "first_level"

## Robot type ids placed at `depth`, in file order.
var types: Array[String] = []
## Each type's collision radius in millimetres, same order as `types`.
var radii_mm: Array[int] = []
## The run depth `types` is for; 1 for a parsed plan.
var depth: int = 1
## Every type of the file in file order, whatever its first level, with its
## radius and the first depth it is placed at.
var all_types: Array[String] = []
var all_radii_mm: Array[int] = []
var first_levels: Array[int] = []
var min_per_level: int = 0
var max_per_level: int = 0
var max_per_module: int = 1
var min_start_distance_mm: int = 0
var min_reactor_distance_mm: int = 0
var near_start_distance_mm: int = 0
## Most robots allowed within `near_start_distance_mm` of the start.
var max_near_start: int = 0
## Set by `parse_json` when the text was rejected; empty otherwise.
var error: String = ""


func _read(data: Dictionary, robot_texts: Dictionary) -> String:
	var problem: String = LevelDef._check_keys(data, KEYS, [FIRST_LEVEL_KEY])
	if problem == "":
		problem = _read_types(data["types"], robot_texts)
	if problem == "":
		problem = _read_first_levels(data.get(FIRST_LEVEL_KEY, {}))
	var counts: Array[int] = []
	for key: String in ["min_per_level", "max_per_level", "max_per_module"]:
		if problem == "":
			problem = _read_count(data[key], key, 1 if key == "max_per_module" else 0, counts)
	if problem != "":
		return problem
	min_per_level = counts[0]
	max_per_level = counts[1]
	max_per_module = counts[2]
	if max_per_level < min_per_level:
		return "max_per_level must not be below min_per_level"
	var distances: Array[int] = []
	for key: String in ["min_start_distance", "min_reactor_distance", "near_start_distance"]:
		problem = _read_distance(data[key], key, distances)
		if problem != "":
			return problem
	min_start_distance_mm = distances[0]
	min_reactor_distance_mm = distances[1]
	near_start_distance_mm = distances[2]
	problem = _read_count(data["max_near_start"], "max_near_start", 0, counts)
	if problem != "":
		return problem
	max_near_start = counts[3]
	return ""


func _read_types(value: Variant, robot_texts: Dictionary) -> String:
	if typeof(value) != TYPE_ARRAY or (value as Array).is_empty():
		return "types must be a non-empty list of robot ids"
	for entry: Variant in value:
		if typeof(entry) != TYPE_STRING:
			return "types must be a non-empty list of robot ids"
		var id: String = entry
		if all_types.has(id):
			return "types: \"%s\" is listed twice" % id
		if not robot_texts.has(id):
			return "types: unknown robot \"%s\"" % id
		var def: RobotDef = RobotDef.parse_json(robot_texts[id])
		if def.error != "":
			return "types: robot \"%s\": %s" % [id, def.error]
		if def.id != id:
			return "types: robot \"%s\": its file says id \"%s\"" % [id, def.id]
		all_types.append(id)
		all_radii_mm.append(roundi(def.radius * RobotSpawn.SCALE))
		first_levels.append(1)
	return ""


func _read_first_levels(value: Variant) -> String:
	if typeof(value) != TYPE_DICTIONARY:
		return "%s must be an object of robot id to first level" % FIRST_LEVEL_KEY
	var levels: Dictionary = value
	for key: Variant in levels:
		var index: int = all_types.find(str(key)) if typeof(key) == TYPE_STRING else -1
		if index < 0:
			return "%s: \"%s\" is not in types" % [FIRST_LEVEL_KEY, str(key)]
		var level: Variant = levels[key]
		if typeof(level) != TYPE_FLOAT and typeof(level) != TYPE_INT \
				or float(level) != floorf(float(level)) \
				or float(level) < 1.0 or float(level) > float(RunPlan.MOST_LEVELS):
			return "%s: \"%s\" must be a whole number from 1 to %d" % [FIRST_LEVEL_KEY,
					str(key), RunPlan.MOST_LEVELS]
		first_levels[index] = int(level)
	if not first_levels.has(1):
		return "%s: at least one type must be placed from level 1" % FIRST_LEVEL_KEY
	return ""


static func _read_count(value: Variant, key: String, least: int, into: Array[int]) -> String:
	# JSON numbers arrive as floats; a whole number is all that is accepted.
	if typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_INT \
			or not is_finite(float(value)) or float(value) != floorf(float(value)) \
			or float(value) < float(least) or float(value) > 1000.0:
		return "%s must be a whole number from %d to 1000" % [key, least]
	into.append(int(value))
	return ""


static func _read_distance(value: Variant, key: String, into: Array[int]) -> String:
	if typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_INT \
			or not is_finite(float(value)) or float(value) < 0.0 or float(value) > MAX_DISTANCE_M:
		return "%s must be a number of metres from 0 to %s" % [key, MAX_DISTANCE_M]
	into.append(roundi(float(value) * RobotSpawn.SCALE))
	return ""
