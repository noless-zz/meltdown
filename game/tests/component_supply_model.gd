extends RefCounted

## What a won run banks when its pilot takes a share of every drop (#1655,
## CRF-1, CRF-2, CRF-7), worked out without flying, so the unit test can judge
## many runs in seconds. Each run seed builds its `RunPlan` at a length a
## player flies (`Flight.finished_runs_at`, #1933) and takes the first shaft
## offered, as the run sweep does; each level is built as the run sweep
## builds it (`bot_sweep_levels.gd`: its depth's robot types, scaled by the
## shaft); every robot it spawns is rolled with the core's own
## `ComponentPickup.roll`, under the level's run rules (the shaft's tier
## weights), with the level's drop stream (`RunPlan.drop_seed`, #1697) and its
## spawn number, as the game rolls it when the robot is destroyed; and the
## reactor grants its depth's amount.
##
## A won run then banks `taken_share` of what dropped, rounded down, plus every
## reactor grant. The share is data (`component_supply.json`), measured by
## `component_supply_sweep.gd`, where the bot flies the same runs with drops on:
## on 60 runs the bot destroyed 92% of the robots and banked about two fifths
## of what they dropped.

const Flight := preload("res://tests/component_supply_flight.gd")
const Levels := preload("res://tests/bot_sweep_levels.gd")
const ROBOTS_DIR: String = "res://data/robots"


## Robot data file text by robot id, from `dir`.
static func robot_texts(dir: String = ROBOTS_DIR) -> Dictionary:
	var texts: Dictionary = {}
	for file: String in DirAccess.get_files_at(dir):
		if file.ends_with(".json"):
			texts[file.get_basename()] = FileAccess.get_file_as_string(dir.path_join(file))
	return texts


## Every robot of `level` rolled as the game rolls it once destroyed, with its
## type from `texts` and `rules`, from drop stream `drop_seed` (the sim's
## `run_seed`); repair kinds left out, since they are never banked. Returns the
## counts by kind, or {"error": ...}.
static func level_drops(level: LevelDef, texts: Dictionary, rules: ComponentPickup,
		drop_seed: int = 0) -> Dictionary:
	var defs: Dictionary[String, RobotDef] = {}
	var dropped: Dictionary = {}
	var spawns: Array[RobotSpawn] = level.robots.spawns
	for serial: int in spawns.size():
		var id: String = spawns[serial].id
		if not defs.has(id):
			if not texts.has(id):
				return {"error": "robot \"%s\": data file not found" % id}
			defs[id] = RobotDef.parse_json(texts[id])
			if defs[id].error != "":
				return {"error": "robot \"%s\": %s" % [id, defs[id].error]}
		for item: ComponentItem in ComponentPickup.roll(defs[id], drop_seed, serial, Vector3.ZERO, rules):
			if not rules.repairs.has(item.kind_id):
				dropped[item.kind_id] = int(dropped.get(item.kind_id, 0)) + item.count
	return dropped


## One run as `Flight.RunSupply`, the run after `finished_runs` finished ones:
## every level escaped, so the run is won, `dropped` every robot's roll and
## `banked` `taken_share` of it plus the reactor grants. `texts` gives the
## robot types, so a test can hand in tables of its own.
static func run(run_seed: int, run_text: String, finished_runs: int, shafts: ShaftOffer,
		levels: Levels, texts: Dictionary, taken_share: float) -> Flight.RunSupply:
	var result: Flight.RunSupply = Flight.RunSupply.new()
	result.run_seed = run_seed
	var plan: RunPlan = RunPlan.build(run_seed, run_text, finished_runs)
	if plan.error != "":
		result.error = "run.json: %s" % plan.error
		return result
	var state: RunState = RunState.new(plan, shafts, null, RunState.NO_FIRST_SHAFT)
	var granted: Dictionary = {}
	while not state.is_over():
		if state.needs_choice():
			state.choose(state.offer()[0])
		var depth: int = state.current_depth()
		var rules: ComponentPickup = RunLevelRules.read_components(RunLevelRules.COMPONENTS_DIR,
				state.current_reward(), depth)
		if rules == null:
			result.error = "the component rules could not be read"
			return result
		var level: LevelDef = levels.level_of(levels.generate(state.current_level_seed()),
				float(state.current_risk()["robot_count"]), depth)
		if level.error != "":
			result.error = "level seed %d: %s" % [state.current_level_seed(), level.error]
			return result
		var dropped: Dictionary = level_drops(level, texts, rules, state.current_drop_seed())
		if dropped.has("error"):
			result.error = dropped["error"]
			return result
		for kind: String in dropped:
			result.dropped[kind] = result.dropped.get(kind, 0) + int(dropped[kind])
		if rules.reactor_grant != null and rules.reactor_grant.amount() > 0:
			var id: String = rules.reactor_grant.id
			granted[id] = int(granted.get(id, 0)) + rules.reactor_grant.amount()
		result.spawned += level.robots.spawns.size()
		result.levels += 1
		state.advance()
	result.won = state.won
	result.destroyed = result.spawned
	for kind: String in result.dropped:
		result.banked[kind] = int(floor(float(result.dropped[kind]) * taken_share + 0.000001))
	for kind: String in granted:
		result.banked[kind] = result.banked.get(kind, 0) + int(granted[kind])
	return result


## Runs `first_seed` to `first_seed + count - 1`, each as long as
## `Flight.finished_runs_at` makes it. Returns "runs" and "errors".
static func sweep(first_seed: int, count: int, taken_share: float,
		texts: Dictionary = {}) -> Dictionary:
	var result: Dictionary = {"runs": [] as Array[Flight.RunSupply], "errors": [] as Array[String]}
	var shafts: ShaftOffer = ShaftOffer.build(FileAccess.get_file_as_string(Flight.SHAFTS_FILE))
	var levels: Levels = Levels.new(true, true)
	var broken: String = shafts.error if shafts.error != "" else levels.broken()
	if broken != "":
		result["errors"].append(broken)
		return result
	if texts.is_empty():
		texts = robot_texts()
	var run_text: String = FileAccess.get_file_as_string(Flight.RUN_FILE)
	for run_seed: int in range(first_seed, first_seed + count):
		var flown: Flight.RunSupply = run(run_seed, run_text,
				Flight.finished_runs_at(run_seed - first_seed, run_text), shafts, levels, texts,
				taken_share)
		if flown.error != "":
			result["errors"].append("run seed %d: %s" % [run_seed, flown.error])
		else:
			result["runs"].append(flown)
	return result
