extends RefCounted

## Flying a co-op level from two Co-op stations (#2297 part 4, MP-3, MP-4,
## MP-9): one hosts, the other joins from the network list and mutes the
## host; both mark ready and the host launches. Each station leaves a flight,
## each flight turns a session of the launch's level into the co-op game, and
## the joiner flies ship 1 with its own fitting and the host's voice muted.
## Over 127.0.0.1, with the announcement sent nowhere.

const SHIP_PATH: String = "res://data/ships/default_ship.json"
const RUN_SEED: int = 2297
const LEVEL_SEED: int = 7
const TRIES: int = 3000


func test_two_stations_fly_one_co_op_level() -> String:
	var host: CoopStation = _station(20.0)
	var joiner: CoopStation = _station(24.0)
	var flights: Array[CoopFlight] = [null, null]
	var sessions: Array[LocalSession] = [null, null]
	var problem: String = _fly_two(host, joiner, flights, sessions)
	_stop(host, joiner, flights)
	return problem


func test_a_joiner_whose_host_leaves_is_told_and_banks_nothing() -> String:
	var host: CoopStation = _station(20.0)
	var joiner: CoopStation = _station(24.0)
	var flights: Array[CoopFlight] = [null, null]
	var sessions: Array[LocalSession] = [null, null]
	var problem: String = _fly_two(host, joiner, flights, sessions)
	if problem == "":
		if flights[1].host_lost(Time.get_ticks_msec()):
			problem = "the host was lost while it flew"
		flights[0].stop()  # The host quits.
	if problem == "" and not _until([], [flights[1]], func() -> bool:
			return flights[1].host_lost(Time.get_ticks_msec())):
		problem = "the joiner never saw its host go"
	if problem == "":
		if flights[1].lost_reason == "" or flights[0].host_lost(Time.get_ticks_msec()):
			problem = "the host loss read '%s' on the joiner" % flights[1].lost_reason
		var profile: Profile = Profile.new()
		flights[1].bank(profile, CrewRoles.parse_json(FileAccess.get_file_as_string(CrewRoles.ROLES_FILE)),
			flights[1].agreed_sim())
		if profile.banked.size() > 0 or flights[1].banked:
			problem = "an unfinished level was banked: %s" % [profile.banked]
	_stop(host, joiner, flights)
	return problem


## Hosts on `host`, joins from `joiner`, mutes the host, readies, launches and
## flies both flights until the joiner is in. Returns "" or what went wrong.
func _fly_two(host: CoopStation, joiner: CoopStation, flights: Array[CoopFlight],
		sessions: Array[LocalSession]) -> String:
	if host.press(CoopStationRows.HOST) != "":
		return "the host could not open its lobby"
	joiner.press("%s127.0.0.1:%d" % [CoopStationRows.JOIN_LAN, host.lobby_host.port])
	if not _until([host, joiner], [], func() -> bool: return joiner.screen() == CoopStationRows.LOBBY):
		return "the joiner never got in: %s" % [joiner.rows()]
	joiner.press(CoopStationRows.MUTE + str(joiner.lobby.players[0].id))
	joiner.press(CoopStationRows.READY)
	host.press(CoopStationRows.READY)
	_until([host, joiner], [], func() -> bool: return host.lobby.launch_problem() == "")
	var why: String = host.press(CoopStationRows.LAUNCH)
	flights[0] = host.take_flight()
	if flights[0] == null:
		return "the host's launch left no flight: '%s'" % why
	flights[0].run_seed = RUN_SEED
	flights[0].level_seed = LEVEL_SEED
	sessions[0] = _session(flights[0])
	var problem: String = flights[0].fly(sessions[0], ShipInputSource.new())
	if problem != "":
		return problem
	var flown: bool = _until([joiner], flights, func() -> bool:
		if flights[1] == null and joiner.flight != null:
			flights[1] = joiner.take_flight()
			sessions[1] = _session(flights[1])
			var joined: String = flights[1].fly(sessions[1], ShipInputSource.new())
			if joined != "":
				problem = joined
		return flights[1] != null and flights[1].coop != null and not flights[1].coop.waiting() \
			and flights[1].coop.client.own_ship >= 0)
	return _flown(flown, flights, sessions) if problem == "" else problem


func _stop(host: CoopStation, joiner: CoopStation, flights: Array[CoopFlight]) -> void:
	for flight: CoopFlight in flights:
		if flight != null:
			flight.stop()
	host.stop()
	joiner.stop()


func test_the_level_start_flies_the_station_flight_and_leaves_it_after() -> String:
	var host: CoopStation = _station(20.0)
	host.press(CoopStationRows.HOST)
	host.press(CoopStationRows.READY)
	host.press(CoopStationRows.LAUNCH)
	var flight: CoopFlight = host.take_flight()
	host.stop()
	if flight == null:
		return "a lone ready host's launch left no flight"
	flight.run_seed = RUN_SEED
	flight.level_seed = LEVEL_SEED
	var level_start: LevelStart = LevelStart.new()
	level_start.coop = flight
	var world: Node3D = Node3D.new()
	var input: ShipInputSource = ShipInputSource.new()
	var problem: String = ""
	var flown: LocalSession = level_start.fresh_session(world, input)
	if flown.hosted == null or level_start.coop_flown != flight or level_start.coop != null:
		problem = "the co-op level was not flown as a game"
	elif level_start.source != flight.level_path():
		problem = "the level start flies %s" % level_start.source
	elif not flown.hosted.host.started:
		problem = "the hosted game did not start for its lone player"
	if problem == "":
		var after: LocalSession = level_start.fresh_session(world, input, flown)
		if level_start.coop_flown != null or flight.coop != null or after.hosted != null:
			problem = "the next level kept the co-op game"
	flight.stop()
	world.free()
	return problem


func _flown(flown: bool, flights: Array[CoopFlight], sessions: Array[LocalSession]) -> String:
	if not flown:
		return "the joiner's game never started: %s" % (flights[0].coop.problems() if flights[0].coop != null else "")
	var game: HostedCoop = flights[1].coop
	if flights[1].level_seed != LEVEL_SEED or flights[1].run_seed != RUN_SEED:
		return "the joiner flies run %d level %d" % [flights[1].run_seed, flights[1].level_seed]
	if game.client.own_ship != 1:
		return "the joiner flies ship %d" % game.client.own_ship
	if not is_equal_approx(game.client.sim.ships[1].max_speed, 24.0):
		return "the joiner's ship flies at %.1f" % game.client.sim.ships[1].max_speed
	if not game.client.voice.inbox.is_muted(0) or game.client.voice.inbox.is_muted(1):
		return "the joiner's lobby mute of the host did not carry into the game"
	if sessions[1].hosted != game or sessions[0].hosted != flights[0].coop:
		return "a session does not fly its co-op game"
	if flights[0].coop.lobby != null:
		return "the host's lobby stayed open after everyone was in"
	return game.problems()


func _session(flight: CoopFlight) -> LocalSession:
	var level: LevelDef = LevelSwitch.load_level(flight.level_path())
	return LocalSession.for_level(level, 0, ShipInputSource.new())


## Polls the stations and ticks the flights' games until `done` holds.
func _until(stations: Array[CoopStation], flights: Array[CoopFlight], done: Callable) -> bool:
	for tries: int in TRIES:
		for station: CoopStation in stations:
			station.poll(0.016)
		for flight: CoopFlight in flights:
			if flight != null and flight.coop != null:
				flight.coop.tick()
		if done.call():
			return true
		OS.delay_msec(1)
	return false


func _station(speed: float) -> CoopStation:
	var station: CoopStation = CoopStation.new(func() -> String: return _ship(speed))
	station.beacon_address = "127.0.0.1"
	station.beacon_port = 9
	return station


static func _ship(speed: float) -> String:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SHIP_PATH))
	data["max_speed"] = speed
	var tuning: ShipTuning = ShipTuning.parse_json(JSON.stringify(data))
	return ReplayShipLines.ship_text(tuning, ShipLoadout.from_data({"primary": []}))
