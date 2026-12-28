extends RefCounted

## One more player never means fewer robots on the same level (#3159, COOP-1,
## GEN-2, GEN-3): over the shafts of `shafts.json` and at two depths the count
## never falls when a ship joins, a bigger team meets the smaller team's robots
## where they stood and then more, the means stay where they were, one ship's
## count is drawn as it always was, and the busiest levels still pass every
## validator.

const SeedLevelCache := preload("res://tests/seed_level_cache.gd")
const SHAFTS_FILE: String = "res://data/run/shafts.json"
const FIRST_SEED: int = 1
const SEEDS: int = 200
const DEPTHS: Array[int] = [1, 3]
## Mean robots over those seeds in a plain shaft at depth 1 for one to four
## ships, before #3159, and how far a mean may move from it.
const MEANS_BEFORE: Array[float] = [5.8, 7.3, 8.6, 10.4]
const MEAN_LEEWAY: float = 0.05
const VALIDATED_SEEDS: int = 1000
const VALIDATED_DEPTH: int = 3
## Draws from both ends and the middle of what the generator gives.
const DRAWS: Array[int] = [0, 1, 2, 3, 4, 5, 6, 7, 12345, 0x7FFFFFFF, 0x80000000, 3141592653,
		0xFFFFFFFB, 0xFFFFFFFC, 0xFFFFFFFD, 0xFFFFFFFE, 0xFFFFFFFF]


## Every robot scale a shaft of the file gives, each once.
static func _shaft_scales() -> Array[float]:
	var scales: Array[float] = []
	var file: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SHAFTS_FILE))
	for kind: Dictionary in file["shafts"]:
		var scale: float = float(kind["risk"]["robot_count"])
		if not scales.has(scale):
			scales.append(scale)
	return scales


## The game's inputs without debris and miners, which follow the robots and so
## do not change them, but take most of the time to place.
static func _robots_only() -> SeedLevel:
	var inputs: SeedLevel = SeedLevel.load_inputs()
	inputs.debris_plan = null
	inputs.miner_plan = null
	return inputs


static func _robots(level: LevelDef) -> Array[String]:
	var found: Array[String] = []
	for spawn: RobotSpawn in level.robots.spawns:
		found.append("%s %s %s" % [spawn.id, spawn.position_mm, spawn.facing_mm])
	return found


func test_one_more_ship_never_means_fewer_robots() -> String:
	var inputs: SeedLevel = _robots_only()
	if inputs.error != "":
		return inputs.error
	var scales: Array[float] = _shaft_scales()
	if not scales.has(1.0) or scales.size() < 2:
		return "the shafts give the robot scales %s" % [scales]
	var totals: Array[int] = [0, 0, 0, 0]
	for level_seed: int in range(FIRST_SEED, FIRST_SEED + SEEDS):
		var generator: MineGenerator = SeedLevelCache.generator(level_seed)
		for depth: int in DEPTHS:
			for scale: float in scales:
				var fewer: Array[String] = []
				for ships: int in range(1, CoopScaling.MAX_SHIPS + 1):
					var robots: Array[String] = _robots(inputs.level_of(generator, scale, depth, ships))
					if robots.size() < fewer.size():
						return "seed %d, depth %d, scale %s: %d robots for %d ships, %d for one less" \
								% [level_seed, depth, scale, robots.size(), ships, fewer.size()]
					if robots.slice(0, fewer.size()) != fewer:
						return "seed %d, depth %d, scale %s: %d ships do not meet the smaller team's robots" \
								% [level_seed, depth, scale, ships]
					fewer = robots
					if depth == 1 and scale == 1.0:
						totals[ships - 1] += robots.size()
	for index: int in totals.size():
		var mean: float = float(totals[index]) / SEEDS
		if absf(mean - MEANS_BEFORE[index]) > MEANS_BEFORE[index] * MEAN_LEEWAY:
			return "%d ships meet %.2f robots on average, before it was %.1f" \
					% [index + 1, mean, MEANS_BEFORE[index]]
	return ""


func test_one_ship_draws_its_count_as_it_always_did() -> String:
	var plan: RobotPlan = SeedLevelCache.inputs().robot_plan
	var plans: Array[RobotPlan] = [plan, plan.for_depth(3)]
	for scale: float in _shaft_scales():
		plans.append(plan.scaled(scale, SeedLevel.MODULE_COUNT))
	for one: RobotPlan in plans:
		for draw: int in DRAWS:
			var want: int = one.min_per_level + draw % (one.max_per_level - one.min_per_level + 1)
			if one.count_for(draw) != want:
				return "draw %d from %d..%d gave %d, it was %d" \
						% [draw, one.min_per_level, one.max_per_level, one.count_for(draw), want]
	return ""


func test_a_teams_count_covers_its_whole_range_and_no_more() -> String:
	var plan: RobotPlan = SeedLevelCache.inputs().robot_plan
	var team: RobotPlan = plan.scaled(1.75, SeedLevel.MODULE_COUNT, 1.0)
	var seen: Dictionary[int, bool] = {}
	# Steps through all draws evenly; the step is odd, so every remainder comes up.
	for draw: int in range(0, RobotPlan.MAX_DRAW, 4294967):
		seen[team.count_for(draw)] = true
	for draw: int in DRAWS:
		seen[team.count_for(draw)] = true
	var counts: Array[int] = seen.keys()
	counts.sort()
	var want: Array = range(team.min_per_level, team.max_per_level + 1)
	if counts != Array(want, TYPE_INT, "", null):
		return "a team's draws gave the counts %s, its range is %s" % [counts, want]
	if team.for_depth(3).count_for(7) != team.count_for(7):
		return "a scaled plan taken to another depth draws another count"
	return ""


func test_a_range_of_one_count_for_one_ship_still_grows() -> String:
	var plan: RobotPlan = SeedLevelCache.inputs().robot_plan
	# At scale 0.1 one ship has 0 to 1 robots, at 0 none at all.
	for one_ship_scale: float in [0.0, 0.1]:
		for draw: int in DRAWS:
			var last: int = 0
			for scale: float in [one_ship_scale, 0.5, 1.0, 2.0, RobotPlan.MAX_ROBOT_SCALE]:
				var count: int = plan.scaled(scale, SeedLevel.MODULE_COUNT, one_ship_scale).count_for(draw)
				if count < last:
					return "from %s, draw %d fell from %d to %d at scale %s" \
							% [one_ship_scale, draw, last, count, scale]
				last = count
	return ""


func test_the_busiest_deep_levels_for_four_pass_every_validator() -> String:
	var inputs: SeedLevel = SeedLevelCache.inputs()
	var busiest: float = _shaft_scales().max()
	for level_seed: int in range(FIRST_SEED, FIRST_SEED + VALIDATED_SEEDS):
		var generator: MineGenerator = SeedLevelCache.generator(level_seed)
		var level: LevelDef = inputs.level_of(generator, busiest, VALIDATED_DEPTH, CoopScaling.MAX_SHIPS)
		if level.error != "":
			return "seed %d: %s" % [level_seed, level.error]
		var failures: Array[String] = inputs.validate(level, generator)
		if not failures.is_empty():
			return "seed %d fails the validator: %s" % [level_seed, failures]
	return ""
