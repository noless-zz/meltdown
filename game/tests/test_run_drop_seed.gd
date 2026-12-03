extends RefCounted

## Run levels roll drops from a per-level stream (#1697, CRF-1, ARC-1, ARC-2).
## Before, every level's session was built with run seed 0, so a robot's drops
## depended only on its spawn number and type. Now a run level's sim `run_seed`
## is `RunPlan.drop_seed` of its index, it is in the replay header, and a level
## flown outside a run keeps `LevelStart.SINGLE_LEVEL_SEED`.

const EscapeSweep := preload("res://tests/bot_escape_sweep.gd")
const RUN_SEED: int = 12345
const HAULER_FILE: String = "res://data/robots/hauler.json"


func _plan() -> RunPlan:
	return RunPlan.build(RUN_SEED, FileAccess.get_file_as_string(RunWiring.RUN_FILE))


## A level start flying level 1 of run `RUN_SEED` with drops on and no shafts.
func _level_start() -> LevelStart:
	var level_start: LevelStart = LevelStart.new()
	level_start.run = RunWiring.new(RUN_SEED, null, Callable(), "", false)
	level_start.source = level_start.run.level_source()
	return level_start


## What a robot of `def` drops at each spawn number below `count`, from stream `seed`.
func _rolls(def: RobotDef, seed: int, count: int) -> Array[String]:
	var rolled: Array[String] = []
	for serial: int in count:
		var items: Array[String] = []
		for item: ComponentItem in ComponentPickup.roll(def, seed, serial, Vector3.ZERO):
			items.append("%s x%d" % [item.kind_id, item.count])
		rolled.append(",".join(items))
	return rolled


func test_each_level_of_a_run_has_its_own_drop_stream() -> String:
	var plan: RunPlan = _plan()
	if plan.error != "" or plan.level_count() < 2:
		return "the run plan reads %d levels, error %s" % [plan.level_count(), plan.error]
	var seen: Dictionary[int, int] = {}
	for index: int in plan.level_count():
		var seed: int = plan.drop_seed(index)
		if seed == LevelStart.SINGLE_LEVEL_SEED:
			return "level %d rolls from the single level stream" % index
		if seed == plan.level_seed(index):
			return "level %d's drop stream is its generator seed" % index
		if seen.has(seed):
			return "levels %d and %d share drop stream %d" % [seen[seed], index, seed]
		seen[seed] = index
		if seed != _plan().drop_seed(index):
			return "level %d's drop stream is not the same for the same run seed" % index
	return ""


func test_the_shaft_chosen_does_not_move_the_drop_stream() -> String:
	var shafts: ShaftOffer = ShaftOffer.build(FileAccess.get_file_as_string(RunWiring.SHAFTS_FILE))
	if shafts.error != "":
		return shafts.error
	var seeds: Dictionary[int, bool] = {}
	var drops: Dictionary[int, bool] = {}
	for kind: String in _first_offer(shafts):
		var state: RunState = RunState.new(_plan(), shafts)
		state.advance()
		if not state.choose(kind):
			return "the shaft %s could not be chosen: %s" % [kind, state.error]
		seeds[state.current_level_seed()] = true
		drops[state.current_drop_seed()] = true
	if seeds.size() < 2:
		return "the offered shafts lead to %d level seeds; the test needs two" % seeds.size()
	if drops.size() != 1 or not drops.has(_plan().drop_seed(1)):
		return "the second level's drop streams through each shaft are %s" % [drops.keys()]
	return ""


func _first_offer(shafts: ShaftOffer) -> Array[String]:
	var state: RunState = RunState.new(_plan(), shafts)
	state.advance()
	return state.offer()


func test_the_same_spawn_number_rolls_differently_on_two_levels() -> String:
	var hauler: RobotDef = RobotDef.parse_json(FileAccess.get_file_as_string(HAULER_FILE))
	if hauler.error != "" or hauler.components.is_empty():
		return "the hauler file has no drops to roll: %s" % hauler.error
	var plan: RunPlan = _plan()
	var first: Array[String] = _rolls(hauler, plan.drop_seed(0), 12)
	var second: Array[String] = _rolls(hauler, plan.drop_seed(1), 12)
	if first == _rolls(hauler, plan.drop_seed(0), 12) and first != second:
		return ""
	return "spawn numbers 0 to 11 roll %s on level 1 and %s on level 2" % [first, second]


func test_a_run_level_session_rolls_from_its_level_stream() -> String:
	var level_start: LevelStart = _level_start()
	var expected: int = level_start.run.state.plan.drop_seed(0)
	if level_start.run_drop_seed(level_start.source) != expected:
		return "the run's level asks for %d, not %d" % [level_start.run_drop_seed(level_start.source), expected]
	if level_start.run_drop_seed("seed:31") != LevelStart.SINGLE_LEVEL_SEED:
		return "a level the run is not flying asks for %d" % level_start.run_drop_seed("seed:31")
	var world: Node3D = Node3D.new()
	var session: LocalSession = level_start.session_for(world, level_start.source, null)
	var alone: LocalSession = LevelStart.level_session(world, level_start.source, null)
	world.free()
	if session == null or alone == null:
		return "the run's level could not be built"
	if session.sim.run_seed != expected or session.replay.run_seed != expected:
		return "the run's level session has run seed %d, its replay %d, not %d" % [
			session.sim.run_seed, session.replay.run_seed, expected]
	if alone.sim.run_seed != LevelStart.SINGLE_LEVEL_SEED:
		return "the level flown alone has run seed %d" % alone.sim.run_seed
	if not session.replay.to_text().contains("\nseed %d\n" % expected):
		return "the replay header does not carry seed %d" % expected
	return ""


## The bot flies the run's first level with drops on; its replay, read back
## from text, flies to the live hash twice, with the same drops.
func test_a_run_level_replays_its_drops_to_the_same_hash() -> String:
	var level_start: LevelStart = _level_start()
	var source: EscapeSweep.BotSource = EscapeSweep.BotSource.new()
	var world: Node3D = Node3D.new()
	var session: LocalSession = level_start.session_for(world, level_start.source, source)
	world.free()
	if session == null or session.sim.component_rules == null:
		return "the run's level was built without drops"
	source.bot = BotPilot.new(session.sim, 0, LevelSwitch.load_level(level_start.source))
	var sim: Sim = session.sim
	var dropped: int = 0
	while sim.outcome() == ExitRule.Outcome.RUNNING and sim.ships[0].hull > 0.0 \
			and sim.tick < EscapeSweep.TICK_LIMIT:
		var before: int = sim.robots.size()
		session.advance(ShipState.TICK_DT)
		if sim.robots.size() < before:
			dropped += 1
	if dropped == 0:
		return "the bot destroyed no robot in %d ticks" % sim.tick
	var text: String = session.replay.to_text()
	var hashes: Array[int] = []
	for i: int in 2:
		var read: Replay = Replay.from_text(text)
		if read.error != "":
			return read.error
		var replayed: Sim = read.run()
		if replayed == null:
			return read.run_error
		if replayed.run_seed != sim.run_seed or replayed.collected != sim.collected:
			return "read back, run seed %d collected %s; live %d collected %s" % [replayed.run_seed,
				replayed.collected, sim.run_seed, sim.collected]
		hashes.append(replayed.state_hash())
	if hashes[0] != sim.state_hash() or hashes[1] != sim.state_hash():
		return "the replay flies to %s, live %d" % [hashes, sim.state_hash()]
	return ""
