extends RefCounted

## A co-op game that cannot be opened or joined brings the pilot home (#3100, MP-8,
## MP-1, RUN-7), on the run's first level and on a later one: the base opens with the
## reason on the Co-op station, whoever is on the other end reads it too, in the lobby they
## all are in again after a first level (#3331), the solo run is untouched, and what earlier escapes banked stays. Two
## pilots at their bases over 127.0.0.1 (`CoopShaftPilots`).

const TEAM_SEED: int = 3100
## An address no connection can be made to, refused at once.
const NOWHERE: String = "256.0.0.1"
const PORT_TAKEN: String = "the host could not open a port"
const NO_WAY: String = "could not connect"
## What the station says around the reason: on the first level, and once one was banked (#3208).
const NEVER: String = "The co-op game did not start: "
const KEPT: String = "The co-op game ended early: "
## Frames the other pilot may take to read why: a second, far under any wait of theirs.
const SOON: int = 60
const TRIES: int = 6000


func test_a_host_whose_first_level_cannot_open_is_home_with_the_reason() -> String:
	var team: CoopShaftPilots = CoopShaftPilots.new(TEAM_SEED)
	var before: Array[String] = [_solo(team, 0), _solo(team, 1)]
	var taken: ENetConnection = _take_port()
	var problem: String = CoopBasePilot.launch_together(team.pilots[0], team.pilots[1])
	var flight: CoopFlight = team.pilots[0].hub.coop.flight
	if problem == "":
		flight.listen_port = taken.get_local_port()
		team._frame(0, false)
		problem = _home(team, 0, flight, PORT_TAKEN)
	if problem == "":
		problem = _in_lobby(team, SOON, PORT_TAKEN)
	if problem == "" and before != [_solo(team, 0), _solo(team, 1)]:
		problem = "a solo run changed from %s to %s" % [before, [_solo(team, 0), _solo(team, 1)]]
	team.stop()
	taken.destroy()
	return problem


## The game is open here when the lobby turns the launch down, and must close again.
func test_a_launch_the_lobby_refuses_closes_the_game_and_goes_home() -> String:
	var team: CoopShaftPilots = CoopShaftPilots.new(TEAM_SEED)
	var before: String = _solo(team, 0)
	var problem: String = CoopBasePilot.launch_together(team.pilots[0], team.pilots[1])
	var flight: CoopFlight = team.pilots[0].hub.coop.flight
	var refusal: String = ""
	if problem == "":
		flight.lobby_host.lobby.launched = null  # The launch is asked for again, by a player not ready.
		flight.lobby_host.set_ready(false)
		refusal = flight.lobby_host.lobby.launch_problem()
		team._frame(0, false)
		problem = _home(team, 0, flight, refusal)
	if problem == "":
		problem = _in_lobby(team, SOON, refusal)
	if problem == "" and _solo(team, 0) != before:
		problem = "the solo run changed from %s to %s" % [before, _solo(team, 0)]
	team.stop()
	return problem


func test_a_joiner_who_cannot_join_the_first_level_is_home_with_the_reason() -> String:
	var team: CoopShaftPilots = CoopShaftPilots.new(TEAM_SEED)
	var before: String = _solo(team, 1)
	var problem: String = CoopBasePilot.launch_together(team.pilots[0], team.pilots[1])
	var station: CoopStation = team.pilots[1].hub.coop
	if problem == "" and not _until(func() -> bool: return station.flight != null, func() -> void:
			team._frame(0, false)
			station.poll(CoopShaftPilots.FRAME)):
		problem = "the launch never reached the joiner"
	if problem == "":
		var flight: CoopFlight = station.flight
		flight.address = NOWHERE
		team._frame(1, false)
		problem = _home(team, 1, flight, NO_WAY)
	if problem == "" and _solo(team, 1) != before:
		problem = "the solo run changed from %s to %s" % [before, _solo(team, 1)]
	team.stop()
	return problem


func test_a_host_whose_second_level_cannot_open_keeps_what_level_one_banked() -> String:
	var team: CoopShaftPilots = CoopShaftPilots.new(TEAM_SEED)
	var taken: ENetConnection = _take_port()
	var problem: String = team.fly_to_choice(0)
	if problem == "":
		var flight: CoopFlight = team.pilots[0].flight()
		var run: CoopRun = flight.coop_run
		run.take_vote(1, run.state.level_index, run.state.offer()[0])  # As the joiner's vote reaches the host.
		run.count_votes([1], 0)
		var next: CoopFlight = CoopNextLevel.of(flight)
		next.listen_port = taken.get_local_port()
		for frame: int in SOON:
			if not team.pilots[0].hub.is_open():
				team._frame(0, false)
		problem = _home(team, 0, next, PORT_TAKEN, KEPT)
	if problem == "" and not _until(func() -> bool: return team.pilots[1].hub.is_open(),
			func() -> void: team._frame(1, false), SOON):
		problem = "the joiner still waits at the shaft choice"
	if problem == "" and not team.station_text(1).contains("the host left the game"):
		problem = "the joiner reads \"%s\"" % team.station_text(1)
	for player: int in 2:
		if problem == "":
			problem = team.counted_once(player, 1)
	team.stop()
	taken.destroy()
	return problem


func test_a_joiner_who_cannot_join_the_second_level_keeps_what_level_one_banked() -> String:
	var team: CoopShaftPilots = CoopShaftPilots.new(TEAM_SEED)
	var problem: String = team.fly_to_choice(0)
	if problem == "":
		team.pilots[1].flight().address = NOWHERE  # The next level's flight takes it from this one.
		problem = team.pick(0)
	if problem == "" and not team.until(func() -> bool: return team.pilots[1].hub.is_open()):
		problem = "the joiner's base did not open"
	if problem == "":
		problem = _home(team, 1, null, NO_WAY, KEPT)
	if problem == "":
		problem = team.counted_once(1, 1)
	team.stop()
	return problem


## A pilot from another home hears it at once too, and in the same words. The room stays
## open with the lobby (#3331).
func test_a_joiner_by_room_code_reads_it_in_the_lobby() -> String:
	var service: RoomService = RoomService.new(RoomRegistry.new(TEAM_SEED))
	if service.start(0, "127.0.0.1") != OK:
		return "the room server did not start: %s" % service.error
	var team: CoopShaftPilots = CoopShaftPilots.new(TEAM_SEED)
	var clock: Array[float] = [0.0]
	var frame: Callable = func() -> void:
		clock[0] += CoopShaftPilots.FRAME
		service.poll(clock[0])
		for player: int in 2:
			team._frame(player, false)
	var taken: ENetConnection = _take_port()
	var problem: String = _launch_by_code(team, service.port, frame)
	if problem == "":
		var flight: CoopFlight = team.pilots[0].hub.coop.flight
		flight.listen_port = taken.get_local_port()
		var relay: CoopRelay = flight.relay
		team._frame(0, false)
		problem = _home(team, 0, flight, PORT_TAKEN)
		if problem == "":
			problem = _in_lobby(team, SOON, PORT_TAKEN, frame)
		if problem == "" and (relay == null or team.pilots[0].hub.coop.relay != relay or service.registry.open_rooms() != 1):
			problem = "the host's room did not stay open"
	team.stop()
	service.stop()
	taken.destroy()
	return problem


## On a later level the relay is handed on to the flight that fails, and closes with it.
func test_a_joiner_by_room_code_leaves_the_shaft_choice_at_once() -> String:
	var team: CoopCodeTeam = CoopCodeTeam.new()
	team.by_code = [1]
	var taken: ENetConnection = _take_port()
	var problem: String = team.start(2, TEAM_SEED)
	if problem == "":
		var joiner: CoopFlight = team.flights[1]
		joiner.ended_early(Time.get_ticks_msec())  # Starts the watch on the host, as the scene's first frame does.
		for flight: CoopFlight in team.flights:
			flight.coop_run.escape_for_choice({})
		team.flights[0].coop_run.choose(team.flights[0].coop_run.state.offer()[0])
		CoopNextLevel.of(team.flights[0]).listen_port = taken.get_local_port()
		if team.follow(0) or team.flights[0].relay != null:
			problem = "the host flies on, or keeps its room"
		elif not _until(func() -> bool: return joiner.ended_early(Time.get_ticks_msec()), team.tick, SOON):
			problem = "the joiner still waits at the shaft choice"
		elif joiner.end_reason != "the host left the game":
			problem = "the joiner reads \"%s\"" % joiner.end_reason
	team.stop()
	taken.destroy()
	return problem


static func _launch_by_code(team: CoopShaftPilots, port: int, frame: Callable) -> String:
	for pilot: CoopBasePilot in team.pilots:
		pilot.hub.coop.server_address = "127.0.0.1"
		pilot.hub.coop.server_port = port
	var host: CoopStation = team.pilots[0].hub.coop
	var joiner: CoopStation = team.pilots[1].hub.coop
	host.press(CoopStationRows.HOST)
	if not _until(func() -> bool: return host.room_code != "", frame):
		return "the host got no room code"
	joiner.press(CoopStationRows.TYPE_CODE)
	for key: String in CoopCodePad.keys_for(host.room_code):
		joiner.press(CoopStationRows.KEY + key)
	joiner.press(CoopStationRows.JOIN_CODE)
	if not _until(func() -> bool: return joiner.screen() == CoopStationRows.LOBBY, frame):
		return "the joiner never got in"
	joiner.press(CoopStationRows.READY)
	host.press(CoopStationRows.READY)
	if not _until(func() -> bool: return host.lobby.launch_problem() == "", frame):
		return "the team was never ready"
	host.press(CoopStationRows.LAUNCH)
	return ""


## "" when `player` is at the dark base, out of the game, with one line that names
## `reason` first on the Co-op station; and `flight`, when given, left nothing open.
static func _home(team: CoopShaftPilots, player: int, flight: CoopFlight, reason: String,
		words: String = NEVER) -> String:
	var pilot: CoopBasePilot = team.pilots[player]
	if not pilot.hub.is_open() or pilot.flight() != null or pilot.level_start.coop != null:
		return "player %d is not home" % player
	if pilot.hub.alpha() != 1.0 or team.ends[player].end_screen_up():
		return "player %d's base opened in view" % player
	var text: String = team.station_text(player)
	if not text.begins_with(words + reason) or text.contains("\n") or text.contains("banked") \
			or text.contains("is kept") != (words == KEPT):
		return "player %d reads \"%s\"" % [player, text]
	if pilot.hub.coop.rejoin != null:
		return "player %d is offered Rejoin to a game that never was" % player
	if flight != null and (flight.coop != null or flight.lobby_host != null or flight.relay != null or flight.previous != null):
		return "player %d's flight left something open" % player
	return ""


## "" when the joiner in the lobby reads `reason` within `frames`, and both are in it, not ready.
static func _in_lobby(team: CoopShaftPilots, frames: int, reason: String, frame: Callable = Callable()) -> String:
	var station: CoopStation = team.pilots[1].hub.coop
	var both: Callable = func() -> void:
		team._frame(0, false)
		team._frame(1, false)
	if not _until(func() -> bool: return station.ended != "", frame if frame.is_valid() else both, frames):
		return "the joiner still waits for the launch"
	if not team.station_text(1).begins_with(NEVER + reason):
		return "the joiner reads \"%s\"" % team.station_text(1)
	for pilot: CoopBasePilot in team.pilots:
		var lobby: CoopLobby = pilot.hub.coop.lobby
		if lobby == null or lobby.players.size() != 2 or lobby.players.any(func(one: CoopLobbyPlayer) -> bool: return one.ready):
			return "the lobby is %s" % ("closed" if lobby == null else lobby.describe())
	return ""


## What must not change: the run waiting at the base and the whole profile.
static func _solo(team: CoopShaftPilots, player: int) -> String:
	var run: RunWiring = team.pilots[player].level_start.run
	return "%s, %s" % [team.pilots[player].waiting_run(), run.profile.to_json()]


## A port of this machine in use, as a second game or another app would hold it.
static func _take_port() -> ENetConnection:
	var taken: ENetConnection = ENetConnection.new()
	taken.create_host_bound("*", 0, 1)
	return taken


static func _until(done: Callable, frame: Callable, tries: int = TRIES) -> bool:
	for attempt: int in tries:
		if done.call():
			return true
		frame.call()
		OS.delay_msec(1)
	return done.call()
