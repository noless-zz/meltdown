extends RefCounted

## Robots scale with the number of ships (#2288, COOP-1, ARC-2, ARC-4):
## `data/run/coop.json` gives a count and a health factor for one to four
## ships; one ship builds and spawns exactly the robots it always did; two and
## four ships follow the file, the same way every time; the factors come from
## the file; and every level of the CI's seed sweep still passes the validator
## with four ships.

const SeedLevelCache := preload("res://tests/seed_level_cache.gd")
const SAME_SEEDS: int = 200
## The level validator test's seeds (`test_level_validator.gd`).
const SWEEP_FIRST: int = 1
const SWEEP_SEEDS: int = 1000
const SHAFTS_FILE: String = "res://data/run/shafts.json"
const DRONE_FILE: String = "res://data/robots/drone.json"


static func _robots(level: LevelDef) -> String:
	var parts: Array[String] = []
	for spawn: RobotSpawn in level.robots.spawns:
		parts.append("%s %s %s" % [spawn.id, spawn.position_mm, spawn.facing_mm])
	return "|".join(parts)


static func _shipped() -> CoopScaling:
	return CoopScaling.parse_json(FileAccess.get_file_as_string(SeedLevel.COOP_FILE))


## The level `level_of` builds with the plan scaled directly by `scale`, for a
## shaft that gives one ship `one_ship_scale` (#3159).
static func _direct(inputs: SeedLevel, generator: MineGenerator, scale: float,
		one_ship_scale: float = scale) -> LevelDef:
	var robots: RobotPlan = inputs.robot_plan if scale == 1.0 \
			else inputs.robot_plan.scaled(scale, generator.placements.size(), one_ship_scale)
	return generator.to_level_def(inputs.reactor_plan, inputs.tuning.radius, robots,
			inputs.debris_plan, inputs.miner_plan)


static func _drone_spawns() -> Array[RobotSpawn]:
	var def: RobotDef = RobotDef.parse_json(FileAccess.get_file_as_string(DRONE_FILE))
	var spawns: Array[RobotSpawn] = []
	for index: int in 3:
		spawns.append(RobotSpawn.new(def, Vector3i(index * 1000, 0, -16000)))
	return spawns


func test_shipped_file_is_valid_and_one_ship_is_one() -> String:
	var scaling: CoopScaling = _shipped()
	if scaling.error != "":
		return "coop.json rejected: %s" % scaling.error
	if scaling.count_factor(1) != 1.0 or scaling.health_factor(1) != 1.0:
		return "one ship's factors are %s and %s" % [scaling.count_factor(1), scaling.health_factor(1)]
	for ships: int in range(2, CoopScaling.MAX_SHIPS + 1):
		if scaling.count_factor(ships) < scaling.count_factor(ships - 1) \
				or scaling.health_factor(ships) < scaling.health_factor(ships - 1):
			return "a factor falls from %d to %d ships" % [ships - 1, ships]
	return ""


func test_bad_files_are_rejected_with_factors_of_one() -> String:
	var cases: Array = [
		["{", "invalid JSON"],
		["[]", "JSON object"],
		['{"robot_count": [1, 1.2, 1.4, 1.6]}', "robot_health"],
		['{"robot_count": [1, 1.2, 1.4], "robot_health": [1, 1, 1, 1]}', "robot_count"],
		['{"robot_count": [1.1, 1.2, 1.4, 1.6], "robot_health": [1, 1, 1, 1]}', "one ship"],
		['{"robot_count": [1, 0.5, 1.4, 1.6], "robot_health": [1, 1, 1, 1]}', "entry 2"],
		['{"robot_count": [1, 1, 1, 1], "robot_health": [1, 1, "x", 1]}', "entry 3"],
		['{"robot_count": [1, 1, 1, 1], "robot_health": [1, 1, 1, 1], "extra": 1}', "extra"],
	]
	for case: Array in cases:
		var scaling: CoopScaling = CoopScaling.parse_json(case[0])
		if not scaling.error.contains(case[1]):
			return "%s gave error \"%s\", expected it to name %s" % [case[0], scaling.error, case[1]]
		if scaling.count_factor(4) != 1.0 or scaling.health_factor(4) != 1.0:
			return "%s left factors other than 1.0" % case[0]
	return ""


func test_one_ship_builds_and_spawns_exactly_todays_robots() -> String:
	var inputs: SeedLevel = SeedLevelCache.inputs()
	var risks: Array[float] = [1.0, 1.3, 1.5]
	for level_seed: int in SAME_SEEDS:
		var generator: MineGenerator = SeedLevelCache.generator(level_seed)
		for risk: float in risks:
			var expected: LevelDef = SeedLevelCache.level(level_seed) if risk == 1.0 \
					else _direct(inputs, generator, risk)
			var one: LevelDef = inputs.level_of(generator, risk, 1, 1)
			if _robots(one) != _robots(expected):
				return "seed %d at risk %s: one ship placed other robots" % [level_seed, risk]
			if SeedLevelCache.fingerprint(one) != SeedLevelCache.fingerprint(expected):
				return "seed %d at risk %s: one ship built another level" % [level_seed, risk]
	var spawns: Array[RobotSpawn] = _drone_spawns()
	var kept: Array[RobotSpawn] = inputs.coop.scaled_spawns(spawns, 1)
	if kept != spawns or kept[0].def != spawns[0].def:
		return "one ship's spawns were copied or changed"
	return ""


func test_one_ship_session_spawns_robots_with_their_file_hull() -> String:
	var spawns: Array[RobotSpawn] = _drone_spawns()
	var session: LocalSession = LocalSession.new(5, null, null, null, spawns)
	if session.sim.robots.size() != spawns.size():
		return "%d robots spawned, expected %d" % [session.sim.robots.size(), spawns.size()]
	for index: int in spawns.size():
		if session.sim.robots[index].hull != spawns[index].def.hull:
			return "robot %d has hull %s, its file says %s" \
					% [index, session.sim.robots[index].hull, spawns[index].def.hull]
		if session.replay.robots[index].def != spawns[index].def:
			return "the replay of a one-ship session holds another robot type"
	return ""


func test_two_and_four_ships_follow_the_file_the_same_way_every_time() -> String:
	var inputs: SeedLevel = SeedLevelCache.inputs()
	for ships: int in [2, 4]:
		var factor: float = inputs.coop.count_factor(ships)
		for level_seed: int in [3, 41, 177]:
			var generator: MineGenerator = SeedLevelCache.generator(level_seed)
			var first: LevelDef = inputs.level_of(generator, 1.0, 1, ships)
			var second: LevelDef = inputs.level_of(inputs.generate(level_seed), 1.0, 1, ships)
			if SeedLevelCache.fingerprint(first) != SeedLevelCache.fingerprint(second):
				return "seed %d with %d ships built two different levels" % [level_seed, ships]
			var expected: LevelDef = _direct(inputs, generator, factor, 1.0)
			if _robots(first) != _robots(expected):
				return "seed %d with %d ships: robots differ from scale %s" % [level_seed, ships, factor]
			var range_: Vector2i = inputs.robot_plan.count_range(factor, generator.placements.size())
			var count: int = first.robots.spawns.size()
			if count < range_.x or count > range_.y:
				return "seed %d with %d ships: %d robots, outside %s" % [level_seed, ships, count, range_]
		# Count and shaft risk multiply.
		if inputs.coop.robot_scale(ships, 1.3) != 1.3 * factor:
			return "%d ships at risk 1.3 gave scale %s" % [ships, inputs.coop.robot_scale(ships, 1.3)]
		var health: float = inputs.coop.health_factor(ships)
		var spawns: Array[RobotSpawn] = _drone_spawns()
		var file_hull: float = spawns[0].def.hull
		var once: Array[RobotSpawn] = inputs.coop.scaled_spawns(spawns, ships)
		var twice: Array[RobotSpawn] = inputs.coop.scaled_spawns(spawns, ships)
		for index: int in once.size():
			var hull: float = once[index].def.hull
			if hull != roundf(file_hull * health) or twice[index].def.hull != hull:
				return "%d ships: robot %d hull %s, expected %s" % [ships, index, hull, roundf(file_hull * health)]
			if once[index].position_mm != spawns[index].position_mm or once[index].id != spawns[index].id:
				return "%d ships: scaling moved or renamed robot %d" % [ships, index]
		if once[0].def != once[2].def:
			return "%d ships: robots of one type got separate copies" % ships
		if spawns[0].def.hull != file_hull:
			return "scaling changed the read robot type"
	return ""


func test_scaled_hull_is_rounded_and_recorded_in_the_replay() -> String:
	var scaling: CoopScaling = CoopScaling.parse_json(
			'{"robot_count": [1, 1, 1, 1], "robot_health": [1, 1.5, 2, 4]}')
	if scaling.error != "":
		return scaling.error
	var cases: Array = [[20.0, 2, 30.0], [15.0, 2, 23.0], [7.0, 3, 14.0], [9999.0, 4, CoopScaling.MAX_HULL]]
	for case: Array in cases:
		var got: float = scaling.scaled_hull(case[0], case[1])
		if got != case[2]:
			return "hull %s with %d ships gave %s, expected %s" % [case[0], case[1], got, case[2]]
	var spawns: Array[RobotSpawn] = scaling.scaled_spawns(_drone_spawns(), 2)
	var line: String = ReplayLines.robot_text(spawns[0])
	if not line.contains('"hull":%s' % JSON.stringify(spawns[0].def.hull)):
		return "the replay line does not carry the scaled hull: %s" % line
	return ""


func test_factors_come_from_the_file() -> String:
	var plain: SeedLevel = SeedLevelCache.inputs()
	var text: String = '{"robot_count": [1, 2, 2, 2], "robot_health": [1, 3, 3, 3]}'
	var edited: SeedLevel = SeedLevel.load_inputs("", {SeedLevel.COOP_FILE: text})
	if edited.error != "":
		return edited.error
	var level_seed: int = 41
	var shipped: LevelDef = plain.level_of(plain.generate(level_seed), 1.0, 1, 2)
	var doubled: LevelDef = edited.level_of(edited.generate(level_seed), 1.0, 1, 2)
	if _robots(doubled) == _robots(shipped):
		return "a count factor of 2 in the file placed the same robots"
	if _robots(doubled) != _robots(_direct(plain, plain.generate(level_seed), 2.0, 1.0)):
		return "a count factor of 2 in the file did not place the robots of scale 2"
	var hull: float = edited.coop.scaled_spawns(_drone_spawns(), 2)[0].def.hull
	if hull != roundf(_drone_spawns()[0].def.hull * 3.0):
		return "a health factor of 3 in the file gave hull %s" % hull
	var broken: SeedLevel = SeedLevel.load_inputs("", {SeedLevel.COOP_FILE: "{"})
	if not broken.error.begins_with("coop.json"):
		return "a broken coop.json gave error \"%s\"" % broken.error
	return ""


func test_four_ships_pass_the_validator_on_the_ci_seed_sweep() -> String:
	var inputs: SeedLevel = SeedLevelCache.inputs()
	var highest_risk: float = 1.0
	var shafts: Variant = JSON.parse_string(FileAccess.get_file_as_string(SHAFTS_FILE))
	for kind: Variant in (shafts as Dictionary)["shafts"]:
		highest_risk = maxf(highest_risk, float((kind as Dictionary)["risk"]["robot_count"]))
	var plain_total: int = 0
	var four_total: int = 0
	for level_seed: int in range(SWEEP_FIRST, SWEEP_FIRST + SWEEP_SEEDS):
		var generator: MineGenerator = SeedLevelCache.generator(level_seed)
		# The riskiest shaft on a share of the seeds, so the cap is met too.
		var risk: float = highest_risk if level_seed % 10 == 0 else 1.0
		var level: LevelDef = inputs.level_of(generator, risk, 1, CoopScaling.MAX_SHIPS)
		if level.error != "":
			return "seed %d with four ships: %s" % [level_seed, level.error]
		var failures: Array[String] = inputs.validate(level, generator)
		if not failures.is_empty():
			return "seed %d with four ships at risk %s fails the validator: %s" \
					% [level_seed, risk, failures]
		if risk == 1.0:
			plain_total += SeedLevelCache.level(level_seed).robots.spawns.size()
			four_total += level.robots.spawns.size()
	print("  co-op scaling: mean robots at risk 1.0, one ship %.2f, four ships %.2f" \
			% [float(plain_total) / (SWEEP_SEEDS * 0.9), float(four_total) / (SWEEP_SEEDS * 0.9)])
	if four_total <= plain_total:
		return "four ships placed no more robots than one"
	return ""
