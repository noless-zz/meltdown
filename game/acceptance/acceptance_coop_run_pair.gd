class_name AcceptanceCoopRunPair
extends RefCounted

## A host and a bot joiner flying a co-op run together in-process (#2391,
## RUN-1, MP-1), for the m5 `coop_run` check. Two Co-op stations over
## 127.0.0.1 host, join, ready and launch; the host starts the team's run at
## a seed, and both fly level 1. `move_on` takes both to the next level the
## way `LevelStart.fresh_session` and `LevelChange.due` do: the host's new
## game takes the joiner over from the first. The announcement goes nowhere
## and no profile or fitting is written: a co-op run keeps its profile in
## memory.
##
## The host may be the scene itself (#3112): `coop_run_counts` hands in the
## scene's own Co-op station and `fly_host`, which flies its launch.
##
## The co-op flow checker (#2697) gives each side its own scripted pilot and
## reads each side's session, the one the scene would draw and feel.
##
## A check that draws frames while the two games are up calls `bear_long_frames`
## once both fly: nobody flies them meanwhile (#3376).

const SHIP_PATH: String = "res://data/ships/default_ship.json"
## Polls, a millisecond apart, before a wait gives up.
const TRIES: int = 5000

var host_station: CoopStation = null
var bot_station: CoopStation = null
var host: CoopFlight = null
var bot: CoopFlight = null
## Each side's pilot for every level; flies nothing unless set before `start`.
var host_input: ShipInputSource = ShipInputSource.new()
var bot_input: ShipInputSource = ShipInputSource.new()
## The utility modules on each side's ship; set before `start` (#2994).
var host_modules: Array[String] = []
var bot_modules: Array[String] = []
## The salvage slots each side's crew adds to its ship; set before `start` (#3250).
var host_slots: int = 0
var bot_slots: int = 0
## The seconds each side's crew would add to the meltdown; set before `start` (#3251).
var host_seconds: int = 0
var bot_seconds: int = 0
## Flies the host station's launch in place of this pair and sets `host` and
## `host_session`; returns "" or what went wrong. Unset, the pair flies it.
var fly_host: Callable = Callable()
## Each side's session on the current level, as the scene holds it.
var host_session: LocalSession = null
var bot_session: LocalSession = null
## Called in `move_on` each time the bot has looked for the host's choice, where
## the scene updates the bot's shaft panel (`LevelChange.due`), when set (#2921).
var on_bot_followed: Callable = Callable()
## The level before the current one's flights, stopped by `move_on`.
var _old: Array[CoopFlight] = []


## Launches the team's run at `run_seed` and flies level 1 on both until the
## bot is in. Empty, or what went wrong.
func start(run_seed: int) -> String:
	if host_station == null:
		host_station = _station(host_modules, host_slots, host_seconds)
	bot_station = _station(bot_modules, bot_slots, bot_seconds)
	if host_station.press(CoopStationRows.HOST) != "":
		return "the host could not open its lobby"
	bot_station.press("%s127.0.0.1:%d" % [CoopStationRows.JOIN_LAN, host_station.lobby_host.port])
	if not _until_stations(func() -> bool: return bot_station.screen() == CoopStationRows.LOBBY):
		return "the bot never got into the host's lobby"
	bot_station.press(CoopStationRows.READY)
	host_station.press(CoopStationRows.READY)
	_until_stations(func() -> bool: return host_station.lobby.launch_problem() == "")
	host_station.press(CoopStationRows.LAUNCH)
	var problem: String = fly_host.call() if fly_host.is_valid() else _fly_host(run_seed)
	if problem != "":
		return problem
	var flown: bool = _until(func() -> bool:
		bot_station.poll(0.016)
		if bot == null and bot_station.flight != null:
			bot = bot_station.take_flight()
			bot_session = _session(bot)
			var joined: String = bot.fly(bot_session, bot_input)
			if joined != "":
				problem = joined
		return problem != "" or (bot != null and bot.coop != null and not bot.coop.waiting()))
	if problem != "" or not flown:
		return problem if problem != "" else "the bot never reached level 1"
	if bot.coop_run == null or bot.coop_run.is_host:
		return "the bot does not follow the host's run"
	return ""


func _fly_host(run_seed: int) -> String:
	host = host_station.take_flight()
	if host == null:
		return "the host's launch left no flight"
	host.start_run(run_seed)
	if host.coop_run == null:
		return "the host's flight has no run"
	host_session = _session(host)
	return host.fly(host_session, host_input)


## Both fly the next level once the host has chosen its shaft. Empty, or what went wrong.
func move_on() -> String:
	var next: CoopFlight = CoopNextLevel.of(host)
	if next == null:
		return "the host has no next level to fly"
	var ended: CoopFlight = host
	CoopNextLevel.hand_on(ended, next)
	ended.stop()
	host = next
	host_session = _session(host)
	var problem: String = host.fly(host_session, host_input)
	return problem if problem != "" else follow_on(ended)


## The bot follows the host to the level `host` flies now, and both wait until it
## starts; `ended` is the host's flight before, null when the scene flew it.
## Empty, or what went wrong.
func follow_on(ended: CoopFlight = null) -> String:
	_old = [ended, bot]
	var problem: String = ""
	var first_bot: CoopFlight = bot
	var flown: bool = _until(func() -> bool:
		if bot == first_bot:
			CoopNextLevel.follow(first_bot)
			if on_bot_followed.is_valid():
				on_bot_followed.call()
			if first_bot.end_reason != "":
				problem = first_bot.end_reason
				return true
			var followed: CoopFlight = CoopNextLevel.of(first_bot)
			if followed == null:
				return false
			CoopNextLevel.hand_on(first_bot, followed)
			first_bot.stop()
			bot = followed
			bot_session = _session(bot)
			problem = bot.fly(bot_session, bot_input)
			return problem != ""
		return not host.coop.waiting() and not bot.coop.waiting())
	if problem != "" or not flown:
		return problem if problem != "" else "level 2 never started: %s" % host.coop.problems()
	return ""


func stop() -> void:
	for flight: CoopFlight in _old + [host, bot]:
		if flight != null:
			flight.stop()
	for station: CoopStation in [host_station, bot_station]:
		if station != null:
			station.stop()


## Ticks both games once; the check calls it each frame it waits on the scene.
func tick() -> void:
	for flight: CoopFlight in _old + [host, bot]:
		if flight != null and flight.coop != null:
			flight.coop.tick()


## From here on a drawn frame that takes longer than a game waits costs neither the bot
## its host nor anyone their connection (`AcceptancePatientWatch`). The bot may be gone.
func bear_long_frames() -> void:
	var games: Array[HostedCoop] = [host.coop]
	if bot != null:
		AcceptancePatientWatch.over(bot)
		games.append(bot.coop)
	AcceptancePatientWatch.bear(games)


## Puts `ship` out of the mine in every sim of the game at one and the same tick,
## as an escape would, so their state hashes go on agreeing. Empty, or what went wrong.
func put_out(ship: int) -> String:
	var sims: Array[Sim] = [host.coop.host.sim, host.agreed_sim(), bot.agreed_sim()]
	for tries: int in TRIES:
		if sims.all(func(sim: Sim) -> bool: return sim.tick == sims[0].tick):
			for sim: Sim in sims:
				sim.ships[ship].escaped = true
			return ""
		tick()
		OS.delay_usec(500)
	return "the game's sims never stood at one tick"


func _until(done: Callable) -> bool:
	for tries: int in TRIES:
		tick()
		if done.call():
			return true
		OS.delay_msec(1)
	return false


func _until_stations(done: Callable) -> bool:
	for tries: int in TRIES:
		host_station.poll(0.016)
		bot_station.poll(0.016)
		if done.call():
			return true
		OS.delay_msec(1)
	return false


static func _station(modules: Array[String] = [], slots: int = 0, seconds: int = 0) -> CoopStation:
	var station: CoopStation = CoopStation.new(_ship.bind(modules, slots, seconds))
	station.beacon_address = "127.0.0.1"
	station.beacon_port = 9
	return station


static func _ship(modules: Array[String] = [], slots: int = 0, seconds: int = 0) -> String:
	var tuning: ShipTuning = ShipTuning.parse_json(FileAccess.get_file_as_string(SHIP_PATH))
	var loadout: ShipLoadout = ShipLoadout.from_data({"primary": [], "utility": modules})
	loadout.utility_slots = tuning.utility_slots
	return ReplayShipLines.ship_text(tuning, loadout, slots, seconds)


static func _session(flight: CoopFlight) -> LocalSession:
	return LocalSession.for_level(LevelSwitch.load_level(flight.level_path()), 0, ShipInputSource.new())
