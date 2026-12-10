class_name RobotDefReader
extends RefCounted

## Reads the text of a robot data file into a `RobotDef` (#2066). Split out of
## `RobotDef` so that the definition holds the fields, keys and ranges that new
## robots (M7) and random loot (M4b) will grow, while the checks that read them
## stay in one place. Moved unchanged: `RobotDef.parse_json` hands its text
## here, so every caller and every error message is the same as before.


## Parses the text of a robot data file; see `RobotDef.parse_json`.
static func parse(text: String, kinds: ComponentList = null) -> RobotDef:
	var json: JSON = JSON.new()
	if json.parse(text) != OK:
		return _failed("invalid JSON at line %d: %s" % [json.get_error_line(), json.get_error_message()])
	if typeof(json.data) != TYPE_DICTIONARY:
		return _failed("top level must be a JSON object")
	var data: Dictionary = json.data
	for key: Variant in data:
		if typeof(key) != TYPE_STRING or not (RobotDef.KEYS.has(key) or RobotDef.OPTIONAL_KEYS.has(key) or key in [RobotDef.COMPONENTS_KEY, RobotDef.NAME_KEY]):
			return _failed("unknown key \"%s\"" % str(key))
	var robot: RobotDef = RobotDef.new()
	for key: String in RobotDef.KEYS:
		if not data.has(key):
			return _failed("missing key \"%s\"" % key)
		var value: Variant = data[key]
		var message: String = ""
		if key == "movement":
			message = _check_movement(value)
		elif key == "salvage":
			message = SalvageDrop.parse_key(value, robot.salvage_table)
			value = SalvageDrop.main_id(value, robot.salvage_table)
		elif RobotDef.ID_KEYS.has(key):
			message = RobotDef._check_id(key, value)
		else:
			message = RobotDef._check_number(key, value)
		if message != "":
			return _failed(message)
		if typeof(value) == TYPE_STRING:
			robot.set(key, value)
		else:
			robot.set(key, float(value))
	for key: String in RobotDef.OPTIONAL_KEYS:
		if not data.has(key):
			continue
		var message: String = RobotDef._check_number(key, data[key])
		if message != "":
			return _failed(message)
		robot.set(key, float(data[key]))
	# Whole millimetres, as spawn positions are, so every reader compares the
	# same distance however the file wrote it.
	robot.wake_range = roundf(robot.wake_range * RobotDef.MM_PER_M) / RobotDef.MM_PER_M
	if robot.strafe_min_distance > robot.strafe_max_distance:
		return _failed("key \"strafe_min_distance\" is %s, must not exceed \"strafe_max_distance\" %s" % [robot.strafe_min_distance, robot.strafe_max_distance])
	if data.has(RobotDef.NAME_KEY):
		var shown: Variant = data[RobotDef.NAME_KEY]
		if typeof(shown) != TYPE_STRING or str(shown).strip_edges() == "" or str(shown).length() > RobotDef.NAME_MAX_LENGTH:
			return _failed("key \"%s\" must be a string of 1 to %d characters" % [RobotDef.NAME_KEY, RobotDef.NAME_MAX_LENGTH])
		robot.display_name = str(shown).strip_edges()
	if data.has(RobotDef.COMPONENTS_KEY):
		var problem: Array[String] = []
		robot.components = ComponentDrop.parse_table(data[RobotDef.COMPONENTS_KEY], problem)
		if not problem.is_empty():
			return _failed(problem[0])
	if kinds != null:
		var unknown: String = robot.check_components(kinds)
		if unknown != "":
			return _failed(unknown)
	return robot


static func _check_movement(value: Variant) -> String:
	if typeof(value) != TYPE_STRING:
		return "key \"movement\" must be a string"
	if not RobotDef.MOVEMENTS.has(value):
		return "key \"movement\" is \"%s\", must be one of %s" % [value, ", ".join(PackedStringArray(RobotDef.MOVEMENTS))]
	return ""


static func _failed(message: String) -> RobotDef:
	var robot: RobotDef = RobotDef.new()
	robot.error = message
	return robot
