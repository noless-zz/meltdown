extends RefCounted

## A launch that names a later level of the team's run (#3207, RUN-8, MP-1, MP-11,
## ARC-2), without a game: what the message carries, the run a joiner builds from
## it, and the joiner who cannot. The flights are in `test_coop_run_relaunch_flight`.

const TEAM_SEED: int = 3207
const LEVELS: int = 5
const PATH: String = "user://t3207_coop_run.json"


func test_the_launch_carries_the_level_and_its_shafts() -> String:
	for depth: int in range(1, LEVELS + 1):
		var sent: CoopLaunch = _launch(depth)
		sent.game_port = 40123
		var message: Dictionary = CoopLobbyMessages.decode(CoopLobbyMessages.encode_launch(sent))
		if message.has("error"):
			return "level %d: %s" % [depth, message["error"]]
		var got: CoopLaunch = message["launch"]
		if got.start_index != depth - 1 or got.start_shafts.size() != (depth if depth > 1 else 0) \
				or got.start_shafts != sent.start_shafts:
			return "level %d arrived as index %d through %s" % [depth, got.start_index, got.start_shafts]
		if got.ships != sent.ships or got.levels != LEVELS or got.game_port != 40123 or got.level_seed != sent.level_seed:
			return "level %d: the rest of the launch did not arrive" % depth
		var moved: CoopLaunch = got.for_level(5, 6)
		if moved.start_index != got.start_index or moved.start_shafts != got.start_shafts:
			return "the launch forgot where it started on a later level"
	return ""


func test_a_launch_with_the_wrong_number_of_shafts_is_not_read() -> String:
	for wrong: Array in [[2, 2], [2, 4], [0, 1], [2, 0]]:
		var launch: CoopLaunch = _launch(1)
		launch.start_index = wrong[0]
		launch.start_shafts.resize(wrong[1])
		launch.start_shafts.fill("steady")
		if not CoopLobbyMessages.decode(CoopLobbyMessages.encode_launch(launch)).has("error"):
			return "index %d with %d shafts was read" % wrong
	return ""


## A build from before this would misread the launch, so it must not get that far.
func test_an_older_build_is_refused_with_words() -> String:
	var old: PackedByteArray = CoopLobbyMessages.encode_join("Noa", "tuning {}")
	old[1] = 7
	return "" if str(CoopLobbyMessages.decode(old).get("error", "")).contains("version") else "version 7 was let in"


func test_a_joiner_builds_the_hosts_run_at_every_level() -> String:
	for depth: int in range(1, LEVELS + 1):
		var host: CoopRun = _run_at(depth)
		var launch: CoopLaunch = _launch(depth)
		if CoopRunRelaunch.refusal(launch) != "":
			return "level %d was refused: %s" % [depth, CoopRunRelaunch.refusal(launch)]
		var joiner: CoopFlight = CoopFlight.joining(launch, "127.0.0.1", [])
		var hosting: CoopFlight = CoopFlight.new()
		hosting.ships = launch.ships.duplicate()
		var problem: String = CoopRunRelaunch.start(hosting, host)
		if problem != "":
			return problem
		var mine: CoopLevelTerms = joiner.level_terms()
		var theirs: CoopLevelTerms = hosting.level_terms()
		if joiner.coop_run == null or joiner.coop_run.is_host or joiner.level_index != depth - 1:
			return "level %d: the joiner flies index %d, run %s" % [depth, joiner.level_index, joiner.coop_run]
		if mine.depth != depth or [mine.source, mine.drop_seed, mine.tier_weights, mine.alarm_scale] \
				!= [theirs.source, theirs.drop_seed, theirs.tier_weights, theirs.alarm_scale]:
			return "level %d: the joiner flies %s, the host %s" % [depth, mine.source, theirs.source]
		if joiner.coop_run.state.state_hash() != host.state.state_hash() or joiner.coop_run.awaits_choice():
			return "level %d: the joiner's run stands elsewhere" % depth
	return ""


## The solo rule (#3207 criterion 3): no vote before the launch, so the first shaft offered.
func test_a_choice_still_due_takes_the_first_shaft_offered() -> String:
	var store: CoopRunSaveStore = CoopRunSaveStore.new(PATH)
	var evening: CoopRun = _run_at(2)
	var offered: Array[String] = evening.escape_for_choice({})
	CoopRunKeep.save(evening, store)
	var run: CoopRun = CoopRunKeep.rebuild(store)
	store.discard()
	var flight: CoopFlight = CoopFlight.new()
	var problem: String = CoopRunRelaunch.start(flight, run)
	if problem != "" or run.state.current_shaft() != offered[0] or flight.level_index != 2:
		return "%s: level index %d through %s, offered %s" % [problem, flight.level_index, run.state.current_shaft(), offered]
	if not run.start_counted:
		return "the host's start would be counted a second time"
	# A shaft taken before the launch stands.
	var chosen: CoopRun = _run_at(2)
	chosen.escape_for_choice({})
	chosen.choose(offered[1])
	CoopRunRelaunch.start(flight, chosen)
	return "" if flight.level_seed == chosen.state.current_level_seed() and chosen.state.current_shaft() == offered[1] \
		else "the shaft already taken was changed"


func test_only_a_hosts_run_that_goes_on_can_be_flown_on() -> String:
	var over: CoopRun = _run_at(2)
	over.state.lose()
	for run: CoopRun in [null, CoopRun.new(TEAM_SEED, false, LEVELS), over]:
		var flight: CoopFlight = CoopFlight.new()
		if CoopRunRelaunch.start(flight, run) == "" or flight.coop_run != null:
			return "a run that cannot be flown on was started"
	return ""


## Another plan, another offer or another level: never flown, always said.
func test_a_run_that_does_not_fit_is_refused() -> String:
	var wrong: Dictionary[String, Callable] = {
		"another seed": func(launch: CoopLaunch) -> void: launch.level_seed += 1,
		"a shaft not offered": func(launch: CoopLaunch) -> void: launch.start_shafts[2] = "no_such_shaft",
		"a first shaft not offered": func(launch: CoopLaunch) -> void: launch.start_shafts[0] = "no_such_shaft",
		"no shaft": func(launch: CoopLaunch) -> void: launch.start_shafts[1] = "",
		"too few shafts": func(launch: CoopLaunch) -> void: launch.start_shafts.pop_back(),
		"no run": func(launch: CoopLaunch) -> void: launch.levels = 0,
		"past the end": func(launch: CoopLaunch) -> void: launch.levels = 2,
	}
	for name: String in wrong:
		var launch: CoopLaunch = _launch(3)
		wrong[name].call(launch)
		if CoopRunRelaunch.refusal(launch) == "":
			return "%s was not refused" % name
	return ""


func test_a_joiner_who_cannot_fly_on_reads_why_at_the_base() -> String:
	var length: GDScript = load("res://tests/test_coop_run_length.gd")
	var host: CoopStation = AcceptanceCoopRunPair._station()
	var joiner: CoopStation = AcceptanceCoopRunPair._station()
	var stations: Array[CoopStation] = [host, joiner]
	var problem: String = ""
	host.press(CoopStationRows.HOST)
	joiner.press("%s127.0.0.1:%d" % [CoopStationRows.JOIN_LAN, host.lobby_host.port])
	if not length._until(stations, func() -> bool: return joiner.screen() == CoopStationRows.LOBBY):
		problem = "the joiner never got in"
	joiner.press(CoopStationRows.READY)
	host.press(CoopStationRows.READY)
	if problem == "" and not length._until(stations, func() -> bool: return host.lobby.launch_problem() == ""):
		problem = "the team was never ready"
	if problem == "":
		var launch: CoopLaunch = host.lobby_host.launch(TEAM_SEED, 77, 1, LEVELS)  # Level 3 has another seed.
		CoopRunRelaunch.name_level(launch, _launched(3))
		length._until(stations, func() -> bool: return joiner.screen() != CoopStationRows.LOBBY or joiner.flight != null)
		var said: bool = joiner.rows().any(func(row: Dictionary) -> bool:
			return str(row["text"]).contains("cannot fly on the host's run from level 3"))
		if joiner.flight != null or joiner.screen() != CoopStationRows.JOINING or not said:
			problem = "the joiner shows %s: %s" % [joiner.screen(), joiner.rows()]
	host.stop()
	joiner.stop()
	return problem


## The host's run, flown to level `depth` through the last shaft offered each time.
static func _run_at(depth: int) -> CoopRun:
	var run: CoopRun = CoopRun.new(TEAM_SEED, true, LEVELS)
	while run.state.current_depth() < depth:
		var offered: Array[String] = run.escape_for_choice({})
		run.choose(offered[-1])
		run.begin_level()
	return run


static func _launched(depth: int) -> CoopRun:
	var run: CoopRun = _run_at(depth)
	CoopRunRelaunch.start(CoopFlight.new(), run)
	return run


static func _launch(depth: int) -> CoopLaunch:
	var run: CoopRun = _launched(depth)
	var ships: Array[String] = ["a", "b"]
	var launch: CoopLaunch = CoopLaunch.new(TEAM_SEED, run.state.current_level_seed(), ships, LEVELS)
	CoopRunRelaunch.name_level(launch, run)
	return launch
