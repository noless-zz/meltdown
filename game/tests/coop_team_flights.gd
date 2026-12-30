class_name CoopTeamFlights
extends RefCounted

## A co-op team of two to four Co-op stations over 127.0.0.1, flying a run's
## first level and moving on to the next ones (#2957). Unlike
## `AcceptanceCoopRunPair` it takes any number of players, and a test says who
## drops and who is slow to follow. Flight 0 hosts; flight `i` flies ship `i`.
## The announcement goes nowhere. `CoopCodeTeam` seats players by room code.

const TRIES: int = 6000

var stations: Array[CoopStation] = []
## Each player's current flight; null before the launch reached them.
var flights: Array[CoopFlight] = []
## Players who neither poll nor follow the host now.
var idle: Array[int] = []
## Where a kept run waits that the host chooses in the lobby in place of a new one (#3207, #3211).
var kept: CoopRunSaveStore = null

var _old: Array[CoopFlight] = []


## Launches a run at `run_seed`, or the `kept` one, for `players` and flies its
## first level this evening until all are in.
func start(players: int, run_seed: int) -> String:
	var problem: Array[String] = [launch(players, run_seed)]
	if problem[0] != "":
		return problem[0]
	var all_in: bool = _until(func() -> bool:
		problem[0] = take_launches()
		return problem[0] != "" or (not flights.has(null) and everyone_flies()))
	if problem[0] != "" or not all_in:
		return problem[0] if problem[0] != "" else "the team never reached level 1"
	for player: int in players:
		if flights[player].coop.client.own_ship != player:
			return "player %d flies ship %d on level 1" % [player, flights[player].coop.client.own_ship]
	return ""


## Fills the lobby with `players` and launches; the host waits in level 1.
func launch(players: int, run_seed: int) -> String:
	for player: int in players:
		stations.append(_station(player))
		flights.append(null)
	if kept != null:
		stations[0].kept.store = kept
	if stations[0].press(CoopStationRows.HOST) != "":
		return "the host could not open its lobby"
	for player: int in range(1, players):
		var joiner: CoopStation = stations[player]
		var refused: String = _ask_to_join(player)
		if refused != "":
			return refused
		if not _until(func() -> bool: return joiner.screen() == CoopStationRows.LOBBY):
			return "player %d never got into the lobby" % player
	for station: CoopStation in stations:
		station.press(CoopStationRows.READY)
	if not _until(func() -> bool: return stations[0].lobby.launch_problem() == ""):
		return "the team was never ready"
	if kept != null:
		stations[0].press(CoopStationRows.KEPT_RUN)
	var problem: String = stations[0].press(CoopStationRows.LAUNCH)
	if problem != "":
		return problem
	flights[0] = stations[0].take_flight()
	if kept == null:
		flights[0].start_run(run_seed)
	elif flights[0].coop_run == null:
		return "the lobby launched no kept run"
	return _fly(0, flights[0])


## Every joiner whose launch has come flies to the game; "" or why one could not.
func take_launches() -> String:
	var problem: String = ""
	for player: int in range(1, stations.size()):
		if flights[player] == null and stations[player].flight != null:
			flights[player] = stations[player].take_flight()
			problem += _fly(player, flights[player])
	return problem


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


## Everyone who is there escapes the level, `player` picks a shaft on their own
## panel, and the host moves on once that pick has reached it (#2700).
func pick_from(player: int) -> String:
	for other: int in flights.size():
		if not idle.has(other):
			flights[other].coop_run.escape_for_choice({})
	var offer: Array[String] = flights[player].coop_run.state.offer()
	if offer.is_empty():
		return "player %d was offered no shaft" % player
	var kind: String = offer[offer.size() - 1]
	flights[player].coop_run.choose(kind)
	if not _until(func() -> bool:
			CoopNextLevel.follow(flights[player])  # Sends the pick, as the scene does each frame.
			return follow(0)):
		return "the host never moved on with player %d's pick" % player
	var run: CoopRun = flights[0].coop_run
	return "" if run.state.current_shaft() == kind else "player %d picked %s, the host flies %s" % [
		player, kind, run.state.current_shaft()]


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
	return _fly(player, next) == ""


## Polls until `player` is on the next level and has its ship.
func bring(player: int) -> String:
	if not _until(func() -> bool: return follow(player)):
		return "player %d never heard of the next level" % player
	var client: NetClient = flights[player].coop.client
	if not _until(func() -> bool: return client.own_ship >= 0 or client.disconnected):
		return "player %d got no answer on the next level" % player
	return "" if client.own_ship == player else "player %d flies ship %d on level %d: %s" % [
		player, client.own_ship, flights[player].level_index + 1, client.refusal]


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


func _station(_player: int) -> CoopStation:
	return AcceptanceCoopRunPair._station()


## Has `player`'s station ask for the host's lobby; "" or why it could not.
func _ask_to_join(player: int) -> String:
	return stations[player].press("%s127.0.0.1:%d" % [CoopStationRows.JOIN_LAN, stations[0].lobby_host.port])


## What `player` does on every level: nothing.
func _pilot(_player: int) -> ShipInputSource:
	return ShipInputSource.new()


func _until(done: Callable) -> bool:
	for tries: int in TRIES:
		if done.call():
			return true
		tick()
		OS.delay_usec(300)
	return false


func _fly(player: int, flight: CoopFlight) -> String:
	return flight.fly(AcceptanceCoopRunPair._session(flight), _pilot(player))
