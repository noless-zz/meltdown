extends RefCounted

## Hosting again from the base flies a new run (#2993, RUN-1, GEN-1, MP-1,
## MP-2): each co-op launch picks a new run seed, the solo run waiting at the
## base stays as it was, every headset flies the seed the launch carried, the
## run's later levels come from it, and the log names it.

const WAITING_SEED: int = 2413
const JOINER_SEED: int = 12345
const PICKS: Array[int] = [2391, 2993, 777]
const FLOWN_TICKS: int = 180
const TRIES: int = 6000


func test_three_launches_from_the_base_fly_three_runs_in_step() -> String:
	var host: CoopBasePilot = CoopBasePilot.new(WAITING_SEED, PICKS)
	var joiner: CoopBasePilot = CoopBasePilot.new(JOINER_SEED)
	var waiting: Array[String] = [host.waiting_run(), joiner.waiting_run()]
	var problem: String = ""
	for launch: int in PICKS.size():
		problem = _launch_and_fly(host, joiner, PICKS[launch])
		if problem == "" and not (joiner.come_home() and host.come_home()):
			problem = "the base stayed shut"
		if problem == "" and waiting != [host.waiting_run(), joiner.waiting_run()]:
			problem = "the runs at the base were %s and are %s, %s" % [waiting, host.waiting_run(), joiner.waiting_run()]
		if problem != "":
			problem = "launch %d: %s" % [launch + 1, problem]
			break
	if problem == "" and (host.picked != PICKS or not joiner.picked.is_empty()):
		problem = "the host picked %s and the joiner %s" % [host.picked, joiner.picked]
	host.stop()
	joiner.stop()
	return problem


func test_the_later_levels_come_from_the_new_runs_seed() -> String:
	var host: CoopBasePilot = CoopBasePilot.new(WAITING_SEED, PICKS)
	var flight: CoopFlight = _launch_alone(host)
	var problem: String = "the launch left no run" if flight == null or flight.coop_run == null else ""
	if problem == "":
		var solo: RunWiring = RunWiring.new(PICKS[0])
		while problem == "" and not solo.on_last_level():
			var offered: Array[String] = solo.escape_for_choice({})
			if flight.coop_run.escape_for_choice({}) != offered:
				problem = "level %d offers other shafts than run %d" % [solo.state.current_depth(), PICKS[0]]
				break
			solo.choose(offered[0])
			flight.coop_run.choose(offered[0])
			if flight.coop_run.level_source() != solo.level_source():
				problem = "level %d is %s, run %d has %s" % [solo.state.current_depth(),
					flight.coop_run.level_source(), PICKS[0], solo.level_source()]
			solo.escape_taken = false
			flight.coop_run.begin_level()
		if problem == "" and solo.state.level_index < 2:
			problem = "only %d levels were compared" % (solo.state.level_index + 1)
	host.stop()
	return problem


func test_the_launch_line_names_the_run_seed() -> String:
	var host: CoopBasePilot = CoopBasePilot.new(WAITING_SEED, PICKS)
	var log: LogCapture = LogCapture.new()
	log.start()
	var flight: CoopFlight = _launch_alone(host)
	var lines: PackedStringArray = log.stop("co-op launch")
	var level_seed: int = flight.level_seed if flight != null else -1
	host.stop()
	if lines.size() != 1 or not lines[0].ends_with("as host: run seed %d, level seed %d" % [PICKS[0], level_seed]):
		return "the launch logged %s" % [lines]
	return ""


## Without an injected pick, as in the game: a fresh seed, not the waiting run's.
func test_without_an_injected_pick_the_seed_is_drawn_at_random() -> String:
	var host: CoopBasePilot = CoopBasePilot.new(WAITING_SEED)
	host.level_start.run.pick_seed = Callable()
	var flight: CoopFlight = _launch_alone(host)
	var drawn: int = flight.run_seed if flight != null else -1
	host.stop()
	if drawn == WAITING_SEED or drawn < LevelSwitch.RANDOM_SEED_MIN or drawn > LevelSwitch.RANDOM_SEED_MAX:
		return "the launch drew seed %d" % drawn
	return ""


## Hosts, joins and launches from both bases, and flies until both have
## compared state hashes; "" when both flew run `run_seed` and none differed.
func _launch_and_fly(host: CoopBasePilot, joiner: CoopBasePilot, run_seed: int) -> String:
	if host.hub.coop.press(CoopStationRows.HOST) != "":
		return "the lobby did not open"
	joiner.hub.coop.press("%s127.0.0.1:%d" % [CoopStationRows.JOIN_LAN, host.hub.coop.lobby_host.port])
	var both: Array[CoopBasePilot] = [host, joiner]
	if not _until(both, func() -> bool: return joiner.hub.coop.screen() == CoopStationRows.LOBBY):
		return "the joiner never got in"
	joiner.hub.coop.press(CoopStationRows.READY)
	host.hub.coop.press(CoopStationRows.READY)
	if not _until(both, func() -> bool: return host.hub.coop.lobby.launch_problem() == ""):
		return "the team was never ready"
	host.hub.coop.press(CoopStationRows.LAUNCH)
	var flown: bool = _until(both, func() -> bool:
		return both.all(func(pilot: CoopBasePilot) -> bool:
			return pilot.flight() != null and pilot.flight().agreed_sim().tick >= FLOWN_TICKS))
	if not flown:
		return "the team did not fly %d ticks" % FLOWN_TICKS
	var first_level: int = RunWiring.new(run_seed).state.current_level_seed()
	for pilot: CoopBasePilot in both:
		var flight: CoopFlight = pilot.flight()
		var side: String = "host" if flight.is_host() else "joiner"
		if flight.run_seed != run_seed or flight.level_seed != first_level or flight.coop_run == null \
				or flight.coop_run.state.plan.run_seed != run_seed:
			return "the %s flies run %d level %d, not run %d level %d" % [side, flight.run_seed,
				flight.level_seed, run_seed, first_level]
		var client: NetClient = flight.coop.client
		if client.hash_checks < 2 or not client.desyncs.is_empty():
			return "the %s matched %d hashes, desyncs %s" % [side, client.hash_checks, client.desyncs]
	return host.flight().coop.problems() + joiner.flight().coop.problems()


## A lone host's launch from the base, not flown yet.
static func _launch_alone(host: CoopBasePilot) -> CoopFlight:
	for row: String in [CoopStationRows.HOST, CoopStationRows.READY, CoopStationRows.LAUNCH]:
		host.hub.coop.press(row)
	host.hub.step_coop(ShipState.TICK_DT)
	return host.level_start.coop


static func _until(pilots: Array[CoopBasePilot], done: Callable) -> bool:
	for tries: int in TRIES:
		if done.call():
			return true
		for pilot: CoopBasePilot in pilots:
			pilot.step()
		OS.delay_msec(1)
	return false
