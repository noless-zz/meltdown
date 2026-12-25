extends RefCounted

## A co-op level has the robots `data/run/coop.json` gives its number of ships
## (#3019, COOP-1, MP-2, ARC-2, ARC-4): in every shaft of a run and in a launch
## outside one, on a headset and on the dedicated server, with the hull scaled
## once. The count travels in the level's source. No network here;
## `test_coop_flow_ships.gd` flies teams of two and four.

const RUN_SEED: int = 2391


func test_the_ships_travel_in_the_source() -> String:
	var source: String = SeedSource.write(42, 1.5, 3, 4)
	if source != "seed:42:depth=3:ships=4:robots=1.5":
		return "the source is %s" % source
	if SeedSource.seed_of(source) != 42 or SeedSource.robot_scale_of(source) != 1.5 or SeedSource.depth_of(source) != 3 \
			or SeedSource.ships_of(source) != 4:
		return "%s does not read back" % source
	if LevelStart.shown_level(source) != PackedStringArray(["42", ""]):
		return "the status panel names it %s" % LevelStart.shown_level(source)
	for alone: String in ["seed:42", "seed:42:depth=2", "seed:42:depth=2:robots=1.3", "seed:42:robots=1.3"]:
		if SeedSource.for_ships(alone, 1) != alone or SeedSource.ships_of(alone) != 1:
			return "%s is %s for one ship" % [alone, SeedSource.for_ships(alone, 1)]
		if SeedSource.for_ships(SeedSource.for_ships(alone, 3), 1) != alone:
			return "%s changes on its way through three ships" % alone
	for bad: String in ["seed:x", "seed:42:depth=0", "seed:42:robots=x"]:
		if SeedSource.for_ships(bad, 2) != bad:
			return "%s was made into %s" % [bad, SeedSource.for_ships(bad, 2)]
	return ""


func test_a_bad_ship_count_is_not_flown() -> String:
	for source: String in ["seed:42:ships=", "seed:42:ships=0", "seed:42:ships=5", "seed:42:ships=-2", "seed:42:ships=x"]:
		if SeedSource.ships_of(source) != -1 or LevelSwitch.load_level(source) != null:
			return "%s built a level" % source
	return ""


func test_every_shaft_gives_the_files_robots_for_its_ships() -> String:
	var kinds: Array[String] = CoopRun.new(RUN_SEED, true).escape_for_choice({})
	for kind: String in kinds:
		var run: CoopRun = CoopRun.new(RUN_SEED, true)
		run.escape_for_choice({})
		if not run.choose(kind):
			return "%s could not be chosen" % kind
		for players: int in range(1, CoopScaling.MAX_SHIPS + 1):
			var flight: CoopFlight = _flight(run, players)
			var sim: Sim = _sim(flight)
			var problem: String = "no level" if sim == null else CoopLevelMatch.robots_problem(flight, sim)
			if problem != "":
				return "%s with %d players: %s" % [kind, players, problem]
	return ""


func test_one_ship_flies_the_solo_level() -> String:
	var run: CoopRun = CoopRun.new(RUN_SEED, true)
	var flight: CoopFlight = _flight(run, 1)
	if flight.level_path() != run.level_source():
		return "one ship flies %s, the solo run %s" % [flight.level_path(), run.level_source()]
	var alone: LocalSession = LocalSession.for_level(LevelSwitch.load_level(run.level_source()))
	var robots: Array = [alone.sim, _sim(flight)].map(func(sim: Sim) -> Array:
		return sim.robots.map(func(robot: RobotState) -> int: return robot.state_hash()))
	return "" if robots[0] == robots[1] else "one ship meets other robots than the solo run"


func test_the_server_scales_its_level_for_its_players() -> String:
	for players: int in range(1, CoopScaling.MAX_SHIPS + 1):
		var launched: ServerMain = ServerMain.new()
		var options: ServerOptions = ServerOptions.parse(
			PackedStringArray(["--host", "--seed", "9", "--players", str(players)]))
		options.port = 0
		launched.start(options, "build", "127.0.0.1")
		if launched.server == null:
			return "the server did not start: %s" % [launched.log_lines]
		var problem: String = CoopLevelMatch.robots_of(launched.server.host.sim, 9, 1.0, 1, players)
		launched.server.stop()
		if problem != "":
			return "--players %d: %s" % [players, problem]
	return ""


## The host's flight of `run`'s current level, launched with `players` ships.
static func _flight(run: CoopRun, players: int) -> CoopFlight:
	var flight: CoopFlight = CoopFlight.new()
	flight.run_seed = RUN_SEED
	flight.level_seed = run.state.current_level_seed()
	flight.coop_run = run
	for player: int in players:
		flight.ships.append(AcceptanceCoopRunPair._ship())
	return flight


static func _sim(flight: CoopFlight) -> Sim:
	var header: Replay = flight.level_terms().header(flight._host_launch(), [])
	return null if header == null else header.run()
