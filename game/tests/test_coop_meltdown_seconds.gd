extends RefCounted

## The team's Reactor Hands lengthen the one meltdown they share by the most that any
## launched pilot's crew gives (#3251, CRW-1, CRW-3, RUN-5, MP-1, MP-2, ARC-2), over
## 127.0.0.1: from the bases into the game, on the countdown itself on every headset,
## and on the run's later levels when the pilot who brought the seconds is gone.

const STEPS: GDScript = preload("res://tests/coop_rejoin_steps.gd")
const SHIP: String = "res://data/ships/default_ship.json"
const RUN_SEED: int = 3251
const FLOWN_TICKS: int = 130
const MOST_FRAMES: int = 12000
## How far from the reactor's surface the two ships start, in metres.
const AWAY: float = 6.0


## A team whose players' crews bring the seconds in `seconds`.
class CrewedTeam extends CoopTeamFlights:
	var seconds: Array[int] = []

	func _station(player: int) -> CoopStation:
		var station: CoopStation = CoopStation.new(func() -> String:
			return ReplayShipLines.ship_text(null, ShipLoadout.from_data({"primary": []}), 0, seconds[player]))
		station.beacon_address = "127.0.0.1"
		station.beacon_port = 9
		return station


func test_each_base_sends_its_own_crews_seconds_and_the_larger_counts() -> String:
	var hand: String = "reactor_hand"
	var problem: String = _launch_from_bases([hand], [hand, hand, "cargo_rigger"], 10)
	if problem == "":
		problem = _launch_from_bases([hand, hand, hand, hand, hand], [hand], 20)
	return problem if problem != "" else _launch_from_bases(["cargo_rigger"], ["shield_tech"], 0)


func test_the_countdown_starts_as_much_longer_on_both_headsets() -> String:
	for seconds: Array in [[0, 0], [5, 20], [15, 5]]:
		var problem: String = _blow_the_reactor(seconds)
		if problem != "":
			return "with crews of %s seconds: %s" % [seconds, problem]
	return ""


func test_the_seconds_stay_when_the_pilot_who_brought_them_is_gone() -> String:
	var team: CrewedTeam = CrewedTeam.new()
	team.seconds = [0, 20, 5]
	var offers: Array[CoopRejoin] = []
	var problem: String = team.start(3, RUN_SEED)
	if problem == "":
		problem = _team_has(team, 20, "level 1")
	if problem == "":
		problem = STEPS.drop(team, 1, offers)
	if problem == "":
		problem = team.pick_and_move_on()
	if problem == "":
		problem = team.bring(2)
	if problem == "":
		problem = team.fly_in_step(120)
	if problem == "":
		problem = _team_has(team, 20, "level 2 without player 1")
	if problem == "":
		problem = STEPS.rejoin(team, 1, offers[0])
	if problem == "":
		problem = team.fly_in_step(120)
	if problem == "":
		problem = _team_has(team, 20, "level 2 with player 1 back")
	team.stop()
	return problem


func _launch_from_bases(host_crew: Array[String], joiner_crew: Array[String], want: int) -> String:
	var pilots: Array[CoopBasePilot] = [CoopBasePilot.new(2413, [RUN_SEED]), CoopBasePilot.new(12345, [RUN_SEED])]
	var crews: Array[Array] = [host_crew, joiner_crew]
	for player: int in 2:
		for index: int in crews[player].size():
			pilots[player].level_start.run.profile.crew.append(
				{Profile.CREW_ID: "own-%d" % index, Profile.CREW_ROLE: crews[player][index]})
	var problem: String = CoopBasePilot.fly_together(pilots[0], pilots[1], FLOWN_TICKS)
	for pilot: CoopBasePilot in pilots:
		if problem != "":
			break
		var client: NetClient = pilot.flight().coop.client
		if client.sim.reactor.crew_seconds != want or (client.sim.crew == null) != (want == 0):
			problem = "%s and %s gave the team %d seconds, not %d" % [host_crew, joiner_crew,
				client.sim.reactor.crew_seconds, want]
		elif client.hash_checks < 1 or not client.desyncs.is_empty():
			problem = "%d hashes matched, desyncs %s" % [client.hash_checks, client.desyncs]
	for pilot: CoopBasePilot in pilots:
		pilot.stop()
	return problem


## A run's real level, whose countdown follows the way out (RUN-5), flown by two
## headsets beside its reactor. Each builds the level from the launch as it arrives.
static func _blow_the_reactor(seconds: Array) -> String:
	var tuning: ShipTuning = LocalSession.load_tuning(SHIP)
	var ships: Array[String] = []
	for ship: int in 2:
		ships.append(ReplayShipLines.ship_text(tuning, tuning.loadout, 0, seconds[ship]))
	var launch: CoopLaunch = CoopLaunch.new(RUN_SEED, RUN_SEED, ships)
	var sent: Dictionary = CoopLobbyMessages.decode(CoopRunMessages.encode_launch(launch))
	var firing: FlowInput = FlowInput.new()
	firing.input.fire_primary = true
	var games: Array[HostedCoop] = [HostedCoop.new(), HostedCoop.new()]
	var problem: String = games[0].open(_beside_the_reactor(launch), firing, "127.0.0.1")
	if problem == "":
		problem = games[1].join(_beside_the_reactor(sent["launch"]), firing, "127.0.0.1", games[0].port())
	var started: Array[int] = [-1, -1]
	var sessions: Array[LocalSession] = []
	for player: int in 2:
		if problem == "":
			sessions.append(LocalSession.new(RUN_SEED))
			sessions[player].fly_hosted(games[player])
	var last: int = -1
	var watched: Array[int] = []
	for frame: int in MOST_FRAMES:
		if problem != "" or (last >= 0 and games.all(func(game: HostedCoop) -> bool: return game.client.sim.tick >= last)):
			break
		for player: int in 2:
			games[player].tick()
			if not watched.has(player) and games[player].client.own_ship >= 0:
				watched.append(player)  # The others' ships took `agreed_tick` in this tick.
				_watch(games[player].client, started, player)
		if last < 0 and not started.has(-1):
			last = games[0].client.sim.tick + 2 * NetHost.HASH_INTERVAL
		OS.delay_usec(300)
	if problem == "":
		problem = games[0].problems() + games[1].problems()
	if problem == "":
		problem = _judge(games, sessions, started, seconds.max())
	games[1].stop()
	games[0].stop()
	return problem


## Notes in `started` what the countdown holds on the very tick the reactor dies.
static func _watch(client: NetClient, started: Array[int], player: int) -> void:
	var recorded: Callable = client.agreed_tick
	client.agreed_tick = func(stepped: NetClient) -> void:
		if recorded.is_valid():
			recorded.call(stepped)
		if started[player] < 0 and stepped.sim.reactor.destroyed:
			started[player] = stepped.sim.reactor.meltdown_ticks_left


static func _judge(games: Array[HostedCoop], sessions: Array[LocalSession], started: Array[int], extra: int) -> String:
	var plain: ReactorState = games[0].client.sim.reactor.fresh_copy()  # Without any crew.
	if not plain.scales_with_path:
		return "the level's countdown does not follow the way out"
	# The ships only shoot, so the way out is as long as when the reactor died.
	var want: int = plain.meltdown_ticks_for_path(EscapePath.longest_for_ships(games[0].client.sim)) \
		+ extra * ReactorState.TICKS_PER_SECOND
	if started != [want, want]:
		return "the countdowns started at %s ticks, not %d" % [started, want]
	for player: int in 2:
		var client: NetClient = games[player].client
		if client.hash_checks < 2 or not client.desyncs.is_empty():
			return "player %d matched %d hashes, desyncs %s" % [player, client.hash_checks, client.desyncs]
		# What the cockpit and the signs, and then the end screens, read.
		var shown: float = MeltdownWiring.seconds_left(sessions[player].sim.reactor)
		var at_end: float = EscapeEndWiring.seconds_left(sessions[player])
		var flown: float = float(client.sim.reactor.meltdown_ticks_left) / ReactorState.TICKS_PER_SECOND
		if at_end != flown or absf(shown - flown) > 1.0:
			return "player %d reads %s s in flight and %s s at the end, the game holds %s" % [player, shown, at_end, flown]
	return ""


## The level of `launch` with no robots and a reactor one shot destroys, both ships
## facing it from the first clear side.
static func _beside_the_reactor(launch: CoopLaunch) -> Replay:
	var problems: Array[String] = []
	var source: Replay = ServerMain.header_from(SeedSource.write(launch.level_seed, 1.0, 1, launch.ships.size()),
		problems, RunLevelRules.load_files())
	var header: Replay = launch.header(source, problems)
	header.robots.clear()
	header.reactor.max_hull = 1.0
	header.reactor.hull = 1.0
	var walls: BoxUnion = header.walls()
	var middle: Vector3 = header.reactor.position()
	for side: Vector3 in [Vector3.BACK, Vector3.FORWARD, Vector3.LEFT, Vector3.RIGHT]:
		var start: Vector3 = middle + side * (header.reactor.radius() + AWAY)
		var beside: Vector3 = start + Vector3.UP * 2.5
		if walls.holds(start, 2.0) and walls.holds(beside, 2.0):
			header.set_start_pose(0, start, -side)
			header.set_start_pose(1, beside, middle - beside)
			break
	return header


static func _team_has(team: CrewedTeam, want: int, when: String) -> String:
	var sims: Array[Sim] = [team.flights[0].coop.host.sim]
	for player: int in team.flights.size():
		if not team.idle.has(player):
			sims.append_array([team.flights[player].coop.client.sim, team.flights[player].coop.sim()])
	for sim: Sim in sims:
		if sim.reactor.crew_seconds != want:
			return "on %s the team has %d extra seconds, not %d" % [when, sim.reactor.crew_seconds, want]
	return ""
