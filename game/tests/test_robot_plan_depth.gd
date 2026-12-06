extends RefCounted

## Robot types that wait for depth (#1540, CRF-7, CRW-3, GEN-2, ARC-2): the
## warden is placed from run depth 2, the first level keeps exactly the robots
## it had, and a run names a deeper level's depth in its source so the same
## source always builds the same level.

const RUN_SEED: int = 12345
const SHAFTS: String = "{\"offer_min\": 2, \"offer_max\": 2, \"first_offer\": 2, \"seed_salt\": 2246822519, \"shafts\": [" \
	+ "{\"kind\": \"steady\", \"label\": \"Steady\", \"risk\": {\"robot_count\": 1.0, \"alarm\": 1.0}, " \
	+ "\"reward\": {\"tier_weights\": [6, 3, 1]}}, " \
	+ "{\"kind\": \"deep\", \"label\": \"Deep\", \"risk\": {\"robot_count\": 1.3, \"alarm\": 1.1}, " \
	+ "\"reward\": {\"tier_weights\": [3, 4, 3]}}]}"
const SEEDS: int = 40
## Seeds whose depth-2 level runs every validator check: the 1,000-seed sweep
## builds depth 1 only.
const DEEP_SEEDS: int = 200


func _data() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(SeedLevel.ROBOTS_FILE))


func _parse(data: Dictionary) -> RobotPlan:
	return RobotPlan.parse_json(JSON.stringify(data), SeedLevel.robot_texts())


static func _robots(level: LevelDef) -> String:
	var parts: Array[String] = []
	for spawn: RobotSpawn in level.robots.spawns:
		parts.append("%s %s %s" % [spawn.id, spawn.position_mm, spawn.facing_mm])
	return "|".join(parts)


func _through(kind: String) -> RunWiring:
	var run: RunWiring = RunWiring.new(RUN_SEED, null, func() -> int: return 77, "", true, SHAFTS)
	if run.shafts == null or run.escape_for_choice({}).is_empty() or not run.choose(kind):
		return null
	return run


func test_a_parsed_plan_is_depth_one_and_for_depth_adds_the_waiting_types() -> String:
	var data: Dictionary = _data()
	data["types"] = ["drone", "glider", "warden", "hauler"]
	data[RobotPlan.FIRST_LEVEL_KEY] = {"warden": 2, "hauler": 3}
	var plan: RobotPlan = _parse(data)
	if plan.error != "":
		return plan.error
	if plan.depth != 1 or plan.types != ["drone", "glider"] or plan.radii_mm.size() != 2:
		return "a parsed plan places %s at depth %d" % [str(plan.types), plan.depth]
	# File order is kept, so a deeper type lands where the file lists it.
	if plan.for_depth(2).types != ["drone", "glider", "warden"] \
			or plan.for_depth(3).types != ["drone", "glider", "warden", "hauler"] \
			or plan.for_depth(9).types.size() != 4 or plan.for_depth(0).types != plan.types:
		return "depths 2 and 3 place %s and %s" % [str(plan.for_depth(2).types), str(plan.for_depth(3).types)]
	var deep: RobotPlan = plan.for_depth(2)
	if deep.radii_mm[2] != 2000 or deep.min_per_level != plan.min_per_level \
			or deep.max_per_level != plan.max_per_level or deep.max_near_start != plan.max_near_start:
		return "for_depth did not keep the plan's numbers"
	if plan.types.size() != 2:
		return "for_depth changed the plan it was asked of"
	if plan.first_level_by_id() != {"drone": 1, "glider": 1, "warden": 2, "hauler": 3}:
		return "first levels read %s" % str(plan.first_level_by_id())
	if not plan.radii_by_id().has("warden"):
		return "the validator's radii leave out a deeper type"
	return ""


func test_scaling_keeps_the_depth() -> String:
	var plan: RobotPlan = _parse(_data())
	var scaled: RobotPlan = plan.for_depth(2).scaled(1.3, 10)
	if scaled.error != "" or not scaled.types.has("warden") or scaled.depth != 2:
		return "a scaled depth-2 plan places %s" % str(scaled.types)
	if plan.scaled(1.3, 10).types.has("warden"):
		return "a scaled depth-1 plan places the warden"
	return ""


func test_bad_first_levels_are_rejected_naming_the_key() -> String:
	var cases: Array = [
		["a list", ["warden"], "first_level"], ["an unknown type", {"dragon": 2}, "dragon"],
		["level 0", {"warden": 0}, "warden"], ["a fraction", {"warden": 1.5}, "warden"],
		["a word", {"warden": "deep"}, "warden"], ["too deep", {"warden": RunPlan.MOST_LEVELS + 1}, "warden"],
		["nothing at level 1", {"drone": 2, "glider": 2, "needler": 2, "skimmer": 2, "hauler": 2, "warden": 2},
			"level 1"],
	]
	for case: Array in cases:
		var data: Dictionary = _data()
		data[RobotPlan.FIRST_LEVEL_KEY] = case[1]
		var plan: RobotPlan = _parse(data)
		if plan.error == "" or not plan.error.contains(case[2]) or not plan.types.is_empty() \
				or not plan.all_types.is_empty():
			return "%s: error \"%s\"" % [case[0], plan.error]
	return ""


## GEN-2 and the issue's pin: with the warden in the file but waiting, level 1
## of every seed is the level the file without the warden built.
func test_level_one_is_the_level_built_before_the_warden_was_listed() -> String:
	var shipped: SeedLevel = SeedLevel.load_inputs()
	var before: Dictionary = _data()
	before["types"] = ["drone", "glider", "needler", "skimmer", "hauler"]
	before.erase(RobotPlan.FIRST_LEVEL_KEY)
	var old: SeedLevel = SeedLevel.load_inputs("", {SeedLevel.ROBOTS_FILE: JSON.stringify(before)})
	if shipped.error != "" or old.error != "":
		return "%s %s" % [shipped.error, old.error]
	for level_seed: int in SEEDS:
		var now: LevelDef = shipped.level_of(shipped.generate(level_seed))
		var then: LevelDef = old.level_of(old.generate(level_seed))
		if _robots(now) != _robots(then):
			return "seed %d: level 1 changed" % level_seed
		var scaled: LevelDef = shipped.level_of(shipped.generate(level_seed), 1.3)
		if _robots(scaled) != _robots(old.level_of(old.generate(level_seed), 1.3)):
			return "seed %d: level 1 at scale 1.3 changed" % level_seed
	return ""


func test_deeper_levels_place_the_warden_and_pass_the_validator() -> String:
	var inputs: SeedLevel = SeedLevel.load_inputs()
	if inputs.error != "":
		return inputs.error
	var wardens: int = 0
	for level_seed: int in DEEP_SEEDS:
		var generator: MineGenerator = inputs.generate(level_seed)
		var deep: LevelDef = inputs.level_of(generator, 1.0, 2)
		for spawn: RobotSpawn in deep.robots.spawns:
			if spawn.id == "warden":
				wardens += 1
		for spawn: RobotSpawn in inputs.level_of(generator).robots.spawns:
			if spawn.id == "warden":
				return "seed %d: a warden on level 1" % level_seed
		var failures: Array[String] = inputs.validate(deep, generator)
		if not failures.is_empty():
			return "seed %d at depth 2: %s" % [level_seed, failures[0]]
		if _robots(deep) != _robots(inputs.level_of(inputs.generate(level_seed), 1.0, 2)):
			return "seed %d: depth 2 built twice differs" % level_seed
	if wardens == 0:
		return "no warden in %d depth-2 levels" % DEEP_SEEDS
	return ""


func test_the_source_names_a_depth_below_the_first_level() -> String:
	if SeedSource.write(42) != "seed:42" or SeedSource.write(42, 1.0, 1) != "seed:42":
		return "level 1 is written %s" % SeedSource.write(42, 1.0, 1)
	var cases: Dictionary = {"seed:42:depth=3": [1.0, 3], "seed:42:depth=2:robots=1.3": [1.3, 2],
			"seed:42:robots=1.3": [1.3, 1]}
	for source: String in cases:
		var scale: float = cases[source][0]
		var depth: int = cases[source][1]
		if SeedSource.write(42, scale, depth) != source:
			return "scale %s depth %d is written %s" % [scale, depth, SeedSource.write(42, scale, depth)]
		if SeedSource.seed_of(source) != 42 or SeedSource.robot_scale_of(source) != scale \
				or SeedSource.depth_of(source) != depth or LevelSwitch.source_seed(source) != 42:
			return "%s reads as seed %d scale %s depth %d" % [source, SeedSource.seed_of(source),
					SeedSource.robot_scale_of(source), SeedSource.depth_of(source)]
	for bad: String in ["seed:42:depth=0", "seed:42:depth=x", "seed:42:depth=", "seed:42:depth=17",
			"seed:42:depth=2.5"]:
		if SeedSource.depth_of(bad) != -1:
			return "%s reads as depth %d" % [bad, SeedSource.depth_of(bad)]
		if LevelSwitch.load_level(bad) != null:
			return "%s was flown" % bad
	if LevelStart.shown_level("seed:31:depth=2:robots=1.3") != PackedStringArray(["31", ""]):
		return "the status panel names it %s" % str(LevelStart.shown_level("seed:31:depth=2:robots=1.3"))
	return ""


func test_a_run_flies_its_second_level_at_depth_two() -> String:
	var run: RunWiring = _through("steady")
	if run == null:
		return "the run did not take the steady shaft"
	var level_seed: int = run.state.current_level_seed()
	if run.level_source() != "seed:%d:depth=2" % level_seed:
		return "level 2 flies %s" % run.level_source()
	var flown: LevelDef = LevelSwitch.load_level(run.level_source())
	var expected: LevelDef = SeedLevel.load_level(level_seed, LevelSwitch.DEFAULTS_FILE, "", {}, 1.0, 2)
	if flown == null or expected == null or _robots(flown) != _robots(expected):
		return "seed %d: the flown level is not SeedLevel's at depth 2" % level_seed
	var start: LevelStart = LevelStart.new()
	start.run = run
	var rules: RunLevelRules = start.run_rules(run.level_source())
	if rules == null or rules.components == null or rules.components.reactor_grant == null \
			or rules.components.reactor_grant.depth != 2 or rules.components.reactor_grant.amount() < 1:
		return "level 2's rules do not carry the reactor grant at depth 2"
	return ""


func test_a_run_flies_its_first_level_as_before() -> String:
	var run: RunWiring = RunWiring.new(RUN_SEED, null, func() -> int: return 77, "", true, SHAFTS)
	# Through steady, which leaves the robots unscaled: the first level has a shaft since #1837.
	if not run.start(RUN_SEED, "steady") or run.level_source() != "seed:%d" % run.state.current_level_seed():
		return "level 1 flies %s" % run.level_source()
	var start: LevelStart = LevelStart.new()
	start.run = run
	var rules: RunLevelRules = start.run_rules(run.level_source())
	if rules == null or rules.components == null or rules.components.reactor_grant == null \
			or rules.components.reactor_grant.amount() != 0:
		return "level 1's rules grant something for the reactor"
	return ""
