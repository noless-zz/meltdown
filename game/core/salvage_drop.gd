class_name SalvageDrop
extends RefCounted

## One line of a robot's salvage table (SLV-1, ARC-4, #1729): the part `id`
## and its whole-number `weight`. Kept out of `RobotDef` so that file stays
## small.
##
## A robot file's `salvage` key is either one part id, which the robot always
## drops, as before, or a table of lines, of which the robot drops exactly one:
##
##     "salvage": [{"id": "wisp_seeker", "weight": 3}, {"id": "needle_gun", "weight": 1}]
##
## Each line drops with the chance `weight / sum of weights`. The first line is
## the robot's main part, `RobotDef.salvage`, which anything naming one part per
## robot keeps showing. Which line drops is drawn from the robot's own stream,
## the run seed salted with its spawn number, as component drops are, so the
## order robots die in never changes what one robot leaves (ARC-2).

## Part id: a weapon file in `RobotDef.WEAPONS_DIR`.
var id: String = ""
## Whole number, 1..`WEIGHT_MAX`.
var weight: int = 1

const KEYS: Array[String] = ["id", "weight"]
const WEIGHT_MAX: int = 1000
const LINES_MAX: int = 8
## Mixed into every draw's seed so this stream never repeats another stream
## drawn from the same run seed.
const STREAM_SALT: String = "salvage drops"


## Reads the value of a `salvage` key into `table`: nothing for a single id,
## the lines for a table. Returns "" or the problem, naming the key and entry.
static func parse_key(value: Variant, table: Array[SalvageDrop]) -> String:
	table.clear()
	if typeof(value) != TYPE_ARRAY:
		return RobotDef._check_id("salvage", value)
	var entries: Array = value
	if entries.is_empty() or entries.size() > LINES_MAX:
		return "key \"salvage\" must be a part id or a list of 1 to %d entries" % LINES_MAX
	var seen: Dictionary[String, bool] = {}
	for index: int in entries.size():
		var line: SalvageDrop = SalvageDrop.new()
		var message: String = line._read(entries[index])
		if message == "" and seen.has(line.id):
			message = "\"%s\" is listed twice" % line.id
		if message != "":
			table.clear()
			return "key \"salvage\", entry %d: %s" % [index + 1, message]
		seen[line.id] = true
		table.append(line)
	return ""


## The part id a `salvage` value names first: the id itself, or the table's
## first line. Call after `parse_key` accepted the value.
static func main_id(value: Variant, table: Array[SalvageDrop]) -> String:
	return table[0].id if not table.is_empty() else str(value)


## The part a robot of type `def` with spawn number `serial` drops in a run
## with `run_seed`: its one part, or one line of its table drawn by weight.
static func pick(def: RobotDef, run_seed: int, serial: int) -> String:
	if def.salvage_table.is_empty():
		return def.salvage
	var total: int = 0
	for line: SalvageDrop in def.salvage_table:
		total += line.weight
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash([run_seed, STREAM_SALT, serial])
	var draw: int = rng.randi_range(1, total)
	for line: SalvageDrop in def.salvage_table:
		draw -= line.weight
		if draw <= 0:
			return line.id
	return def.salvage


## The table as the robot file writes it, for a replay's robot line.
static func table_data(table: Array[SalvageDrop]) -> Array:
	var data: Array = []
	for line: SalvageDrop in table:
		data.append({"id": line.id, "weight": line.weight})
	return data


## Values for `RobotDef.values_hash`: none without a table, so a robot with
## one part keeps its hash.
static func hash_values(table: Array[SalvageDrop]) -> Array:
	if table.is_empty():
		return []
	var values: Array = ["salvage_table"]
	for line: SalvageDrop in table:
		values.append_array([line.id, line.weight])
	return values


func _read(entry: Variant) -> String:
	if typeof(entry) != TYPE_DICTIONARY:
		return "must be a JSON object"
	var data: Dictionary = entry
	for key: Variant in data:
		if typeof(key) != TYPE_STRING or not KEYS.has(key):
			return "unknown key \"%s\"" % str(key)
	for key: String in KEYS:
		if not data.has(key):
			return "missing key \"%s\"" % key
	var message: String = RobotDef._check_id("id", data["id"])
	if message != "":
		return message
	id = data["id"]
	var value: Variant = data["weight"]
	if typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_INT:
		return "key \"weight\" must be a whole number"
	var number: float = float(value)
	if number != floorf(number) or number < 1.0 or number > WEIGHT_MAX:
		return "key \"weight\" is %s, must be a whole number 1 to %d" % [number, WEIGHT_MAX]
	weight = int(number)
	return ""
