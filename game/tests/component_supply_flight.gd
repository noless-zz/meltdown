extends RefCounted

## Flies the bot through whole runs with component drops on, wired as the game
## wires a run level, and records what each run banks (#1655, CRF-1, CRF-2,
## CRF-7). `bot_run_sweep.gd` flies runs with no run rules, so its robots drop
## nothing; here each level gets `RunLevelRules` exactly as `level_start.gd`
## gives them (the chosen shaft's tier weights and alarm, the level's run depth,
## no crew), and the session is built with the level's drop stream as its run
## seed (`RunPlan.drop_seed`, #1697), as the game builds it.
## The bot chases the reactor, not the drops, so it takes only what lies on its
## path: what it banks is a floor for a player who goes after them, and
## `dropped` says how much more lay on the floor of the robots it destroyed.

const EscapeSweep := preload("res://tests/bot_escape_sweep.gd")
const Levels := preload("res://tests/bot_sweep_levels.gd")
const RUN_FILE: String = "res://data/run/run.json"
## The shafts as they were before #1837 (three kinds), with no shaft into the
## first level, so gate G4's pinned run, the sweeps and the supply target keep
## judging the runs they were measured on; moving the tools to the shipped
## shafts is #1911.
const SHAFTS_FILE: String = "res://tests/fixtures/shafts_three_kinds.json"


## How one level went with drops on.
class LevelSupply extends RefCounted:
	var escaped: bool = false
	## The sim's `collected` where the flight stopped: what an escape banks.
	var collected: Dictionary[String, int] = {}
	## Everything the destroyed robots dropped, taken or not, by kind; the
	## reactor's grant and repair kinds left out.
	var dropped: Dictionary[String, int] = {}
	var spawned: int = 0
	var destroyed: int = 0


## How one run went: `banked` is the run's `RunState.banked`.
class RunSupply extends RefCounted:
	var run_seed: int = 0
	var won: bool = false
	var levels: int = 0
	var banked: Dictionary[String, int] = {}
	var dropped: Dictionary[String, int] = {}
	var spawned: int = 0
	var destroyed: int = 0
	var error: String = ""


## The bot flies `level` (run depth `depth`) with the run rules of a level
## reached with `reward` tier weights and `alarm_risk`, in `tuning`, rolling
## drops from stream `drop_seed`.
static func fly_level(level: LevelDef, depth: int, reward: Array[float], alarm_risk: float,
		tuning: ShipTuning, drop_seed: int = 0) -> LevelSupply:
	var result: LevelSupply = LevelSupply.new()
	if level.error != "" or level.reactor == null:
		return result
	var rules: RunLevelRules = RunLevelRules.load_files(RunLevelRules.COMPONENTS_DIR,
			RunLevelRules.RESCUE_FILE, reward, RunLevelRules.ALARM_FILE, alarm_risk, null, depth)
	var source: EscapeSweep.BotSource = EscapeSweep.BotSource.new()
	# The level's drop stream, as `level_start.gd` builds a run level's session.
	var session: LocalSession = LocalSession.for_level(level, drop_seed, source, tuning)
	rules.install(session, level)
	source.bot = BotPilot.new(session.sim, 0, level)
	var sim: Sim = session.sim
	result.spawned = sim.robots.size()
	while sim.outcome() == ExitRule.Outcome.RUNNING and sim.ships[0].hull > 0.0 \
			and sim.tick < EscapeSweep.TICK_LIMIT:
		var before: Array[RobotState] = sim.robots.duplicate()
		session.advance(ShipState.TICK_DT)
		if sim.robots.size() < before.size():
			_note_drops(before, sim, result.dropped)
	result.escaped = sim.outcome() == ExitRule.Outcome.ESCAPED
	result.destroyed = result.spawned - sim.robots.size()
	for kind: String in sim.collected:
		result.collected[kind] = int(sim.collected[kind])
	return result


## Adds to `into` what each robot of `before` that left `sim` this tick
## dropped, rolled again with the core's own roll, so it is the same items;
## repair kinds are left out, since they are never banked.
static func _note_drops(before: Array[RobotState], sim: Sim, into: Dictionary[String, int]) -> void:
	if sim.component_rules == null:
		return
	for robot: RobotState in before:
		if sim.robots.has(robot):
			continue
		var serial: int = sim.robot_serials.get(robot, -1)
		for item: ComponentItem in ComponentPickup.roll(robot.def, sim.run_seed, serial,
				robot.position, sim.component_rules):
			if not sim.component_rules.repairs.has(item.kind_id):
				into[item.kind_id] = into.get(item.kind_id, 0) + item.count


## Finished runs a player has behind the run at `index` (0-based) of a sweep
## (#1933, RUN-1): the sweep walks the run lengths a player flies along the
## depth curve of `run_text`, from the first won run (`first_levels`) up to the
## first run at `cap`, then starts that walk again. So every length a player
## meets on the way up is judged, the short first run as often as the capped
## one, and the target is not met by long runs hiding a bare first one. 0 when
## the text is refused, which `fly_run` then reports.
static func finished_runs_at(index: int, run_text: String) -> int:
	var plan: RunPlan = RunPlan.build(0, run_text, 0)
	if plan.error != "":
		return 0
	var steps: int = 0
	while plan.levels_for(steps) < plan.cap and steps < 2 * RunPlan.MOST_LEVELS:
		steps += 1
	return posmod(index, steps + 1)


## Flies run `run_seed`, the run after `finished_runs` finished ones, through
## `fly(level_seed, depth, robot_scale, reward, alarm_risk, drop_seed) ->
## LevelSupply`, taking the first shaft offered each time as the run sweep does.
static func fly_run(run_seed: int, run_text: String, finished_runs: int, shafts: ShaftOffer,
		fly: Callable) -> RunSupply:
	var result: RunSupply = RunSupply.new()
	result.run_seed = run_seed
	var plan: RunPlan = RunPlan.build(run_seed, run_text, finished_runs)
	if plan.error != "":
		result.error = "run.json: %s" % plan.error
		return result
	var state: RunState = RunState.new(plan, shafts, null, RunState.NO_FIRST_SHAFT)
	while not state.is_over():
		if state.needs_choice():
			state.choose(state.offer()[0])
		var flown: LevelSupply = fly.call(state.current_level_seed(), state.current_depth(),
				float(state.current_risk()["robot_count"]), state.current_reward(),
				float(state.current_risk()["alarm"]), state.current_drop_seed())
		result.levels += 1
		result.spawned += flown.spawned
		result.destroyed += flown.destroyed
		for kind: String in flown.dropped:
			result.dropped[kind] = result.dropped.get(kind, 0) + flown.dropped[kind]
		if flown.escaped:
			state.advance(flown.collected)
		else:
			state.lose()
	result.won = state.won
	for kind: String in state.banked:
		result.banked[kind] = state.banked[kind]
	return result


## The sweep's `fly`: the bot flies each level built as the run sweep builds it.
static func bot_flies(levels: Levels) -> Callable:
	return func(level_seed: int, depth: int, robot_scale: float, reward: Array[float],
			alarm_risk: float, drop_seed: int) -> LevelSupply:
		var level: LevelDef = levels.level_of(levels.generate(level_seed), robot_scale, depth)
		return fly_level(level, depth, reward, alarm_risk, levels.tuning, drop_seed)


## Run seeds `first_seed` to `first_seed + count - 1`, each as long as
## `finished_runs_at` makes it, flown by `fly`, or by the bot when `fly` is not
## valid. Returns the runs and "errors".
static func sweep(first_seed: int, count: int, fly: Callable = Callable()) -> Dictionary:
	var result: Dictionary = {"runs": [] as Array[RunSupply], "errors": [] as Array[String]}
	var shafts: ShaftOffer = ShaftOffer.build(FileAccess.get_file_as_string(SHAFTS_FILE))
	if shafts.error != "":
		result["errors"].append("shafts.json: %s" % shafts.error)
		return result
	if not fly.is_valid():
		var levels: Levels = Levels.new(true, true)
		var broken: String = levels.broken()
		if broken != "":
			result["errors"].append(broken)
			return result
		fly = bot_flies(levels)
	var run_text: String = FileAccess.get_file_as_string(RUN_FILE)
	for run_seed: int in range(first_seed, first_seed + count):
		var flown: RunSupply = fly_run(run_seed, run_text,
				finished_runs_at(run_seed - first_seed, run_text), shafts, fly)
		if flown.error != "":
			result["errors"].append("run seed %d: %s" % [run_seed, flown.error])
		else:
			result["runs"].append(flown)
	return result
