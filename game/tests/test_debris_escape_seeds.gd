extends RefCounted

## The escape still fits the countdown with meltdown entries fallen, on
## generated levels (#493, GEN-3, RUN-4, RUN-5): trimming moves no
## `output_hash`, reactor or robot; over seeds 0..999 every level passes
## `LevelValidator` (the debris escape check included) and the debris sweep;
## with a tighter margin entries are dropped, only entries, and every level
## passes. Split from `test_debris_escape.gd` (#2033).

const SeedSweep := preload("res://tests/seed_sweep.gd")
const SeedLevelCache := preload("res://tests/seed_level_cache.gd")
const SPEED: float = 10.0
const SEEDS: int = 1000
## A margin under the generated levels' worst escape with debris fallen but
## over their worst clear escape, so some levels must lose entries and every
## one can. Since #912 put the reactor far from the start, escapes are longer
## and the window is narrow: the worst clear escape in seeds 0..299 is 34.1% of
## its countdown (seed 83), and at 0.36 one seed still loses an entry, at 0.38
## none does.
const SQUEEZED_MARGIN: float = 0.35
const SQUEEZED_SEEDS: int = 300
const TIME_LIMIT_MS: int = 90000


## The shipped data over seeds 0..999: trimming leaves `output_hash`, the
## reactor and the robots as they were, and the debris too except where it
## drops entries; every level passes the validator and the debris sweep.
func test_seeds_0_to_999_pass_with_debris_fallen() -> String:
	var started: int = Time.get_ticks_msec()
	var inputs: SeedLevel = SeedLevel.load_inputs()
	var counts: Array[int] = [0, 0]
	var problem: String = _sweep(inputs, SEEDS, counts, true)
	if problem != "":
		return problem
	print("  shipped margin over seeds 0..%d: %d entries dropped on %d seeds"
			% [SEEDS - 1, counts[1], counts[0]])
	var elapsed: int = Time.get_ticks_msec() - started
	return "" if elapsed <= TIME_LIMIT_MS else "took %d ms, limit %d" % [elapsed, TIME_LIMIT_MS]


## With a margin tight enough that debris breaks some escapes, entries are
## dropped on those levels and every level then passes.
func test_a_tighter_margin_drops_entries_and_every_level_passes() -> String:
	var text: String = JSON.stringify({"min_passage_ship_diameters": 2.5,
			"escape_speed_mps": SPEED, "escape_margin": SQUEEZED_MARGIN})
	var inputs: SeedLevel = SeedLevel.load_inputs(text)
	var counts: Array[int] = [0, 0]
	var problem: String = _sweep(inputs, SQUEEZED_SEEDS, counts)
	if problem != "":
		return problem
	print("  margin %.2f over seeds 0..%d: %d entries dropped on %d seeds"
			% [SQUEEZED_MARGIN, SQUEEZED_SEEDS - 1, counts[1], counts[0]])
	return "" if counts[0] > 0 else "no entry dropped: the margin is not tight enough to test"


## Builds seeds 0..`count - 1` with and without trimming and checks them;
## `counts` gets the seeds and the entries trimming dropped. With `shared`, the
## inputs are the shipped ones and the generators and levels are those shared
## with the other sweeps (#956).
func _sweep(inputs: SeedLevel, count: int, counts: Array[int], shared: bool = false) -> String:
	if inputs.error != "":
		return inputs.error
	var untrimmed: DebrisPlan = DebrisPlan.parse_json(SeedLevel.read_text(SeedLevel.DEBRIS_FILE))
	untrimmed.escape_validator = null
	var radius: float = inputs.tuning.radius
	for level_seed: int in count:
		var generator: MineGenerator = SeedLevelCache.generator(level_seed) if shared \
				else inputs.generate(level_seed)
		var hash_before: int = SeedLevelCache.generated_hash(level_seed) if shared \
				else generator.output_hash()
		var drawn: LevelDef = generator.to_level_def(inputs.reactor_plan, radius, inputs.robot_plan,
				untrimmed)
		var level: LevelDef = SeedLevelCache.level(level_seed) if shared else inputs.level_of(generator)
		var problem: String = _only_entries_dropped(drawn, level)
		if problem == "" and generator.output_hash() != hash_before:
			problem = "output_hash moved"
		if problem == "":
			var found: Array[String] = inputs.validate(level, generator)
			problem = "" if found.is_empty() else found[0]
		if problem == "" and level.debris != null:
			var held: Array[int] = []
			problem = SeedSweep.debris_route(level, radius, held)
		if problem != "":
			return "seed %d: %s" % [level_seed, problem]
		var before: int = 0 if drawn.debris == null else drawn.debris.size()
		var after: int = 0 if level.debris == null else level.debris.size()
		if after < before:
			counts[0] += 1
			counts[1] += before - after
	return ""


## The reactor and the robots as drawn, and the debris the drawn entries in
## order with some left out.
func _only_entries_dropped(drawn: LevelDef, level: LevelDef) -> String:
	if (drawn.reactor == null) != (level.reactor == null) \
			or (drawn.reactor != null and drawn.reactor.to_json() != level.reactor.to_json()):
		return "the reactor moved"
	if drawn.robots.spawns.size() != level.robots.spawns.size():
		return "the robots changed"
	for index: int in drawn.robots.spawns.size():
		if drawn.robots.spawns[index].position_mm != level.robots.spawns[index].position_mm:
			return "robot %d moved" % index
	if level.debris == null:
		return ""
	if drawn.debris == null:
		return "trimming added debris"
	var next: int = 0
	for index: int in level.debris.size():
		while next < drawn.debris.size() and not _same_entry(drawn.debris, next, level.debris, index):
			next += 1
		if next == drawn.debris.size():
			return "entry %d is not one drawn" % index
		next += 1
	return ""


func _same_entry(a: MeltdownDebris, i: int, b: MeltdownDebris, j: int) -> bool:
	return a.positions_mm[i] == b.positions_mm[j] and a.radii_mm[i] == b.radii_mm[j] \
			and a.after_ticks[i] == b.after_ticks[j] and a.box_size(i) == b.box_size(j)
