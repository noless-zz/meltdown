class_name RobotDef
extends RefCounted

## One robot type, read from a text data file so that robots are data, not code
## branches (ARC-4, CMB-3). Parsed like `WeaponDef`: the caller reads the file
## and hands its text to `parse_json`, because core never opens files.
##
## Each field below is one key of the data file, with the same name and unit.

## Name of the type; matches the data file's name without `.json`. Lower case
## letters, digits and underscores, 1..64 characters, so it is also a safe path.
var id: String = ""
## Hull at spawn, hull points, 1..10000. Same unit as the ship's `max_hull`.
var hull: float = 20.0
## Collision radius, metres, 0.1..10. Same unit as the ship's `radius`.
var radius: float = 1.0
## Top speed, metres per second, 0..200. Zero is allowed for a fixed turret.
var max_speed: float = 8.0
## Acceleration towards `max_speed`, metres per second squared, 0..1000.
var acceleration: float = 16.0
## Fastest turn, degrees per second, 1..1440. Degrees keep the data readable;
## the simulation converts once when it reads the definition.
var turn_rate: float = 90.0
## Named movement behaviour, one of `MOVEMENTS`. The simulation maps each name
## to a behaviour, so a new type needs no new code unless it needs a new name.
var movement: String = "hover"
## Id of the weapon it fires: a file `<weapon>.json` in `ROBOT_WEAPONS_DIR`.
## Robot weapons are their own files, so tuning a robot's fire never changes
## the ship's guns, and they are not parts a ship can slot (#612).
var weapon: String = ""
## Id of the weapon or part it drops when destroyed (SLV-1): a file in
## `WEAPONS_DIR`, the ship's part catalogue. With a table, its first line.
var salvage: String = ""
## The `salvage` key's table when it gives one (#1729); see `SalvageDrop`.
var salvage_table: Array[SalvageDrop] = []

## Optional movement tuning. A file may leave any of these out and gets the
## default, so the shipped robots keep today's behaviour (CMB-3, #242). The
## defaults match the constants `RobotState` used before these keys existed.

## Chase stand-off as a multiple of the robot's own radius, 1..50: a chaser
## stops this many radii, plus the ship's radius, from the ship's centre.
var standoff_radii: float = 4.0
## Near edge of the band a strafer holds from its target's centre, metres,
## 0..500. Must not exceed `strafe_max_distance`.
var strafe_min_distance: float = 10.0
## Far edge of the strafe band, metres, 0..500.
var strafe_max_distance: float = 20.0
## How hard a strafer pulls back to the middle of its band, metres per second
## of radial speed per metre off the middle, 0..10.
var strafe_radial_gain: float = 0.5
## Distance from a ship's centre that wakes the robot, metres, read in whole
## millimetres, above zero. Until then it neither moves nor fires, so a level can
## place robots that wait for the ship to come to them (#301). Zero means the
## file has no such key: the robot is awake from the first tick, as before.
var wake_range: float = 0.0
## Seconds without a clear line to its target after which the robot drops it
## (#615): when it next sees the ship it has to aim again, so its next shot
## waits one full fire interval. 0.1..60; 2 s by default.
var lose_target_seconds: float = LOSE_TARGET_DEFAULT_SECONDS
## Components it may drop when destroyed (CRF-1), from the optional key
## `components`; see `ComponentDrop`. No key means no components.
var components: Array[ComponentDrop] = []
## Shown name of the type (#1413, #1317), from the key `name`. Optional when
## parsing, as a replay's robot line carries none; `check_name` refuses a data
## file without one. Never hashed: renaming a robot changes no replay.
var display_name: String = ""

## Default of `lose_target_seconds`, for files that leave the key out.
const LOSE_TARGET_DEFAULT_SECONDS: float = 2.0

## Movement behaviours the simulation knows:
## hover: hold position near its spawn, turning to face the target.
## chase: close in on the target.
## strafe: keep its distance and circle the target sideways.
const MOVEMENTS: Array[String] = ["hover", "chase", "strafe"]

## Folders of the ship's weapon files (for `salvage`) and the robots' own (for `weapon`).
const WEAPONS_DIR: String = "res://data/weapons"
const ROBOT_WEAPONS_DIR: String = "res://data/robot_weapons"

## Every key of the data file, in the order the file lists them.
const KEYS: Array[String] = [
	"id", "hull", "radius", "max_speed", "acceleration", "turn_rate",
	"movement", "weapon", "salvage",
]

## Keys a file may leave out; each falls back to its field's default above.
const OPTIONAL_KEYS: Array[String] = [
	"standoff_radii", "strafe_min_distance", "strafe_max_distance", "strafe_radial_gain",
	"wake_range", "lose_target_seconds",
]

## Optional key holding the component drop table, read by `ComponentDrop`.
const COMPONENTS_KEY: String = "components"
const NAME_KEY: String = "name"
const NAME_MAX_LENGTH: int = 24

## Keys whose value is an id string rather than a number (`salvage` may be a table).
const ID_KEYS: Array[String] = ["id", "weapon", "salvage"]

## Allowed range of each number key, inclusive: [minimum, maximum]. Keep these
## in step with the ranges written on the fields above.
const RANGES: Dictionary = {
	"hull": [1.0, 10000.0],
	"radius": [0.1, 10.0],
	"max_speed": [0.0, 200.0],
	"acceleration": [0.0, 1000.0],
	"turn_rate": [1.0, 1440.0],
	"standoff_radii": [1.0, 50.0],
	"strafe_min_distance": [0.0, 500.0],
	"strafe_max_distance": [0.0, 500.0],
	"strafe_radial_gain": [0.0, 10.0],
	# One millimetre is the smallest wake range above zero.
	"wake_range": [0.001, 10000.0],
	"lose_target_seconds": [0.1, 60.0],
}

## Millimetres per metre, for keys read in whole millimetres.
const MM_PER_M: float = 1000.0

const ID_MAX_LENGTH: int = 64

## Set by `parse_json` when the text was rejected; empty otherwise.
var error: String = ""


## Parses the text of a robot data file: one JSON object holding every key in
## `KEYS`, any of `OPTIONAL_KEYS`, and nothing else. A missing required key is
## an error rather than a silent default, so a typo cannot leave a robot
## untuned; an unknown key is an error too, so a misspelt optional key is
## caught instead of quietly falling back to its default. On failure the returned
## robot has `error` set, naming the field, and default values.
##
## Given `kinds`, every id in the component drop table must be one of them.
## Without it the table's ids are only checked for form; call
## `check_components` before the drops are used.
static func parse_json(text: String, kinds: ComponentList = null) -> RobotDef:
	var json: JSON = JSON.new()
	if json.parse(text) != OK:
		return _failed("invalid JSON at line %d: %s" % [json.get_error_line(), json.get_error_message()])
	if typeof(json.data) != TYPE_DICTIONARY:
		return _failed("top level must be a JSON object")
	var data: Dictionary = json.data
	for key: Variant in data:
		if typeof(key) != TYPE_STRING or not (KEYS.has(key) or OPTIONAL_KEYS.has(key) or key in [COMPONENTS_KEY, NAME_KEY]):
			return _failed("unknown key \"%s\"" % str(key))
	var robot: RobotDef = RobotDef.new()
	for key: String in KEYS:
		if not data.has(key):
			return _failed("missing key \"%s\"" % key)
		var value: Variant = data[key]
		var message: String = ""
		if key == "movement":
			message = _check_movement(value)
		elif key == "salvage":
			message = SalvageDrop.parse_key(value, robot.salvage_table)
			value = SalvageDrop.main_id(value, robot.salvage_table)
		elif ID_KEYS.has(key):
			message = _check_id(key, value)
		else:
			message = _check_number(key, value)
		if message != "":
			return _failed(message)
		if typeof(value) == TYPE_STRING:
			robot.set(key, value)
		else:
			robot.set(key, float(value))
	for key: String in OPTIONAL_KEYS:
		if not data.has(key):
			continue
		var message: String = _check_number(key, data[key])
		if message != "":
			return _failed(message)
		robot.set(key, float(data[key]))
	# Whole millimetres, as spawn positions are, so every reader compares the
	# same distance however the file wrote it.
	robot.wake_range = roundf(robot.wake_range * MM_PER_M) / MM_PER_M
	if robot.strafe_min_distance > robot.strafe_max_distance:
		return _failed("key \"strafe_min_distance\" is %s, must not exceed \"strafe_max_distance\" %s" % [robot.strafe_min_distance, robot.strafe_max_distance])
	if data.has(NAME_KEY):
		var shown: Variant = data[NAME_KEY]
		if typeof(shown) != TYPE_STRING or str(shown).strip_edges() == "" or str(shown).length() > NAME_MAX_LENGTH:
			return _failed("key \"%s\" must be a string of 1 to %d characters" % [NAME_KEY, NAME_MAX_LENGTH])
		robot.display_name = str(shown).strip_edges()
	if data.has(COMPONENTS_KEY):
		var problem: Array[String] = []
		robot.components = ComponentDrop.parse_table(data[COMPONENTS_KEY], problem)
		if not problem.is_empty():
			return _failed(problem[0])
	if kinds != null:
		var unknown: String = robot.check_components(kinds)
		if unknown != "":
			return _failed(unknown)
	return robot


## Returns "" when every kind in the drop table is in `kinds`, or the first
## unknown one, so a misspelt id cannot drop nothing silently.
func check_components(kinds: ComponentList) -> String:
	for index: int in components.size():
		var drop: ComponentDrop = components[index]
		if not kinds.has_kind(drop.id):
			return "key \"components\", entry %d: unknown component \"%s\"" % [index + 1, drop.id]
	return ""


## Returns "" when the file gave the type a shown name, or the problem: a data
## file must name its robot (#1413), a replay's robot line need not.
func check_name() -> String:
	return "missing key \"%s\"" % NAME_KEY if display_name == "" else ""


## Reads a wake range given outside a robot file, such as on one spawn in a
## level file, with the same check and rounding as the file's key. Returns ""
## and sets `wake_range`, or returns the problem and changes nothing.
func set_wake_range(value: Variant) -> String:
	var message: String = _check_number("wake_range", value)
	if message != "":
		return message
	wake_range = roundf(float(value) * MM_PER_M) / MM_PER_M
	return ""


## Path of the weapon data file this robot fires, for `WeaponDef.parse_json`.
func weapon_path() -> String:
	return "%s/%s.json" % [ROBOT_WEAPONS_DIR, weapon]


## True when the data gives a wake range, so the robot starts idle.
func has_wake_range() -> bool:
	return wake_range > 0.0


## Ticks without a clear line after which the robot drops its target.
func lose_target_ticks() -> int:
	return int(roundf(lose_target_seconds * float(ShipState.TICK_RATE)))


## Hash of the values, so a replay can record which robot data it ran with.
## The wake range, a target-drop time other than the default and a salvage
## table join only when set, so robots without them keep their hashes. The drop
## table joins only with `with_components`, which the simulation asks for only
## once it drops components (`ComponentPickup`), so adding tables to the
## shipped robots changes no replay or suite hash.
func values_hash(with_components: bool = false) -> int:
	var values: Array = [id, hull, radius, max_speed, acceleration, turn_rate, movement, weapon,
		salvage, standoff_radii, strafe_min_distance, strafe_max_distance, strafe_radial_gain]
	values.append_array(SalvageDrop.hash_values(salvage_table))
	if has_wake_range():
		values.append_array(["wake_range", wake_range])
	if lose_target_seconds != LOSE_TARGET_DEFAULT_SECONDS:
		values.append_array(["lose_target_seconds", lose_target_seconds])
	if with_components:
		values.append("components")
		for drop: ComponentDrop in components:
			values.append_array([drop.id, drop.chance, drop.count_min, drop.count_max])
	return hash(values)


static func _check_number(key: String, value: Variant) -> String:
	# JSON numbers arrive as floats. A bool must not pass as 0 or 1.
	if typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_INT:
		return "key \"%s\" must be a number" % key
	var number: float = float(value)
	var low: float = RANGES[key][0]
	var high: float = RANGES[key][1]
	if number < low:
		return "key \"%s\" is %s, must be at least %s" % [key, number, low]
	if number > high:
		return "key \"%s\" is %s, must be at most %s" % [key, number, high]
	return ""


static func _check_id(key: String, value: Variant) -> String:
	if typeof(value) != TYPE_STRING:
		return "key \"%s\" must be a string" % key
	var text: String = value
	if text.is_empty() or text.length() > ID_MAX_LENGTH:
		return "key \"%s\" must be 1 to %d characters" % [key, ID_MAX_LENGTH]
	for i: int in text.length():
		var c: int = text.unicode_at(i)
		var ok: bool = (c >= 97 and c <= 122) or (c >= 48 and c <= 57) or c == 95
		if not ok:
			return "key \"%s\" is \"%s\", must use only a-z, 0-9 and _" % [key, text]
	return ""


static func _check_movement(value: Variant) -> String:
	if typeof(value) != TYPE_STRING:
		return "key \"movement\" must be a string"
	if not MOVEMENTS.has(value):
		return "key \"movement\" is \"%s\", must be one of %s" % [value, ", ".join(PackedStringArray(MOVEMENTS))]
	return ""


static func _failed(message: String) -> RobotDef:
	var robot: RobotDef = RobotDef.new()
	robot.error = message
	return robot
