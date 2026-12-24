class_name CoopTeamFlights
extends RefCounted

## A co-op team of two to four Co-op stations over 127.0.0.1, flying a run's
## first level and moving on to its second (#2957). Unlike
## `AcceptanceCoopRunPair` it takes any number of players, and a test says who
## drops and who is slow to follow. Flight 0 hosts; flight `i` flies ship `i`.
## The announcement goes nowhere.

const TRIES: int = 6000

var stations: Array[CoopStation] = []
## Each player's current flight; null before the launch reached them.
var flights: Array[CoopFlight] = []
## Players who neither poll nor follow the host now.
var idle: Array[int] = []

var _old: Array[CoopFlight] = []


## Launches a run at `run_seed` for `players` and flies level 1 until all are in.
func start(players: int, run_seed: int) -> String:
	for player: int in players:
		stations.append(AcceptanceCoopRunPair._station())
		flights.append(null)
	if stations[0].press(CoopStationRows.HOST) != "":
		return "the host could not open its lobby"
	for player: int in range(1, players):
		var joiner: CoopStation = stations[player]
		joiner.press("%s127.0.0.1:%d" % [CoopStationRows.JOIN_LAN, stations[0].lobby_host.port])
		if not _until(func() -> bool: return joiner.screen() == CoopStationRows.LOBBY):
			return "player %d never got into the lobby" % player
	for station: CoopStation in stations:
		station.press(CoopStationRows.READY)
	if not _until(func() -> bool: return stations[0].lobby.launch_problem() == ""):
		return "the team was never ready"
	stations[0].press(CoopStationRows.LAUNCH)
	flights[0] = stations[0].take_flight()
	flights[0].start_run(run_seed)
	var problem: Array[String] = [_fly(flights[0])]
	if problem[0] != "":
		return problem[0]
	var all_in: bool = _until(func() -> bool:
		for player: int in range(1, players):
			if flights[player] == null and stations[player].flight != null:
				flights[player] = stations[player].take_flight()
				problem[0] += _fly(flights[player])
		return problem[0] != "" or (not flights.has(null) and everyone_flies()))
	if problem[0] != "" or not all_in:
		return problem[0] if problem[0] != "" else "the team never reached level 1"
	for player: int in players:
		if flights[player].coop.client.own_ship != player:
			return "player %d flies ship %d on level 1" % [player, flights[player].coop.client.own_ship]
	return ""


## Player `player`'s headset is gone, and the host has seen it go.
func drop(player: int) -> String:
	flights[player].stop()
	idle.append(player)
	var host: NetHost = flights[0].coop.host
	return "" if _until(func() -> bool: return host.door.away_ships().has(player)) \
		else "the host never saw player %d go" % player


## Everyone who is there escapes level 1, the host picks a shaft and moves on.
func pick_and_move_on() -> String:
	for player: int in flights.size():
		if not idle.has(player):
			flights[player].coop_run.escape_for_choice({})
	if not flights[0].coop_run.choose(flights[0].coop_run.state.offer()[0]):
		return "the host's pick was refused"
	return "" if follow(0) else "the host did not move on"


## Takes `player` on to the next level once it knows it; false until then.
func follow(player: int) -> bool:
	var flight: CoopFlight = flights[player]
	CoopNextLevel.follow(flight)
	var next: CoopFlight = CoopNextLevel.of(flight)
	if next == null:
		return false
	CoopNextLevel.hand_on(flight, next)
	flight.stop()
	_old.append(flight)
	flights[player] = next
	return _fly(next) == ""


## Polls until `player` is on level 2 and has its ship.
func bring(player: int) -> String:
	if not _until(func() -> bool: return follow(player)):
		return "player %d never heard of level 2" % player
	var client: NetClient = flights[player].coop.client
	if not _until(func() -> bool: return client.own_ship >= 0 or client.disconnected):
		return "player %d got no answer on level 2" % player
	return "" if client.own_ship == player else "player %d flies ship %d on level 2: %s" % [
		player, client.own_ship, client.refusal]


## Whether every player who is there is in a game that has started.
func everyone_flies() -> bool:
	for player: int in flights.size():
		if not idle.has(player) and flights[player].coop.waiting():
			return false
	return true


## Flies on until the host's game has stepped `ticks` more and everyone there
## has compared that many ticks' hashes; "" when none differed.
func fly_in_step(ticks: int) -> String:
	var until: int = flights[0].coop.host.sim.tick + ticks
	if not _until(func() -> bool:
			for player: int in flights.size():
				if not idle.has(player) and flights[player].coop.client.sim.tick < until:
					return false
			return true):
		return "the team did not fly %d ticks: %s" % [ticks, flights[0].coop.problems()]
	for player: int in flights.size():
		if idle.has(player):
			continue
		var client: NetClient = flights[player].coop.client
		if not client.desyncs.is_empty() or client.error != "" or client.hash_checks < ticks / NetHost.HASH_INTERVAL:
			return "player %d matched %d hashes: %s" % [player, client.hash_checks, flights[player].coop.problems()]
	return ""


func stop() -> void:
	for flight: CoopFlight in _old + flights:
		if flight != null:
			flight.stop()
	for station: CoopStation in stations:
		station.stop()


## One frame for everyone who is there.
func tick() -> void:
	for player: int in flights.size():
		if idle.has(player):
			continue
		if flights[player] == null or flights[0] == null:
			stations[player].poll(0.016)
		elif flights[player].coop != null:
			flights[player].coop.tick()


func _until(done: Callable) -> bool:
	for tries: int in TRIES:
		if done.call():
			return true
		tick()
		OS.delay_usec(300)
	return false


func _fly(flight: CoopFlight) -> String:
	return flight.fly(AcceptanceCoopRunPair._session(flight), ShipInputSource.new())
