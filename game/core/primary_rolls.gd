class_name PrimaryRolls
extends RefCounted

## The table dropped primary weapons roll their modifiers from (#1918, SLV-1,
## ARC-4), parsed from `data/loot/primary_rolls.json`. Core opens no files: the
## caller reads the file and hands its text to `parse_json` (ARC-1).
##
##     {
##       "modifier_counts": [4, 3, 2, 1],
##       "modifiers": [
##         {"key": "damage", "tag": "Heavy", "low": 1.1, "high": 1.4, "weight": 3},
##         ...
##       ]
##     }
##
## `modifier_counts` weighs how many modifiers a drop gets: entry n is the
## whole-number weight of n modifiers, 0 to 3. Each modifier changes one number
## of the weapon by an amount drawn evenly from `low`..`high`: a factor for the
## `FACTOR_KEYS`, metres added for the `ADD_KEYS`. Modifiers are drawn by
## `weight`, at most one per weapon number. Secondaries, components and the
## starting loadout never roll; that is decided where drops are made
## (`RobotTick`), not here.
##
## The draw uses the run seed salted with the drop's serial, so the same seed
## and inputs give the same rolls on every device (ARC-2). On a run level the
## sim's run seed is that level's drop stream (`RunPlan.drop_seed`), so the
## level is in it too.

## Numbers a modifier multiplies, and the factors a file may give them.
const FACTOR_KEYS: Array[String] = ["fire_interval_ticks", "damage", "projectile_speed", "energy_cost"]
const FACTOR_RANGE: Array[float] = [0.25, 4.0]
## Numbers a modifier adds to, and the metres a file may add.
const ADD_KEYS: Array[String] = ["shot_radius"]
const ADD_RANGE: Array[float] = [0.0, 1.0]
const KEYS: Array[String] = ["modifier_counts", "modifiers"]
const MODIFIER_KEYS: Array[String] = ["key", "tag", "low", "high", "weight"]
## Entries of `modifier_counts`: the weights of 0, 1, 2 and 3 modifiers.
const COUNTS: int = 4
const WEIGHT_MAX: int = 1000
const MODIFIERS_MAX: int = 16
const TAG_MAX: int = 12
## Evenly spaced amounts a modifier may draw between `low` and `high`, ends
## included: whole steps keep every device's draw exact.
const STEPS: int = 20
## Mixed into every draw's seed so this stream never repeats another stream
## drawn from the same run seed.
const STREAM_SALT: String = "primary rolls"

var modifier_counts: Array[int] = []
## One Dictionary per modifier, with every key of `MODIFIER_KEYS`.
var modifiers: Array[Dictionary] = []
## Set by `parse_json` when the text was rejected; empty otherwise.
var error: String = ""


## Parses the table's text. On failure the returned table has `error` set,
## naming the key and entry, and nothing to roll.
static func parse_json(text: String) -> PrimaryRolls:
	var json: JSON = JSON.new()
	if json.parse(text) != OK:
		return _failed("invalid JSON at line %d: %s" % [json.get_error_line(), json.get_error_message()])
	if typeof(json.data) != TYPE_DICTIONARY:
		return _failed("top level must be a JSON object")
	var data: Dictionary = json.data
	for key: Variant in data:
		if typeof(key) != TYPE_STRING or not KEYS.has(key):
			return _failed("unknown key \"%s\"" % str(key))
	for key: String in KEYS:
		if not data.has(key):
			return _failed("missing key \"%s\"" % key)
	var table: PrimaryRolls = PrimaryRolls.new()
	var problem: String = table._read_counts(data["modifier_counts"])
	if problem == "":
		problem = table._read_modifiers(data["modifiers"])
	return _failed(problem) if problem != "" else table


## The roll of the primary drop with spawn number `serial` in a run with
## `run_seed`, or null when it draws no modifiers.
func roll(run_seed: int, serial: int) -> WeaponRoll:
	if error != "" or modifiers.is_empty():
		return null
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash([run_seed, STREAM_SALT, serial])
	var weights: Array[int] = []
	weights.assign(modifier_counts)
	var count: int = _pick(rng, weights)
	if count <= 0:
		return null
	var pool: Array[Dictionary] = modifiers.duplicate()
	var drawn: WeaponRoll = WeaponRoll.new()
	var tags: PackedStringArray = PackedStringArray()
	while drawn.size() < count and not pool.is_empty():
		var pool_weights: Array[int] = []
		for entry: Dictionary in pool:
			pool_weights.append(int(entry["weight"]))
		var entry: Dictionary = pool[_pick(rng, pool_weights)]
		var low: float = entry["low"]
		var high: float = entry["high"]
		drawn.keys.append(entry["key"])
		drawn.amounts.append(low + (high - low) * float(rng.randi_range(0, STEPS)) / float(STEPS))
		tags.append(entry["tag"])
		var rest: Array[Dictionary] = []
		rest.assign(pool.filter(func(other: Dictionary) -> bool: return other["key"] != entry["key"]))
		pool = rest
	drawn.tag = " ".join(tags)
	return drawn


## The table as one line of JSON, for a replay's rolls line.
func to_json() -> String:
	return JSON.stringify({"modifier_counts": modifier_counts, "modifiers": modifiers}, "", true, true)


## The index drawn from `weights` by weight; every weight is 0 or more and
## their sum above 0.
static func _pick(rng: RandomNumberGenerator, weights: Array[int]) -> int:
	var total: int = 0
	for weight: int in weights:
		total += weight
	var draw: int = rng.randi_range(1, total)
	for index: int in weights.size():
		draw -= weights[index]
		if draw <= 0:
			return index
	return weights.size() - 1


func _read_counts(value: Variant) -> String:
	if typeof(value) != TYPE_ARRAY or (value as Array).size() != COUNTS:
		return "key \"modifier_counts\" must be a list of %d whole-number weights" % COUNTS
	var total: int = 0
	for number: Variant in value:
		var problem: String = _whole(number, 0, "modifier_counts")
		if problem != "":
			return problem
		modifier_counts.append(int(number))
		total += int(number)
	if total <= 0:
		return "key \"modifier_counts\" must have a weight above 0"
	return ""


func _read_modifiers(value: Variant) -> String:
	if typeof(value) != TYPE_ARRAY or (value as Array).is_empty() or (value as Array).size() > MODIFIERS_MAX:
		return "key \"modifiers\" must be a list of 1 to %d entries" % MODIFIERS_MAX
	var entries: Array = value
	for index: int in entries.size():
		var problem: String = _read_modifier(entries[index])
		if problem != "":
			return "key \"modifiers\", entry %d: %s" % [index + 1, problem]
	return ""


func _read_modifier(value: Variant) -> String:
	if typeof(value) != TYPE_DICTIONARY:
		return "must be a JSON object"
	var data: Dictionary = value
	for key: Variant in data:
		if typeof(key) != TYPE_STRING or not MODIFIER_KEYS.has(key):
			return "unknown key \"%s\"" % str(key)
	for key: String in MODIFIER_KEYS:
		if not data.has(key):
			return "missing key \"%s\"" % key
	var number_key: Variant = data["key"]
	if typeof(number_key) != TYPE_STRING or not (FACTOR_KEYS.has(number_key) or ADD_KEYS.has(number_key)):
		return "key \"key\" is %s, not a weapon number a roll may change (%s)" % [
			JSON.stringify(number_key), FACTOR_KEYS + ADD_KEYS]
	var tag: Variant = data["tag"]
	if typeof(tag) != TYPE_STRING or String(tag).strip_edges().is_empty() or String(tag).length() > TAG_MAX:
		return "key \"tag\" must be text of 1 to %d characters" % TAG_MAX
	var allowed: Array[float] = ADD_RANGE if ADD_KEYS.has(number_key) else FACTOR_RANGE
	for key: String in ["low", "high"]:
		if typeof(data[key]) != TYPE_FLOAT and typeof(data[key]) != TYPE_INT:
			return "key \"%s\" must be a number" % key
		if float(data[key]) < allowed[0] or float(data[key]) > allowed[1]:
			return "key \"%s\" is %s, outside %s..%s allowed for \"%s\"" % [key, float(data[key]),
				allowed[0], allowed[1], number_key]
	if float(data["low"]) > float(data["high"]):
		return "key \"low\" is above key \"high\""
	var weight_problem: String = _whole(data["weight"], 1, "weight")
	if weight_problem != "":
		return weight_problem
	modifiers.append({"key": number_key, "tag": String(tag).strip_edges(), "low": float(data["low"]),
		"high": float(data["high"]), "weight": int(data["weight"])})
	return ""


static func _whole(value: Variant, low: int, key: String) -> String:
	if typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_INT:
		return "key \"%s\" must hold whole numbers" % key
	var number: float = float(value)
	if number != floorf(number) or number < low or number > WEIGHT_MAX:
		return "key \"%s\" has %s, must be a whole number %d to %d" % [key, number, low, WEIGHT_MAX]
	return ""


static func _failed(message: String) -> PrimaryRolls:
	var table: PrimaryRolls = PrimaryRolls.new()
	table.error = message
	return table
