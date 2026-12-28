class_name CoopRunSave
extends RefCounted

## A co-op team's run suspended at a shaft choice (#3206, RUN-8, MP-1): enough
## for its host to fly on from there another day. Plain values only, as in
## `RunSave`; `CoopRunSaveStore` puts it on disk and `CoopRunKeep` converts to
## and from a run.
##
## It is a class and a layout of its own, not a `RunSave`: that one always names
## the ship it was suspended with, while a team's run names no ship and no
## player, as whoever launches it next flies what they have fitted by then
## (decision record 0027). Friendly fire is left out too: each lobby opens with
## it off (record 0023).

## The newest layout this build understands; a file with a higher number came
## from a newer build and is neither read nor overwritten.
const VERSION: int = 1
const KEY_VERSION: String = "version"
const KEY_RUN_SEED: String = "run_seed"
const KEY_NEXT_LEVEL: String = "next_level"
const KEY_LEVELS: String = "levels"
const KEY_FIRST: String = "first"
const KEY_CHOSEN: String = "chosen"
const KEYS: Array[String] = [KEY_VERSION, KEY_RUN_SEED, KEY_NEXT_LEVEL, KEY_LEVELS, KEY_FIRST, KEY_CHOSEN]

## The seed the whole run's levels come from (GEN-2).
var run_seed: int = 0
## 1-based depth of the level the choice leads to, the next one to fly.
var next_level: int = 2
## How many levels the run was launched with.
var levels: int = 0
## The shaft kind the first level was entered through; "" for none.
var first: String = ""
## The shaft kinds chosen into levels 2, 3, ... before the choice still due.
var chosen: Array[String] = []
## Set when `parse_json` rejected the text; the save is then empty.
var error: String = ""
## True when the text was rejected only because its version is newer than ours.
var too_new: bool = false


## Empty when every field can be written and read back; otherwise names the
## first bad key.
func check() -> String:
	if levels < 2 or levels > RunPlan.MOST_LEVELS:
		return "key \"%s\" is %d, must be 2 to %d" % [KEY_LEVELS, levels, RunPlan.MOST_LEVELS]
	if next_level < 2 or next_level > levels:
		return "key \"%s\" is %d, must be 2 to the run's %d levels" % [KEY_NEXT_LEVEL, next_level, levels]
	if chosen.size() != next_level - 2:
		return "key \"%s\" has %d shafts, must have %d before the choice into level %d" % [
			KEY_CHOSEN, chosen.size(), next_level - 2, next_level]
	if chosen.has(""):
		return "key \"%s\" has an empty shaft kind" % KEY_CHOSEN
	return ""


## JSON text with sorted keys. The seed is a decimal string, because JSON
## numbers are read back as floats, which would round a seed above 2^53.
func to_json() -> String:
	return JSON.stringify({
		KEY_VERSION: VERSION,
		KEY_RUN_SEED: str(run_seed),
		KEY_NEXT_LEVEL: next_level,
		KEY_LEVELS: levels,
		KEY_FIRST: first,
		KEY_CHOSEN: chosen.duplicate(),
	}, "\t", true) + "\n"


## Reads the text `to_json` writes. A rejected text gives an empty save with
## `error` set, naming the key (and `too_new` when the version is the only
## reason); never a crash.
static func parse_json(text: String) -> CoopRunSave:
	var json: JSON = JSON.new()
	if json.parse(text) != OK:
		return _rejected("invalid JSON at line %d: %s" % [json.get_error_line(), json.get_error_message()])
	if typeof(json.data) != TYPE_DICTIONARY:
		return _rejected("top level must be a JSON object")
	var data: Dictionary = json.data
	# First, as a newer build may have added keys this one does not know.
	if not RunSave.whole_number(data.get(KEY_VERSION)):
		return _rejected("key \"%s\" must be a whole number" % KEY_VERSION)
	var file_version: int = int(data[KEY_VERSION])
	if file_version > VERSION:
		var newer: CoopRunSave = _rejected(
			"team run save version %d is newer than this build reads (%d)" % [file_version, VERSION])
		newer.too_new = true
		return newer
	if file_version < 1:
		return _rejected("key \"%s\" is %d, must be at least 1" % [KEY_VERSION, file_version])
	for key: Variant in data:
		if not KEYS.has(str(key)):
			return _rejected("unknown key \"%s\"" % str(key))
	for key: String in KEYS:
		if not data.has(key):
			return _rejected("missing key \"%s\"" % key)
	if typeof(data[KEY_RUN_SEED]) != TYPE_STRING or not RunSave.exact_int_text(data[KEY_RUN_SEED]):
		return _rejected("key \"%s\" must be a whole number written as a string" % KEY_RUN_SEED)
	for key: String in [KEY_NEXT_LEVEL, KEY_LEVELS]:
		if not RunSave.whole_number(data[key]):
			return _rejected("key \"%s\" must be a whole number" % key)
	if typeof(data[KEY_FIRST]) != TYPE_STRING:
		return _rejected("key \"%s\" must be a shaft kind or \"\"" % KEY_FIRST)
	if typeof(data[KEY_CHOSEN]) != TYPE_ARRAY:
		return _rejected("key \"%s\" must be an array of shaft kinds" % KEY_CHOSEN)
	var saved: CoopRunSave = CoopRunSave.new()
	for entry: Variant in data[KEY_CHOSEN]:
		if typeof(entry) != TYPE_STRING:
			return _rejected("key \"%s\" has %s, must hold only strings" % [KEY_CHOSEN, JSON.stringify(entry)])
		saved.chosen.append(String(entry))
	saved.run_seed = String(data[KEY_RUN_SEED]).to_int()
	saved.next_level = int(data[KEY_NEXT_LEVEL])
	saved.levels = int(data[KEY_LEVELS])
	saved.first = data[KEY_FIRST]
	var problem: String = saved.check()
	return saved if problem == "" else _rejected(problem)


static func _rejected(reason: String) -> CoopRunSave:
	var saved: CoopRunSave = CoopRunSave.new()
	saved.error = reason
	return saved
