extends RefCounted

## A two-player co-op run going on to its second level (#2391, RUN-1, MP-1):
## two Co-op stations launch the team's run, both escape level 1 and reach
## the same shaft offer, the host chooses, and the host's next game takes
## the joiner over from the first one. Both then fly level 2 with the same
## seed, the joiner on the ship it flew before. Over 127.0.0.1, with the
## announcement sent nowhere.

const SHIP_PATH: String = "res://data/ships/default_ship.json"
const RUN_SEED: int = 2391
const TRIES: int = 3000


func test_a_two_player_run_reaches_the_choice_and_both_fly_level_two_with_one_seed() -> String:
	var host: CoopStation = _station(20.0)
	var joiner: CoopStation = _station(24.0)
	var flights: Array[CoopFlight] = [null, null]
	var problem: String = _fly_first(host, joiner, flights)
	var firsts: Array[CoopFlight] = flights.duplicate()
	if problem == "":
		problem = _escape_and_choose(flights)
	if problem == "":
		problem = _fly_second(flights, firsts)
	for flight: CoopFlight in flights + firsts:
		if flight != null:
			flight.stop()
	host.stop()
	joiner.stop()
	return problem


func test_a_joiner_whose_host_moves_on_is_not_told_the_host_was_lost() -> String:
	var host: CoopStation = _station(20.0)
	var joiner: CoopStation = _station(24.0)
	var flights: Array[CoopFlight] = [null, null]
	var problem: String = _fly_first(host, joiner, flights)
	if problem == "":
		problem = _escape_and_choose(flights)
	var first_joiner: CoopFlight = flights[1]
	var watched_from: int = Time.get_ticks_msec()
	if problem == "" and first_joiner.ended_early(watched_from):  # Starts its watch on the host.
		problem = "the joiner lost its host before it moved on"
	if problem == "":
		flights[0] = _move_on(flights[0])
		if flights[0] == null:
			problem = "the host did not move on"
	if problem == "" and not _until(flights, func() -> bool: return not first_joiner.coop.client.next_level.is_empty()):
		problem = "the next-level message never reached the joiner"
	if problem == "" and first_joiner.ended_early(watched_from + HostSilence.new().lost_msec * 4):
		problem = "the joiner took its host's move for a loss: %s" % first_joiner.end_reason
	for flight: CoopFlight in flights:
		if flight != null:
			flight.stop()
	host.stop()
	joiner.stop()
	return problem


## Hosts, joins, readies and launches the team's run, and flies level 1 on
## both until the joiner is in. `flights` gets host and joiner.
func _fly_first(host: CoopStation, joiner: CoopStation, flights: Array[CoopFlight]) -> String:
	if host.press(CoopStationRows.HOST) != "":
		return "the host could not open its lobby"
	joiner.press("%s127.0.0.1:%d" % [CoopStationRows.JOIN_LAN, host.lobby_host.port])
	if not _until_stations([host, joiner], func() -> bool: return joiner.screen() == CoopStationRows.LOBBY):
		return "the joiner never got in"
	joiner.press(CoopStationRows.READY)
	host.press(CoopStationRows.READY)
	_until_stations([host, joiner], func() -> bool: return host.lobby.launch_problem() == "")
	host.press(CoopStationRows.LAUNCH)
	flights[0] = host.take_flight()
	if flights[0] == null:
		return "the host's launch left no flight"
	flights[0].start_run(RUN_SEED)
	if flights[0].coop_run == null:
		return "the host's flight has no run"
	var problem: String = flights[0].fly(_session(flights[0]), ShipInputSource.new())
	if problem != "":
		return problem
	var flown: bool = _until(flights, func() -> bool:
		joiner.poll(0.016)
		if flights[1] == null and joiner.flight != null:
			flights[1] = joiner.take_flight()
			var joined: String = flights[1].fly(_session(flights[1]), ShipInputSource.new())
			if joined != "":
				problem = joined
		return flights[1] != null and flights[1].coop != null and not flights[1].coop.waiting())
	if problem != "" or not flown:
		return problem if problem != "" else "the joiner never reached level 1"
	if flights[1].coop_run == null or flights[1].coop_run.is_host:
		return "the joiner does not follow the host's run"
	return ""


## Both escape level 1 (as each escape screen's press does), see one offer,
## and the host chooses the last shaft offered.
func _escape_and_choose(flights: Array[CoopFlight]) -> String:
	var offered: Array[String] = flights[0].coop_run.escape_for_choice({})
	if offered.is_empty() or offered != flights[1].coop_run.escape_for_choice({}):
		return "host and joiner were offered %s and %s" % [offered, flights[1].coop_run.state.offer()]
	if flights[1].coop_run.choose(offered[0]):
		return "the joiner's pick was taken"
	if not flights[0].coop_run.choose(offered[offered.size() - 1]):
		return "the host's pick was refused"
	return ""


func _fly_second(flights: Array[CoopFlight], firsts: Array[CoopFlight]) -> String:
	flights[0] = _move_on(flights[0])
	if flights[0] == null:
		return "the host did not move on"
	var problem: String = ""
	var flown: bool = _until([flights[0], firsts[1]], func() -> bool:
		if flights[1] == firsts[1]:
			CoopNextLevel.follow(firsts[1])
			if firsts[1].end_reason != "":
				problem = firsts[1].end_reason
				return true
			var next: CoopFlight = CoopNextLevel.of(firsts[1])
			if next != null:
				flights[1] = _hand_on(firsts[1], next)
				var joined: String = flights[1].fly(_session(flights[1]), ShipInputSource.new())
				if joined != "":
					problem = joined
					return true
		if flights[1] == firsts[1]:
			return false
		flights[1].coop.tick()
		return not flights[0].coop.waiting() and not flights[1].coop.waiting())
	if problem != "" or not flown:
		return problem if problem != "" else "level 2 never started: %s" % flights[0].coop.problems()
	var seed: int = flights[0].coop_run.state.current_level_seed()
	if flights[0].level_seed != seed or flights[1].level_seed != seed or flights[0].level_index != 1 \
			or flights[1].level_index != 1:
		return "level 2 flies seed %d on the host and %d on the joiner, the run's is %d" % [
			flights[0].level_seed, flights[1].level_seed, seed]
	if flights[1].coop.client.own_ship != 1:
		return "the joiner flies ship %d on level 2" % flights[1].coop.client.own_ship
	if flights[0].coop.handoff != null or firsts[0].coop != null:
		return "the first level's game stayed open"
	if firsts[1].coop != null:
		return "the joiner's first game stayed open"
	return flights[0].coop.problems()


## The host's move to the next level, as `LevelStart.fresh_session` makes it.
func _move_on(flight: CoopFlight) -> CoopFlight:
	var next: CoopFlight = CoopNextLevel.of(flight)
	if next == null:
		return null
	_hand_on(flight, next)
	return next if next.fly(_session(next), ShipInputSource.new()) == "" else null


func _hand_on(flight: CoopFlight, next: CoopFlight) -> CoopFlight:
	CoopNextLevel.hand_on(flight, next)
	flight.stop()
	return next


func _until(flights: Array[CoopFlight], done: Callable) -> bool:
	for tries: int in TRIES:
		for flight: CoopFlight in flights:
			if flight != null and flight.coop != null:
				flight.coop.tick()
		if done.call():
			return true
		OS.delay_msec(1)
	return false


func _until_stations(stations: Array[CoopStation], done: Callable) -> bool:
	for tries: int in TRIES:
		for station: CoopStation in stations:
			station.poll(0.016)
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


func _session(flight: CoopFlight) -> LocalSession:
	var level: LevelDef = LevelSwitch.load_level(flight.level_path())
	return LocalSession.for_level(level, 0, ShipInputSource.new())
