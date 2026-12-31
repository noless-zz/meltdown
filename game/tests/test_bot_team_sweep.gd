extends RefCounted

## The team sweep (#3021, COOP-1, COOP-4, DEV-3, ARC-2): with one ship it flies
## the flights of `bot_escape_sweep.gd --robots --debris`; a team's level has the
## robot count and hulls `coop.json` asks for, times the shaft's scale; the same
## team flies the same flight twice; a level counts as escaped when one ship is
## out; and the options are checked. `test_bot_team_sweep_depth.gd` holds `--depth`.

const TeamSweep := preload("res://tests/bot_team_sweep.gd")
const EscapeSweep := preload("res://tests/bot_escape_sweep.gd")
const Levels := preload("res://tests/bot_sweep_levels.gd")
const LevelResult := preload("res://tests/bot_team_level_result.gd")
## Quick to fly. The bot escapes the first two and is shot down on the last.
const ONE_SHIP_SEEDS: Array[int] = [8, 20, 33]
const SCALED_SEED: int = 3
const SHAFT_SCALE: float = 1.5
## A start room, a corridor with a robot in it and a reactor room.
const SMALL_LEVEL: String = """{
	"boxes": [
		{"min": [-10.0, -6.0, -10.0], "max": [10.0, 6.0, 10.0]},
		{"min": [-4.0, -4.0, -60.0], "max": [4.0, 4.0, -6.0]},
		{"min": [-20.0, -10.0, -100.0], "max": [20.0, 10.0, -56.0]}
	],
	"start": {"position": [0.0, 0.0, 0.0], "facing": [0.0, 0.0, -1.0]},
	"robots": [{"id": "drone", "position": [0.0, 0.0, -50.0], "facing": [0.0, 0.0, 1.0]}],
	"reactor": {"position": [0, 0, -85], "radius": 2, "hull": 40, "meltdown_seconds": %s}
}"""


static func _coop() -> CoopScaling:
	return CoopScaling.parse_json(FileAccess.get_file_as_string(SeedLevel.COOP_FILE))


static func _fly_small(ships: int, meltdown_seconds: String) -> LevelResult:
	return TeamSweep.fly(1, LevelDef.parse_json(SMALL_LEVEL % meltdown_seconds), ships,
			LocalSession.load_tuning(Levels.SHIP_TUNING_PATH), _coop())


static func _result(level_seed: int, outcome: String, ships_escaped: int, ships_lost: int,
		tick: int, robots: int) -> LevelResult:
	var result: LevelResult = LevelResult.new()
	result.level_seed = level_seed
	result.outcome = outcome
	result.reactor_destroyed = ships_escaped > 0
	result.ships = 3
	result.ships_escaped = ships_escaped
	result.ships_lost = ships_lost
	result.tick = tick
	result.robots = robots
	return result


func test_one_ship_flies_the_escape_sweeps_flights() -> String:
	for level_seed: int in ONE_SHIP_SEEDS:
		var alone: EscapeSweep.SeedResult = EscapeSweep.flown_once(level_seed, true, true)
		var result: Dictionary = TeamSweep.run(level_seed, 1, 1)
		if result["error"] != "":
			return result["error"]
		var team: LevelResult = result["flights"][0]
		var got: Array = [team.outcome, team.tick, team.state_hash, team.reactor_destroyed,
				team.escaped(), team.ships_lost == 1, team.robots_destroyed]
		var expected: Array = [alone.outcome, alone.tick, alone.state_hash, alone.cleared,
				alone.escaped, alone.destroyed, alone.robots_destroyed]
		if got != expected:
			return "seed %d: %s, the escape sweep has %s" % [level_seed, got, expected]
	return ""


func test_a_teams_level_has_the_robots_coop_1_asks_for() -> String:
	var levels: Levels = Levels.new(true, true)
	var coop: CoopScaling = _coop()
	var alone: int = TeamSweep.level_for(levels, coop, SCALED_SEED, 1, 1.0).robots.spawns.size()
	for ships: int in range(1, CoopScaling.MAX_SHIPS + 1):
		var level: LevelDef = TeamSweep.level_for(levels, coop, SCALED_SEED, ships, SHAFT_SCALE)
		var direct: LevelDef = levels.level_of(levels.generate(SCALED_SEED),
				SHAFT_SCALE * coop.count_factor(ships), 1, SHAFT_SCALE)
		if level.robots.spawns.size() != direct.robots.spawns.size():
			return "%d ships: %d robots, expected %d" % [ships, level.robots.spawns.size(),
					direct.robots.spawns.size()]
		if level.robots.spawns.size() <= alone:
			return "%d ships in a busy shaft meet no more robots than one ship" % ships
		var sim: Sim = TeamSweep.header_for(level, ships, levels.tuning, coop).run()
		if sim.ships.size() != ships or sim.robots.size() != level.robots.spawns.size():
			return "%d ships and %d robots start" % [sim.ships.size(), sim.robots.size()]
		var plain: Array[RobotSpawn] = SpawnLoader.resolve_list(level.robots, "plain",
				SpawnLoader.ROBOT_DIR, SpawnLoader.ROBOT_WEAPON_DIR)
		for index: int in sim.robots.size():
			var expected: float = coop.scaled_hull(plain[index].def.hull, ships)
			if sim.robots[index].hull != expected:
				return "%d ships: robot %d has hull %s, expected %s" % [ships, index,
						sim.robots[index].hull, expected]
	return ""


func test_a_team_flies_together_and_the_same_way_twice() -> String:
	var first: LevelResult = _fly_small(3, "60")
	if first.outcome != "ESCAPED" or first.ships_escaped != 3 or first.ships_lost != 0:
		return "three ships in an easy level: %s, %d escaped" % [first.line(), first.ships_escaped]
	if not first.reactor_destroyed or first.robots != 1:
		return "the reactor stands or the robot is missing: %s" % first.line()
	var second: LevelResult = _fly_small(3, "60")
	if second.state_hash != first.state_hash or second.line() != first.line():
		return "%s, then %s" % [first.line(), second.line()]
	return ""


func test_a_countdown_too_short_loses_every_ship() -> String:
	var flown: LevelResult = _fly_small(2, "0.5")
	if not flown.reactor_destroyed or flown.outcome != "LOST" or flown.escaped():
		return "expected a lost level: %s" % flown.line()
	if flown.ships_lost != 2 or flown.ships_flying() != 0:
		return "%d ships lost, %d flying" % [flown.ships_lost, flown.ships_flying()]
	return ""


func test_one_ship_out_is_a_level_escaped() -> String:
	var flights: Array[LevelResult] = [_result(1, "ESCAPED", 1, 2, 600, 6),
			_result(2, "LOST", 0, 3, 1200, 9), _result(3, "ESCAPED", 3, 0, 3000, 6),
			_result(4, "RUNNING", 0, 1, TeamSweep.TICK_LIMIT, 7)]
	var missing: LevelResult = _result(5, "NO_LEVEL", 0, 0, 0, 0)
	missing.reason = "no room"
	flights.append(missing)
	var line: String = TeamSweep.summary(flights, 3, 1.5, 7)
	var expected: String = 'MELTDOWN_BOT_TEAM {"ships":3,"shaft_scale":1.50,"depth":7,"levels":5,"not_flown":1,"reactors":2,"levels_escaped":2,"ships_escaped":4,"ships_lost":6,"ships_flying":2,"robots_per_level":7.00,"median_seconds":35.0}'
	if line != expected:
		return "%s, expected %s" % [line, expected]
	var lost: Array[String] = TeamSweep.lost_lines(flights)
	if lost.size() != 3 or not lost[0].begins_with("seed 2: LOST at tick 1200: ") \
			or not lost[1].begins_with("seed 4: ") or lost[2] != "seed 5: NO_LEVEL: no room":
		return "lost lines %s" % [lost]
	return ""


func test_a_level_that_cannot_be_built_is_not_flown() -> String:
	var result: Dictionary = TeamSweep.run(SCALED_SEED, 1, 2, RobotPlan.MAX_ROBOT_SCALE + 1.0)
	var flight: LevelResult = result["flights"][0]
	if flight.flown() or not flight.line().contains("robot_scale"):
		return "a shaft scale over the limit gave %s" % flight.line()
	return ""


func test_options() -> String:
	var plain: Dictionary = TeamSweep.parse_options(PackedStringArray([]))
	if plain["error"] != "" or plain["ships"] != 1 or plain["shaft-scale"] != 1.0:
		return "no options parsed as %s" % [plain]
	var given: Dictionary = TeamSweep.parse_options(PackedStringArray(["--ships=4", "--seeds=7",
			"--first=20", "--shaft-scale=1.5"]))
	if given["error"] != "" or given["ships"] != 4 or given["seeds"] != 7 \
			or given["first"] != 20 or given["shaft-scale"] != 1.5:
		return "options parsed as %s" % [given]
	for bad: String in ["--ships=0", "--ships=5", "--ships=two", "--seeds=0", "--shaft-scale=0",
			"--shaft-scale=nan", "--robots"]:
		if TeamSweep.parse_options(PackedStringArray([bad]))["error"] == "":
			return "%s was accepted" % bad
	return ""
