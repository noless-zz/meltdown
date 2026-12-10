extends RefCounted

## `WeaponDefReader` and `RobotDefReader` (#2066): the reading of weapon and
## robot files moved out of `WeaponDef` and `RobotDef` unchanged. The existing
## weapon, robot and loot tests and every pinned hash prove the reading; these
## check what the move could break on its own: the size limit it exists for,
## and that the old entry points still hand back exactly what the readers do.

const WEAPON_FILE: String = "res://core/weapon_def.gd"
const ROBOT_FILE: String = "res://core/robot_def.gd"
const MAX_LINES: int = 260
const WEAPONS_DIRS: Array[String] = ["res://data/weapons", "res://data/robot_weapons"]
const ROBOTS_DIR: String = "res://data/robots"


func _line_count(path: String) -> int:
	var text: String = FileAccess.get_file_as_string(path)
	if text == "":
		return -1
	var lines: int = text.split("\n").size()
	if text.ends_with("\n"):
		lines -= 1
	return lines


func _json_files(dir_path: String) -> Array[String]:
	var found: Array[String] = []
	for file: String in DirAccess.get_files_at(dir_path):
		if file.ends_with(".json"):
			found.append("%s/%s" % [dir_path, file])
	found.sort()
	return found


func test_weapon_def_gd_stays_under_260_lines() -> String:
	var lines: int = _line_count(WEAPON_FILE)
	if lines < 0:
		return "could not read %s" % WEAPON_FILE
	if lines > MAX_LINES:
		return "%s is %d lines, over %d" % [WEAPON_FILE, lines, MAX_LINES]
	return ""


func test_robot_def_gd_stays_under_260_lines() -> String:
	var lines: int = _line_count(ROBOT_FILE)
	if lines < 0:
		return "could not read %s" % ROBOT_FILE
	if lines > MAX_LINES:
		return "%s is %d lines, over %d" % [ROBOT_FILE, lines, MAX_LINES]
	return ""


func test_every_shipped_weapon_parses_the_same_through_either_entry() -> String:
	var count: int = 0
	for dir_path: String in WEAPONS_DIRS:
		for path: String in _json_files(dir_path):
			var text: String = FileAccess.get_file_as_string(path)
			var old: WeaponDef = WeaponDef.parse_json(text)
			var direct: WeaponDef = WeaponDefReader.parse(text)
			if old.error != "":
				return "%s: %s" % [path, old.error]
			if old.values_hash() != direct.values_hash() or old.name != direct.name \
					or old.crafted_only != direct.crafted_only or old.slot_kind != direct.slot_kind:
				return "%s reads differently through WeaponDefReader" % path
			count += 1
	if count == 0:
		return "no weapon files found"
	return ""


func test_every_shipped_robot_parses_the_same_through_either_entry() -> String:
	var paths: Array[String] = _json_files(ROBOTS_DIR)
	if paths.is_empty():
		return "no robot files found in %s" % ROBOTS_DIR
	for path: String in paths:
		var text: String = FileAccess.get_file_as_string(path)
		var old: RobotDef = RobotDef.parse_json(text)
		var direct: RobotDef = RobotDefReader.parse(text)
		if old.error != "":
			return "%s: %s" % [path, old.error]
		if old.values_hash(true) != direct.values_hash(true) or old.display_name != direct.display_name:
			return "%s reads differently through RobotDefReader" % path
	return ""


func test_rejected_files_name_the_same_problem() -> String:
	var weapon: WeaponDef = WeaponDef.parse_json("{\"fire_interval_ticks\": 10}")
	if weapon.error != "missing key \"projectile_speed\"":
		return "weapon error was \"%s\"" % weapon.error
	var robot: RobotDef = RobotDef.parse_json("{\"id\": \"a\", \"movement\": \"fly\"}")
	if robot.error != "missing key \"hull\"":
		return "robot error was \"%s\"" % robot.error
	var moving: RobotDef = RobotDef.parse_json(JSON.stringify({
		"id": "a", "hull": 10, "radius": 1, "max_speed": 1, "acceleration": 1, "turn_rate": 90,
		"movement": "fly", "weapon": "w", "salvage": "s",
	}))
	if moving.error != "key \"movement\" is \"fly\", must be one of hover, chase, strafe":
		return "movement error was \"%s\"" % moving.error
	return ""
