extends RefCounted

## `--depth` of the team sweep (#3252, COOP-1, RUN-1): a team's level at a depth
## is the one the game builds (`SeedLevel`), Wardens come from depth 2 on, and a
## depth no run has is refused with exit code 1.

const TeamSweep := preload("res://tests/bot_team_sweep.gd")
const Levels := preload("res://tests/bot_sweep_levels.gd")
const LevelResult := preload("res://tests/bot_team_level_result.gd")
const WARDEN: String = "warden"
## The level seeds built (from 1), and the depths of them that may have a Warden.
const SEEDS: int = 6
const DEEP: Array[int] = [2, 7]
## Quick to fly, and with a Warden from depth 2 on.
const SHORT_SEED: int = 20
const SHAFT_SCALE: float = 1.5
const SHIPS: int = 3


static func _coop() -> CoopScaling:
	return CoopScaling.parse_json(FileAccess.get_file_as_string(SeedLevel.COOP_FILE))


static func _robot_ids(level: LevelDef) -> Array[String]:
	var ids: Array[String] = []
	for spawn: RobotSpawn in level.robots.spawns:
		ids.append(spawn.id)
	return ids


## The start of a flight as the replay writes it: walls, start, robots, reactor and debris.
func test_a_teams_level_at_a_depth_is_the_games() -> String:
	var levels: Levels = Levels.new(true, true)
	var game: SeedLevel = SeedLevel.load_inputs()
	var coop: CoopScaling = _coop()
	for level_seed: int in [1, 3]:
		for depth: int in [1, 2, 7]:
			for ships: int in [1, SHIPS]:
				var swept: LevelDef = TeamSweep.level_for(levels, coop, level_seed, ships,
						SHAFT_SCALE, depth)
				var flown: LevelDef = game.level_of(game.generate(level_seed), SHAFT_SCALE, depth, ships)
				var got: Replay = TeamSweep.header_for(swept, ships, levels.tuning, coop)
				var expected: Replay = TeamSweep.header_for(flown, ships, levels.tuning, coop)
				if got == null or expected == null or got.robots.is_empty():
					return "seed %d, depth %d, %d ships: no start" % [level_seed, depth, ships]
				if got.to_text() != expected.to_text() or swept.box_modules != flown.box_modules:
					return "seed %d, depth %d, %d ships: robots %s, the game places %s" % [level_seed,
							depth, ships, _robot_ids(swept), _robot_ids(flown)]
	return ""


func test_wardens_come_from_depth_two_on() -> String:
	var levels: Levels = Levels.new(true, true)
	var coop: CoopScaling = _coop()
	var found: Dictionary[int, int] = {1: 0, 2: 0, 7: 0}
	for level_seed: int in range(1, SEEDS + 1):
		for depth: int in found:
			var level: LevelDef = TeamSweep.level_for(levels, coop, level_seed, SHIPS, SHAFT_SCALE, depth)
			found[depth] += _robot_ids(level).count(WARDEN)
	if found[1] != 0:
		return "%d Wardens at depth 1" % found[1]
	for depth: int in DEEP:
		if found[depth] == 0:
			return "no Warden in %d levels at depth %d" % [SEEDS, depth]
	return ""


## `run` hands the depth on: a level with a Warden in it at depth 2 flies
## another flight than at depth 1.
func test_a_flight_has_the_robots_of_its_depth() -> String:
	var flown: Array[String] = []
	for depth: int in [1, 2]:
		var result: Dictionary = TeamSweep.run(SHORT_SEED, 1, 1, 1.0, depth)
		if result["error"] != "":
			return result["error"]
		var flight: LevelResult = result["flights"][0]
		if not flight.flown():
			return "depth %d: %s" % [depth, flight.line()]
		flown.append("%d %s" % [flight.state_hash, flight.line()])
	if flown[0] == flown[1]:
		return "depth 2 flew the flight of depth 1: %s" % flown[0]
	return ""


func test_a_depth_no_run_has_is_refused() -> String:
	var cap: int = RunPlan.build(0, FileAccess.get_file_as_string("res://data/run/run.json")).cap
	var plain: Dictionary = TeamSweep.parse_options(PackedStringArray([]))
	if plain["error"] != "" or plain["depth"] != 1:
		return "no options parsed as %s" % [plain]
	for depth: int in [1, cap]:
		var given: Dictionary = TeamSweep.parse_options(PackedStringArray(["--depth=%d" % depth]))
		if given["error"] != "" or given["depth"] != depth:
			return "--depth=%d parsed as %s" % [depth, given]
	for bad: String in ["--depth=0", "--depth=-1", "--depth=%d" % (cap + 1), "--depth=two",
			"--depth=2.5", "--depth=", "--depth"]:
		var refused: Dictionary = TeamSweep.parse_options(PackedStringArray([bad]))
		if not refused["error"].contains("--depth must be") or refused["exit_code"] != 1:
			return "%s parsed as %s" % [bad, refused]
	if TeamSweep.parse_options(PackedStringArray(["--ships=9"]))["exit_code"] != 2:
		return "a wrong ship count no longer ends with exit code 2"
	return ""


func test_a_wrong_depth_ends_the_sweep_with_exit_code_1() -> String:
	var ended: Array = _sweep(["--depth=99", "--seeds=1"])
	var said: String = ended[1]
	if ended[0] != 1 or not said.contains("--depth must be") or said.contains(TeamSweep.SUMMARY_TAG):
		return "exit code %d: %s" % [ended[0], said.right(300)]
	return ""


func test_the_command_line_flies_the_depth_it_names() -> String:
	var flights: Array[LevelResult] = TeamSweep.run(SHORT_SEED, 1, 1, 1.0, 2)["flights"]
	var expected: String = TeamSweep.summary(flights, 1, 1.0, 2)
	var ended: Array = _sweep(["--first=%d" % SHORT_SEED, "--seeds=1", "--depth=2"])
	var said: String = ended[1]
	if ended[0] != 0 or not said.contains(expected):
		return "exit code %d: %s, expected %s" % [ended[0], said.right(300), expected]
	return ""


## The exit code and the words of the sweep started with `options`, as a person starts it.
static func _sweep(options: PackedStringArray) -> Array:
	var arguments: PackedStringArray = PackedStringArray(["--headless", "--path",
			ProjectSettings.globalize_path("res://"), "-s", "res://tests/bot_team_sweep.gd", "--"])
	arguments.append_array(options)
	var output: Array = []
	var code: int = OS.execute(OS.get_executable_path(), arguments, output, true)
	return [code, "".join(PackedStringArray(output))]
