extends SceneTree

## Flies a team of one to four bot pilots over generated levels and sums up how
## often the team gets out (#3021, COOP-1, COOP-4), so the factors in
## `data/run/coop.json` can be judged on numbers. All bots fly in one
## simulation, without a network:
##
##     godot --headless --path game -s res://tests/bot_team_sweep.gd -- --ships=4 --seeds=100
##
## Options: `--ships=N` (1 to 4, default 1), `--seeds=N` (default 100),
## `--first=S` (first level seed, default 1), `--shaft-scale=X` (default 1.0),
## which multiplies the robot count as a shaft's `risk.robot_count` does, and
## `--depth=N` (1 to the `cap` of `data/run/run.json`, default 1), the run depth
## whose robot types the levels get, as the game builds them (#3252).
##
## A level has the robots and debris of `bot_escape_sweep.gd --robots --debris`,
## with the robot count and the robots' hulls scaled for the team as COOP-1 asks,
## whether or not the game already builds its co-op levels so. With one ship
## both factors are 1.0 and every flight is that sweep's. Like that sweep it has
## no alarm, miners, components or escape pods.
##
## Prints one line per level no ship escaped, then `MELTDOWN_BOT_TEAM {...}`.
## The sweep reports and does not judge: the exit code is 0 unless a level could
## not be built or an option is wrong: 1 for a wrong depth, 2 for any other.

const EscapeSweep := preload("res://tests/bot_escape_sweep.gd")
const Levels := preload("res://tests/bot_sweep_levels.gd")
const CappedSweep := preload("res://tests/bot_capped_run_sweep.gd")
const LevelResult := preload("res://tests/bot_team_level_result.gd")
const SUMMARY_TAG: String = "MELTDOWN_BOT_TEAM"
const TICK_LIMIT: int = EscapeSweep.TICK_LIMIT


## The level the generator gives for `level_seed` with the robot count for
## `ships` ships in a shaft of `shaft_scale` and the robot types of `depth`.
static func level_for(levels: Levels, coop: CoopScaling, level_seed: int, ships: int,
		shaft_scale: float, depth: int = 1) -> LevelDef:
	return levels.level_of(levels.generate(level_seed), coop.robot_scale(ships, shaft_scale),
			depth, shaft_scale)


## The start of a flight of `level` by `ships` ships, robot hulls scaled for
## them, or null when it takes no such team. The ships start where a co-op
## game's do (`CoopStart`).
static func header_for(level: LevelDef, ships: int, tuning: ShipTuning,
		coop: CoopScaling) -> Replay:
	# The session scales hulls for the one ship it is built with, which is no change.
	var header: Replay = CoopStart.header(LocalSession.for_level(level, 0, null, tuning).replay,
			ships)
	if header != null:
		header.robots = coop.scaled_spawns(header.robots, ships)
	return header


## `ships` bots fly `level` until none is left in it, or until TICK_LIMIT.
static func fly(level_seed: int, level: LevelDef, ships: int, tuning: ShipTuning,
		coop: CoopScaling) -> LevelResult:
	var result: LevelResult = LevelResult.new()
	result.level_seed = level_seed
	result.ships = ships
	if level.error != "":
		return _not_flown(result, "NO_LEVEL", level.error)
	if level.reactor == null:
		return _not_flown(result, "NO_REACTOR", "the generator placed no reactor")
	var header: Replay = header_for(level, ships, tuning, coop)
	if header == null:
		return _not_flown(result, "NO_LEVEL", "no start for %d ships" % ships)
	var sim: Sim = header.run()
	if sim == null:
		return _not_flown(result, "NO_LEVEL", header.run_error)
	var bots: Array[BotPilot] = []
	for ship: int in ships:
		bots.append(BotPilot.new(sim, ship, level))
	result.robots = sim.robots.size()
	while sim.outcome() == ExitRule.Outcome.RUNNING and sim.tick < TICK_LIMIT:
		var inputs: Array[ShipInput] = []
		for ship: int in ships:
			# An escaped ship takes no input, so its bot need not think.
			inputs.append(ShipInput.new() if sim.ships[ship].escaped
					else bots[ship].next_input(sim.tick))
		sim.step(inputs)
	result.outcome = ExitRule.Outcome.keys()[sim.outcome()]
	result.tick = sim.tick
	result.state_hash = sim.state_hash()
	result.reactor_destroyed = sim.reactor.destroyed
	for ship: ShipState in sim.ships:
		if ship.escaped:
			result.ships_escaped += 1
		elif ship.is_destroyed():
			result.ships_lost += 1
	var alive: int = 0
	for robot: RobotState in sim.robots:
		if robot.is_alive():
			alive += 1
	result.robots_destroyed = result.robots - alive
	return result


static func _not_flown(result: LevelResult, outcome: String, reason: String) -> LevelResult:
	result.outcome = outcome
	result.reason = reason
	return result


## Level seeds `first_seed` to `first_seed + count - 1` flown by `ships` bots,
## in seed order. `error` names a data file that was rejected, and then nothing
## is flown.
static func run(first_seed: int, count: int, ships: int, shaft_scale: float = 1.0,
		depth: int = 1) -> Dictionary:
	var flights: Array[LevelResult] = []
	var levels: Levels = Levels.new(true, true)
	var coop: CoopScaling = CoopScaling.parse_json(
			FileAccess.get_file_as_string(SeedLevel.COOP_FILE))
	var error: String = levels.broken()
	if error == "" and coop.error != "":
		error = "coop.json: %s" % coop.error
	if error == "":
		for level_seed: int in range(first_seed, first_seed + count):
			var level: LevelDef = level_for(levels, coop, level_seed, ships, shaft_scale, depth)
			flights.append(fly(level_seed, level, ships, levels.tuning, coop))
	return {"flights": flights, "error": error}


## One line per level no ship escaped, in the order given.
static func lost_lines(flights: Array[LevelResult]) -> Array[String]:
	var lines: Array[String] = []
	for flight: LevelResult in flights:
		if not flight.escaped():
			lines.append(flight.line())
	return lines


## The summary line. `robots_per_level` and `median_seconds` are over every level
## flown, lost ones too. `ships_flying` counts ships still in a level at the tick
## limit, so the three ship counts add up to the ships that flew.
static func summary(flights: Array[LevelResult], ships: int, shaft_scale: float,
		depth: int = 1) -> String:
	var flown: int = 0
	var reactors: int = 0
	var escaped: int = 0
	var ships_out: int = 0
	var ships_lost: int = 0
	var ships_flying: int = 0
	var robots: int = 0
	var ticks: Array[int] = []
	for flight: LevelResult in flights:
		if not flight.flown():
			continue
		flown += 1
		reactors += 1 if flight.reactor_destroyed else 0
		escaped += 1 if flight.escaped() else 0
		ships_out += flight.ships_escaped
		ships_lost += flight.ships_lost
		ships_flying += flight.ships_flying()
		robots += flight.robots
		ticks.append(flight.tick)
	return ('%s {"ships":%d,"shaft_scale":%.2f,"depth":%d,"levels":%d,"not_flown":%d,"reactors":%d,'
			+ '"levels_escaped":%d,"ships_escaped":%d,"ships_lost":%d,"ships_flying":%d,'
			+ '"robots_per_level":%.2f,"median_seconds":%.1f}') % [SUMMARY_TAG, ships,
			shaft_scale, depth, flights.size(), flights.size() - flown, reactors, escaped, ships_out,
			ships_lost, ships_flying, float(robots) / maxi(flown, 1),
			median(ticks) * ShipState.TICK_DT]


## The middle value, or the mean of the two middle ones; 0.0 for none.
static func median(values: Array[int]) -> float:
	if values.is_empty():
		return 0.0
	var sorted: Array[int] = values.duplicate()
	sorted.sort()
	var middle: int = sorted.size() / 2
	if sorted.size() % 2 == 1:
		return float(sorted[middle])
	return (sorted[middle - 1] + sorted[middle]) / 2.0


## The options in `arguments`: "ships", "seeds", "first", "shaft-scale" and
## "depth", or "error" naming what is wrong and "exit_code" to end with.
static func parse_options(arguments: PackedStringArray) -> Dictionary:
	var options: Dictionary = {"ships": 1, "seeds": 100, "first": 1, "shaft-scale": 1.0,
			"depth": 1, "error": "", "exit_code": 2}
	for argument: String in arguments:
		var parts: PackedStringArray = argument.trim_prefix("--").split("=")
		var key: String = parts[0]
		if parts.size() == 2 and key in ["ships", "seeds", "first"] and parts[1].is_valid_int():
			options[key] = parts[1].to_int()
		elif parts.size() == 2 and key == "shaft-scale" and parts[1].is_valid_float():
			options[key] = parts[1].to_float()
		elif key == "depth":
			# No whole number is no depth either; 0 is refused below with the range.
			options[key] = parts[1].to_int() if parts.size() == 2 and parts[1].is_valid_int() else 0
		else:
			options["error"] = "unknown option %s; expected --ships=N, --seeds=N, --first=S, --shaft-scale=X or --depth=N" % argument
			return options
	if options["ships"] < 1 or options["ships"] > CoopScaling.MAX_SHIPS:
		options["error"] = "--ships must be 1 to %d" % CoopScaling.MAX_SHIPS
	elif options["seeds"] < 1:
		options["error"] = "--seeds must be at least 1"
	elif options["shaft-scale"] <= 0.0:
		options["error"] = "--shaft-scale must be above 0"
	else:
		options["error"] = depth_error(options["depth"])
		options["exit_code"] = 1
	return options


## Why no level of a run has `depth`, or "" when one has.
static func depth_error(depth: int) -> String:
	var read: Dictionary = CappedSweep.read_cap(
			FileAccess.get_file_as_string(CappedSweep.RunSweep.RUN_FILE))
	if read["error"] != "":
		return read["error"]
	if depth < 1 or depth > int(read["cap"]):
		return "--depth must be a whole number 1 to %d, the cap in run.json" % read["cap"]
	return ""


func _init() -> void:
	var options: Dictionary = parse_options(OS.get_cmdline_user_args())
	if options["error"] != "":
		printerr(options["error"])
		quit(options["exit_code"])
		return
	var result: Dictionary = run(options["first"], options["seeds"], options["ships"],
			options["shaft-scale"], options["depth"])
	if result["error"] != "":
		printerr(result["error"])
		quit(1)
		return
	var flights: Array[LevelResult] = result["flights"]
	for line: String in lost_lines(flights):
		print(line)
	print(summary(flights, options["ships"], options["shaft-scale"], options["depth"]))
	quit(0 if flights.all(func(flight: LevelResult) -> bool: return flight.flown()) else 1)
