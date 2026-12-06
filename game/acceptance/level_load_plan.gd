class_name LevelLoadPlan
extends RefCounted

## What the m6 `level_load` step loads and the budget it judges by (#1445,
## PRF-7, ARC-4), read from `acceptance/checks/level_load.json`, so the budget
## and the levels are data and not code.
##
## `run_seeds` name runs; each one loads two of that run's levels, reached
## through `shaft`, the way `RunWiring` builds them: the shaft's seed and its
## robot count scale. The busiest shaft gives the heaviest load. Runs grow with
## finished runs (#1889, RUN-1), so the deepest level a run can now reach is the
## run file's `cap`: each run seed loads its level at that depth, the heaviest
## load a player can meet (#1911). It also loads depth 5 (`TRACKED_DEPTH`), the
## deepest level of the old 3-5 draw, which the step timed before #1911, so the
## device numbers stay comparable across the change. A level's seed depends only
## on the run seed and its index, so depth 5 of a capped run is the same level
## the old 5-level run loaded.
## `levels` adds named level files, such as the stress level (PRF-8).
##
## The budget lives here and not in the step because a new step key would edit
## `AcceptanceStepParser`, which #1444 is changing at the same time.

const FILE: String = "res://acceptance/checks/level_load.json"
const KEYS: Array[String] = ["budget_seconds", "run_seeds", "shaft", "levels"]
## PRF-7 asks for several seeds of the deepest level, not one lucky one.
const FEWEST_RUN_SEEDS: int = 3
## Largest whole number a JSON double holds exactly.
const MAX_EXACT_SEED: float = 9007199254740992.0
## The depth timed before #1911, kept so device timings compare across it.
const TRACKED_DEPTH: int = RunPlan.LEGACY_MAX_LEVELS

var budget_seconds: float = 0.0
var run_seeds: Array[int] = []
var shaft: String = ""
var levels: Array[String] = []
## The first problem, naming its field; empty when the plan can be used.
var error: String = ""


## The plan in the file at `path`; a missing file is an error.
static func load_file(path: String = FILE) -> LevelLoadPlan:
	if not FileAccess.file_exists(path):
		var missing: LevelLoadPlan = LevelLoadPlan.new()
		missing.error = "%s: file not found" % path
		return missing
	return parse_json(FileAccess.get_file_as_string(path))


static func parse_json(text: String) -> LevelLoadPlan:
	var plan: LevelLoadPlan = LevelLoadPlan.new()
	plan.error = plan._parse(text)
	return plan


## Every load the step times, in order, as {"label", "source", "shaft"}: for
## each run seed, its level at `TRACKED_DEPTH` and at the cap's depth through
## the plan's shaft, then each level file. `shaft` is "" for a level flown
## alone, which gets no run rules. Empty, with `error` set, when a run or the
## shaft cannot be used.
func loads(run_text: String, shafts: ShaftOffer) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	if error != "":
		return found
	if shafts.error != "" or not shafts.kinds.has(shaft):
		error = "shaft: '%s' is not a shaft in shafts.json%s" % [shaft,
			"" if shafts.error == "" else " (%s)" % shafts.error]
		return found
	var robot_scale: float = float((shafts.risks[shaft] as Dictionary)["robot_count"])
	for run_seed: int in run_seeds:
		var run: RunPlan = deepest_run(run_seed, run_text)
		if run.error != "":
			error = "run.json: %s" % run.error
			return []
		for depth: int in depths(run.level_count()):
			var index: int = depth - 1
			var level_seed: int = run.level_seed_through(index, shafts, shaft)
			found.append({"label": "run %d level %d seed %d" % [run_seed, depth, level_seed],
				"source": LevelSwitch.seed_source(level_seed, robot_scale, depth), "shaft": shaft})
	for level_name: String in levels:
		found.append({"label": "level %s" % level_name, "source": LevelSwitch.path_for(level_name), "shaft": ""})
	return found


## The longest run `run_seed` can be under the run file: the run after enough
## finished runs that every curve has reached the cap (RUN-1).
static func deepest_run(run_seed: int, run_text: String) -> RunPlan:
	return RunPlan.build(run_seed, run_text, 2 * RunPlan.MOST_LEVELS)


## The depths timed for a run of `deepest` levels, shallowest first:
## `TRACKED_DEPTH` when the run reaches it, and `deepest` itself.
static func depths(deepest: int) -> Array[int]:
	var found: Array[int] = []
	if deepest > TRACKED_DEPTH:
		found.append(TRACKED_DEPTH)
	if deepest > 0:
		found.append(deepest)
	return found


func _parse(text: String) -> String:
	var json: JSON = JSON.new()
	if json.parse(text) != OK or typeof(json.data) != TYPE_DICTIONARY:
		return "must be a JSON object"
	var data: Dictionary = json.data
	for key: Variant in data:
		if not KEYS.has(key):
			return "%s: unknown key" % str(key)
	for key: String in KEYS:
		if not data.has(key):
			return "%s: missing" % key
	var budget: Variant = data["budget_seconds"]
	if (typeof(budget) != TYPE_FLOAT and typeof(budget) != TYPE_INT) or float(budget) <= 0.0:
		return "budget_seconds: must be a number above 0"
	budget_seconds = float(budget)
	if typeof(data["run_seeds"]) != TYPE_ARRAY or (data["run_seeds"] as Array).size() < FEWEST_RUN_SEEDS:
		return "run_seeds: must list at least %d run seeds" % FEWEST_RUN_SEEDS
	for value: Variant in data["run_seeds"]:
		if not _is_seed(value) or run_seeds.has(int(value)):
			return "run_seeds: %s is not a new whole number from 0 up" % str(value)
		run_seeds.append(int(value))
	if typeof(data["shaft"]) != TYPE_STRING or str(data["shaft"]) == "":
		return "shaft: must name a shaft kind"
	shaft = data["shaft"]
	if typeof(data["levels"]) != TYPE_ARRAY:
		return "levels: must be a list of level names"
	for value: Variant in data["levels"]:
		if typeof(value) != TYPE_STRING or LevelSwitch.path_for(value) == "" \
				or not FileAccess.file_exists(LevelSwitch.path_for(value)):
			return "levels: '%s' is not a level file" % str(value)
		levels.append(value)
	return ""


static func _is_seed(value: Variant) -> bool:
	if typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_INT:
		return false
	var number: float = float(value)
	return number >= 0.0 and number == floorf(number) and number < MAX_EXACT_SEED
