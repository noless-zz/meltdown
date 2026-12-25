extends RefCounted

## A co-op run is as long as the host's next solo run (#2996, RUN-1, MP-1,
## MP-11): the host's finished runs set the number of levels, the launch carries
## it, every headset plans with it and never with its own count, and a number
## the run file does not allow keeps the joiner at the base with the reason.

const RUN_SEED: int = 2996
const FINISHED: int = 4
const FLOWN_TICKS: int = 180


func test_the_length_is_the_hosts_next_solo_runs() -> String:
	for finished: int in 10:
		var solo: RunWiring = RunWiring.new(RUN_SEED)
		solo.profile.stats.runs_won = finished
		solo.start(RUN_SEED)
		var flight: CoopFlight = CoopFlight.new()
		flight.start_run(RUN_SEED, finished)
		if flight.coop_run == null or flight.coop_run.state.plan.level_seeds != solo.state.plan.level_seeds:
			return "after %d finished runs the team flies %d levels, solo %d" % [finished,
				flight.coop_run.state.plan.level_count() if flight.coop_run != null else 0, solo.state.plan.level_count()]
	return ""


func test_the_launch_carries_the_length() -> String:
	var ships: Array[String] = ["a", "b"]
	var sent: CoopLaunch = CoopLaunch.new(-5, 77, ships, 7)
	sent.game_port = 40123
	var message: Dictionary = CoopLobbyMessages.decode(CoopLobbyMessages.encode_launch(sent))
	if message.has("error"):
		return message["error"]
	var got: CoopLaunch = message["launch"]
	if got.levels != 7 or got.run_seed != -5 or got.level_seed != 77 or got.ships != ships or got.game_port != 40123:
		return "the launch arrived as run %d, level %d, %d levels, %s, port %d" % [got.run_seed, got.level_seed,
			got.levels, got.ships, got.game_port]
	return ""


func test_only_lengths_the_run_file_gives_are_flown() -> String:
	var plan: RunPlan = RunPlan.build(0, FileAccess.get_file_as_string(RunWiring.RUN_FILE))
	for levels: int in range(plan.first_levels, plan.cap + 1):
		if CoopRun.refusal(levels) != "":
			return "%d levels were refused: %s" % [levels, CoopRun.refusal(levels)]
	for levels: int in [1, plan.first_levels - 1, plan.cap + 1, 255]:
		if not CoopRun.refusal(levels).contains("%d levels" % levels):
			return "%d levels gave \"%s\"" % [levels, CoopRun.refusal(levels)]
	return "" if CoopRun.refusal(0) == "" else "a launch of one level outside a run was refused"


func test_a_joiner_refuses_a_length_and_reads_why_at_the_base() -> String:
	var host: CoopStation = AcceptanceCoopRunPair._station()
	var joiner: CoopStation = AcceptanceCoopRunPair._station()
	var problem: String = _launch_levels(host, joiner, 12)
	if problem == "" and (joiner.flight != null or joiner.screen() != CoopStationRows.JOINING):
		problem = "the joiner shows %s with flight %s" % [joiner.screen(), joiner.flight]
	if problem == "" and not joiner.rows().any(func(row: Dictionary) -> bool:
			return str(row["text"]).contains(CoopRun.refusal(12))):
		problem = "the screen does not say why: %s" % [joiner.rows()]
	if problem == "":
		joiner.press(CoopStationRows.BACK)
		joiner.poll(0.016)
		if joiner.screen() != CoopStationRows.MENU:
			problem = "Back left the joiner on %s" % joiner.screen()
	host.stop()
	joiner.stop()
	return problem


func test_a_host_with_finished_runs_and_a_new_joiner_plan_one_long_run() -> String:
	var host: CoopBasePilot = CoopBasePilot.new(1, [RUN_SEED])
	var joiner: CoopBasePilot = CoopBasePilot.new(2)
	host.level_start.run.profile.stats.runs_won = FINISHED
	var problem: String = CoopBasePilot.fly_together(host, joiner, FLOWN_TICKS)
	if problem == "":
		problem = _same_run(host.flight().coop_run, joiner.flight().coop_run)
	if problem == "":
		var client: NetClient = joiner.flight().coop.client
		if client.hash_checks < 2 or not client.desyncs.is_empty():
			problem = "%d hashes matched, desyncs %s" % [client.hash_checks, client.desyncs]
	host.stop()
	joiner.stop()
	return problem


## The other way round, the joiner's own finished runs add nothing.
func test_the_joiners_own_count_is_never_used() -> String:
	var host: CoopBasePilot = CoopBasePilot.new(1, [RUN_SEED])
	var joiner: CoopBasePilot = CoopBasePilot.new(2)
	joiner.level_start.run.profile.stats.runs_won = FINISHED
	var problem: String = CoopBasePilot.fly_together(host, joiner, 1)
	if problem == "":
		var counts: Array[int] = [host.flight().coop_run.state.plan.level_count(),
			joiner.flight().coop_run.state.plan.level_count()]
		if counts != [3, 3]:
			problem = "host and joiner plan %s levels" % [counts]
	host.stop()
	joiner.stop()
	return problem


func test_a_dropped_player_comes_back_to_the_same_plan() -> String:
	var host: CoopBasePilot = CoopBasePilot.new(1, [RUN_SEED])
	var joiner: CoopBasePilot = CoopBasePilot.new(2)
	host.level_start.run.profile.stats.runs_won = FINISHED
	var problem: String = CoopBasePilot.fly_together(host, joiner, 1)
	if problem == "":
		joiner.flight().end_reason = "the host went quiet"  # As its host watch says on a drop.
		var offer: CoopRejoin = CoopRejoin.after(joiner.flight(), 0.0)
		var back: CoopFlight = offer.flight() if offer != null else null
		if back == null or back.coop_run == null or back.launched.levels != 7:
			problem = "the way back has no run of 7 levels"
		elif back.coop_run.state.plan.level_seeds != host.flight().coop_run.state.plan.level_seeds:
			problem = "the way back plans other levels than the host"
	host.stop()
	joiner.stop()
	return problem


## "" when both runs have 7 levels, offer the same shafts after each and end on the same one.
static func _same_run(host: CoopRun, joiner: CoopRun) -> String:
	for run: CoopRun in [host, joiner]:
		if run.state.plan.level_count() != 7:
			return "the %s plans %d levels" % ["host" if run.is_host else "joiner", run.state.plan.level_count()]
	while not host.on_last_level():
		if joiner.on_last_level():
			return "the joiner's run ends on level %d" % joiner.state.current_depth()
		var offered: Array[String] = host.escape_for_choice({})
		if offered.is_empty() or joiner.escape_for_choice({}) != offered:
			return "after level %d the host is offered %s, the joiner %s" % [host.state.level_index, offered,
				joiner.state.offer()]
		host.choose(offered[0])
		var problem: String = joiner.take_host_choice(host.state.level_index, offered[0], 0)
		if problem != "" or joiner.level_source() != host.level_source():
			return "level %d differs: %s" % [host.state.current_depth(), problem]
		host.begin_level()
		joiner.begin_level()
	if not joiner.on_last_level() or host.state.current_depth() != 7:
		return "the host's last level is %d, the joiner is on its last: %s" % [host.state.current_depth(),
			joiner.on_last_level()]
	return ""


## The joiner gets in and `host` launches a run of `levels`; polls until the joiner acted on it.
static func _launch_levels(host: CoopStation, joiner: CoopStation, levels: int) -> String:
	if host.press(CoopStationRows.HOST) != "":
		return "the lobby did not open"
	joiner.press("%s127.0.0.1:%d" % [CoopStationRows.JOIN_LAN, host.lobby_host.port])
	var both: Array[CoopStation] = [host, joiner]
	if not _until(both, func() -> bool: return joiner.screen() == CoopStationRows.LOBBY):
		return "the joiner never got in"
	joiner.press(CoopStationRows.READY)
	host.press(CoopStationRows.READY)
	if not _until(both, func() -> bool: return host.lobby.launch_problem() == ""):
		return "the team was never ready"
	if host.lobby_host.launch(RUN_SEED, 77, 1, levels) == null:
		return host.lobby.refusal
	return "" if _until(both, func() -> bool: return joiner.screen() != CoopStationRows.LOBBY or joiner.flight != null) \
		else "the launch never reached the joiner"


static func _until(stations: Array[CoopStation], done: Callable) -> bool:
	for tries: int in 3000:
		for station: CoopStation in stations:
			station.poll(0.016)
		if done.call():
			return true
		OS.delay_msec(1)
	return false
