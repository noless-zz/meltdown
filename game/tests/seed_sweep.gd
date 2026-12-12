extends "res://tests/seed_sweep_debris_route.gd"

## Generates and validates a run of seeds and sums up the result (#317, GEN-3):
## shared by `test_level_validator.gd` (1,000 seeds per pull request) and
## `validate_seeds.gd`, which a nightly job can call with 10,000. The data
## files are read, and each level built and validated, by `SeedLevel`, the
## loader `--seed` flies with (#441), not in `gen/`, which never opens files.
## The debris route check and `DEBRIS_ROUTE` are in `seed_sweep_debris_route.gd`
## (issue #2129).

## Modules per level, as in the generator's own 1,000-seed test and `--seed`.
const MODULE_COUNT: int = SeedLevel.MODULE_COUNT
const MODULES_DIR: String = SeedLevel.MODULES_DIR
const GENERATOR_FILE: String = SeedLevel.GENERATOR_FILE
const DebrisKinds := preload("res://tests/sweep_debris_kinds.gd")
const ReactorDistance := preload("res://tests/sweep_reactor_distance.gd")
const SeedLevelCache := preload("res://tests/seed_level_cache.gd")
const SweepReport := preload("res://tests/sweep_report.gd")
## Failure messages kept in a result, so 10,000 bad seeds do not flood a log.
const KEPT_FAILURES: int = 10
## Where a sweep's time goes, as `run` keys "stage_ms" (#513): building the
## generator, turning it into a level (reactor, robots, debris and its trimming),
## each group `LevelValidator.validate` reports to its `on_check`, and the
## `debris_route` check, and measuring the reactor's distance (#924).
const STAGES: Array[String] = ["generate", "build", "piece", "reachable", "escape",
		"debris_escape", "robots", DEBRIS_ROUTE, "distance"]


# The loaders below hand on `SeedLevel`'s (#441), so the sweep and `--seed`
# read the data files one way; they stay for the tests that call them.

static func load_modules() -> Array[ModuleDef]:
	return SeedLevel.load_modules()


static func load_validator() -> LevelValidator:
	return LevelValidator.parse_json(SeedLevel.read_text(SeedLevel.VALIDATOR_FILE))


static func load_reactor_plan() -> ReactorPlan:
	return ReactorPlan.parse_json(SeedLevel.read_text(SeedLevel.REACTOR_FILE))


static func load_loop_bridges() -> LoopBridges:
	return LoopBridges.parse_json(SeedLevel.read_text(SeedLevel.GENERATOR_FILE))


static func robot_texts() -> Dictionary:
	return SeedLevel.robot_texts()


static func load_robot_plan() -> RobotPlan:
	return RobotPlan.parse_json(SeedLevel.read_text(SeedLevel.ROBOTS_FILE), robot_texts())


static func load_debris_plan() -> DebrisPlan:
	return DebrisPlan.parse_json(SeedLevel.read_text(SeedLevel.DEBRIS_FILE))


static func start_module_boxes(generator: MineGenerator) -> Array[int]:
	return SeedLevel.start_module_boxes(generator)


static func ship_radius() -> float:
	return ShipTuning.parse_json(SeedLevel.read_text(SeedLevel.SHIP_FILE)).radius


## The generators for seeds `first_seed` up to `first_seed + count - 1`,
## shared by the seed sweeps through `SeedLevelCache` (#903, #956), generating
## those not shared yet.
static func shared_generators(first_seed: int, count: int) -> Array[MineGenerator]:
	var found: Array[MineGenerator] = []
	for level_seed: int in range(first_seed, first_seed + count):
		found.append(SeedLevelCache.generator(level_seed))
	return found


## Seeds `first_seed` up to `first_seed + count - 1`, each level with the
## generator's reactor (#356, #357), loops (#396), robots (#378, #399) and
## meltdown debris (#398, #440). The result holds "seeds",
## "passed", "failed", "short" (levels the generator stopped short, which are
## still validated), "looped" (levels with at least one loop), "robots" (robots
## placed over all levels), "debris" (debris entries placed over all levels),
## "debris_held" (entries `DebrisRouteGuard` held back), "debris_by_kind"
## (those two split by `DebrisKinds.KINDS`, each kind's "placed" and "held"),
## "reactor_distance" (`ReactorDistance`'s stats, #924), "ms", "stage_ms"
## (milliseconds spent in each of `STAGES`), "by_check"
## (seeds failing each of `LevelValidator.CHECKS`, plus "level" for levels that
## did not build and `DEBRIS_ROUTE` for levels whose debris closed the way
## out, see `debris_route`), and "failures": the first
## `kept_failures` messages, each prefixed with its seed. A `kept_failures` of 0
## keeps every message, so the nightly job can list every failing seed (#358).
## `overrides` maps a data file's `res://` path to text used in its place, as
## `SeedLevel.load_inputs` takes it, so a test can break one file. `depth` is
## the run depth every level is built for (`SeedLevel.level_of`); runs grow
## deeper with each finished run (#1889, RUN-1), so a sweep can check the
## deepest level a run may reach. `on_seed`, when given, is called with each
## seed once its level is checked, so `SweepTimeGuard` can time every seed (#1917).
static func run(first_seed: int, count: int, module_count: int = MODULE_COUNT,
		kept_failures: int = KEPT_FAILURES, overrides: Dictionary = {}, depth: int = 1,
		on_seed: Callable = Callable()) -> Dictionary:
	var started: int = Time.get_ticks_msec()
	# The same inputs, generator, level and checks `--seed` flies (#441).
	var inputs: SeedLevel = SeedLevel.load_inputs("", overrides)
	var radius: float = inputs.tuning.radius
	var by_check: Dictionary[String, int] = {"level": 0}
	for check: String in LevelValidator.CHECKS:
		by_check[check] = 0
	by_check[DEBRIS_ROUTE] = 0
	var result: Dictionary = {"seeds": count, "passed": 0, "failed": 0, "short": 0, "looped": 0, "robots": 0,
			"debris": 0, "debris_held": 0, "debris_by_kind": DebrisKinds.empty(), "reactor_distance": ReactorDistance.empty(), "by_check": by_check, "failures": [] as Array[String]}
	# A broken data file must not pass every seed on the defaults.
	if inputs.error != "":
		result["failed"] = count
		result["failures"].append(inputs.error)
		result["ms"] = Time.get_ticks_msec() - started
		return result
	var stage_us: Dictionary[String, int] = {}
	for stage: String in STAGES:
		stage_us[stage] = 0
	# The clock read when the last stage ended; each stage adds what has passed.
	var shareable: bool = overrides.is_empty() and module_count == MODULE_COUNT
	var last: Array[int] = [Time.get_ticks_usec()]
	var mark: Callable = func(stage: String) -> void:
		var now: int = Time.get_ticks_usec()
		stage_us[stage] += now - last[0]
		last[0] = now
	for level_seed: int in range(first_seed, first_seed + count):
		last[0] = Time.get_ticks_usec()
		# A shared generator and level are the ones these inputs give, unless a
		# file or the module count is not the shipped one; they are read when
		# another sweep made them, never made here, so a nightly 10,000-seed
		# sweep keeps nothing (#956).
		var generator: MineGenerator = SeedLevelCache.peek_generator(level_seed) if shareable else null
		if generator == null:
			generator = inputs.generate(level_seed, module_count)
		mark.call("generate")
		if generator.note != "":
			result["short"] += 1
		if generator.loops > 0:
			result["looped"] += 1
		# The shared levels are depth 1; a deeper level places other robot types.
		var level: LevelDef = SeedLevelCache.peek_level(level_seed) if shareable and depth <= 1 else null
		if level == null or SeedLevelCache.peek_generator(level_seed) != generator:
			level = inputs.level_of(generator, 1.0, depth)
		mark.call("build")
		result["robots"] += level.robots.spawns.size()
		ReactorDistance.add(result["reactor_distance"], level)
		mark.call("distance")
		var found: Array[String] = []
		if level.error != "":
			found.append("level: %s" % level.error)
		else:
			# `inputs.validate`'s call, with the checks timed.
			found = inputs.validator.validate(level, radius, true, inputs.robot_radii,
					start_module_boxes(generator), mark)
			if level.debris != null:
				result["debris"] += level.debris.size()
				var held: Array[int] = []
				var held_flags: Array[bool] = []
				last[0] = Time.get_ticks_usec()
				var closed: String = debris_route(level, radius, held, true, held_flags)
				mark.call(DEBRIS_ROUTE)
				result["debris_held"] += held[0]
				DebrisKinds.add(result["debris_by_kind"], level.debris, held_flags, generator)
				if closed != "":
					found.append(closed)
		if on_seed.is_valid():
			on_seed.call(level_seed)
		if found.is_empty():
			result["passed"] += 1
			continue
		result["failed"] += 1
		var counted: Array[String] = []
		for message: String in found:
			var check: String = message.get_slice(":", 0)
			if by_check.has(check) and not counted.has(check):
				counted.append(check)
				by_check[check] += 1
			if kept_failures == 0 or result["failures"].size() < kept_failures:
				result["failures"].append("seed %d: %s" % [level_seed, message])
	result["ms"] = Time.get_ticks_msec() - started
	var stage_ms: Dictionary[String, int] = {}
	for stage: String in STAGES:
		stage_ms[stage] = stage_us[stage] / 1000
	result["stage_ms"] = stage_ms
	return result


## The timing line, as `SweepReport.timing` writes it.
static func timing(result: Dictionary) -> String:
	return SweepReport.timing(result)


## The summary line, as `SweepReport.summary` writes it.
static func summary(result: Dictionary) -> String:
	return SweepReport.summary(result)
