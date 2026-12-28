class_name CoopScaling
extends RefCounted

## How robots scale with the number of ships in a level (COOP-1, ARC-4), read
## from `data/run/coop.json`:
##
##     {"robot_count": [1.0, 1.25, 1.5, 1.75], "robot_health": [1.0, 1.15, 1.3, 1.45]}
##
## Entry `i` of each list is the factor for `i + 1` ships, so each list has
## `MAX_SHIPS` entries. One ship must be 1.0 in both, which keeps every
## single-player level exactly as it was. The caller hands over the file's text,
## because core never opens files.
##
## The count factor multiplies the shaft's `risk.robot_count` into one robot
## scale, which `RobotPlan.scaled` turns into a count range with its own
## rounding (`roundi` of each end). As long as the count factors do not fall
## from one ship to the next, one more ship never means fewer robots on the same
## level (#3159, `RobotPlan.count_for`). The health factor multiplies each robot
## type's hull, rounded to a whole hull point with `roundf`, so the same factor
## gives the same robots on every machine (ARC-2). Robots are scaled by copying
## their `RobotDef`, so a replay, which writes each robot's values, starts with
## the same scaled robots without knowing about this file.

## Most ships a level holds (MP-1).
const MAX_SHIPS: int = 4
const KEYS: Array[String] = ["robot_count", "robot_health"]
## Largest factor the file may give; the shaft's own scale cap is far above
## anything this times a shaft risk reaches.
const MAX_FACTOR: float = 4.0
## Hull range a `RobotDef` accepts; a scaled hull stays inside it.
const MIN_HULL: float = 1.0
const MAX_HULL: float = 10000.0

## Count factor by ship count minus one.
var count_factors: Array[float] = [1.0, 1.0, 1.0, 1.0]
## Health factor by ship count minus one.
var health_factors: Array[float] = [1.0, 1.0, 1.0, 1.0]
## Set by `parse_json` when the text was rejected; empty otherwise. A rejected
## file leaves every factor at 1.0.
var error: String = ""


static func parse_json(text: String) -> CoopScaling:
	var scaling: CoopScaling = CoopScaling.new()
	var json: JSON = JSON.new()
	if json.parse(text) != OK:
		scaling.error = "invalid JSON at line %d: %s" % [json.get_error_line(), json.get_error_message()]
		return scaling
	if typeof(json.data) != TYPE_DICTIONARY:
		scaling.error = "top level must be a JSON object"
		return scaling
	scaling.error = scaling._read(json.data)
	if scaling.error != "":
		scaling.count_factors = [1.0, 1.0, 1.0, 1.0]
		scaling.health_factors = [1.0, 1.0, 1.0, 1.0]
	return scaling


## The robot count factor for `ship_count` ships, clamped to 1..`MAX_SHIPS`.
func count_factor(ship_count: int) -> float:
	return count_factors[_index(ship_count)]


## The robot health factor for `ship_count` ships, clamped to 1..`MAX_SHIPS`.
func health_factor(ship_count: int) -> float:
	return health_factors[_index(ship_count)]


## The robot scale a level for `ship_count` ships is generated with: the
## shaft's `risk.robot_count` times the count factor. One ship gives the
## shaft's scale itself, unchanged.
func robot_scale(ship_count: int, shaft_scale: float = 1.0) -> float:
	var factor: float = count_factor(ship_count)
	return shaft_scale if factor == 1.0 else shaft_scale * factor


## `hull` scaled for `ship_count` ships, rounded to a whole hull point and kept
## inside the range a robot file accepts. A factor of 1.0 returns `hull` as is.
func scaled_hull(hull: float, ship_count: int) -> float:
	var factor: float = health_factor(ship_count)
	if factor == 1.0:
		return hull
	return clampf(roundf(hull * factor), MIN_HULL, MAX_HULL)


## `spawns` with every robot's hull scaled for `ship_count` ships. Spawns of
## one type share one scaled copy of their `RobotDef`, as they share the read
## one. A factor of 1.0 returns `spawns` itself, so a single-ship level spawns
## exactly the robots it always did. Unresolved spawns are kept as they are.
func scaled_spawns(spawns: Array[RobotSpawn], ship_count: int) -> Array[RobotSpawn]:
	if health_factor(ship_count) == 1.0:
		return spawns
	var copies: Dictionary[RobotDef, RobotDef] = {}
	var scaled: Array[RobotSpawn] = []
	for spawn: RobotSpawn in spawns:
		if spawn.def == null:
			scaled.append(spawn)
			continue
		if not copies.has(spawn.def):
			copies[spawn.def] = _scaled_def(spawn.def, ship_count)
		var copy: RobotSpawn = RobotSpawn.new(copies[spawn.def], spawn.position_mm,
				spawn.facing_mm, spawn.weapon)
		copy.id = spawn.id
		scaled.append(copy)
	return scaled


## A copy of `def` whose hull is scaled. Lists and tables are shared, not
## copied: a read `RobotDef` is never changed after it is read.
func _scaled_def(def: RobotDef, ship_count: int) -> RobotDef:
	var copy: RobotDef = RobotDef.new()
	for property: Dictionary in def.get_property_list():
		if int(property["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var name: String = property["name"]
			copy.set(name, def.get(name))
	copy.hull = scaled_hull(def.hull, ship_count)
	return copy


func _index(ship_count: int) -> int:
	return clampi(ship_count, 1, MAX_SHIPS) - 1


func _read(data: Dictionary) -> String:
	for key: Variant in data:
		if not KEYS.has(key):
			return "unknown key \"%s\"" % str(key)
	var lists: Array[Array] = []
	for key: String in KEYS:
		var problem: String = _check_list(key, data.get(key))
		if problem != "":
			return problem
		lists.append(data[key])
	count_factors = _floats(lists[0])
	health_factors = _floats(lists[1])
	return ""


static func _check_list(key: String, value: Variant) -> String:
	if typeof(value) != TYPE_ARRAY or (value as Array).size() != MAX_SHIPS:
		return "key \"%s\" must be a list of %d numbers, one per ship count" % [key, MAX_SHIPS]
	var list: Array = value
	for index: int in list.size():
		var number: Variant = list[index]
		if typeof(number) != TYPE_FLOAT and typeof(number) != TYPE_INT:
			return "key \"%s\" entry %d must be a number" % [key, index + 1]
		var factor: float = float(number)
		if not is_finite(factor) or factor < 1.0 or factor > MAX_FACTOR:
			return "key \"%s\" entry %d must be from 1 to %s" % [key, index + 1, MAX_FACTOR]
	if float(list[0]) != 1.0:
		return "key \"%s\" must be 1.0 for one ship, so single-player levels do not change" % key
	return ""


static func _floats(list: Array) -> Array[float]:
	var found: Array[float] = []
	for number: Variant in list:
		found.append(float(number))
	return found
