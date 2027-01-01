extends RefCounted

## On one network a launched joiner keeps the lobby connection until the host's game has
## let them in (#3148, MP-8, MP-5), in real time over 127.0.0.1: a headset that answers
## nothing while it builds the level is waited for, one that crashed is named once ENet
## gives its connection up, and the launches still go out one at a time in ship order.

const RUN_SEED: int = 3148
## Longer than the 5 seconds after which ENet, left to itself, gives a connection up.
const BUILD_MSEC: int = 6000
## PRF-7's limit for building a level.
const LONGEST_BUILD_MSEC: int = 8000
## A patience a test can wait out, as `ConnectionRules` has it.
const SHORT: Array[int] = [500, 600]
## The waits between ENet's tries double, so it may notice only after twice the time.
const SHORT_LIMIT_MSEC: int = 3000


func test_a_pilot_silent_for_six_seconds_while_building_is_waited_for() -> String:
	var team: CoopWaitingTeam = CoopWaitingTeam.new()
	var problem: String = team.launch_all_but(1, 2)
	if problem == "" and team.flights[0].coop.lobby._way.rules.timeout_min_msec <= LONGEST_BUILD_MSEC:
		problem = "a level may take %d ms to build, longer than the host waits for an answer" % LONGEST_BUILD_MSEC
	if problem == "":
		_pass(team, BUILD_MSEC)
		if team.flights[0].end_reason != "":
			problem = "the host gave up on them: '%s'" % team.flights[0].end_reason
		elif not team.flights[0].coop.lobby.holds(1):
			problem = "the lobby let them go"
	if problem == "":
		team.held = -1
		problem = team.take_launches()
	if problem == "" and not team._until(team.everyone_flies):
		problem = "they came and the level did not start: '%s'" % team.flights[0].end_reason
	team.stop()
	return problem


func test_a_crashed_pilot_is_named_once_enet_gives_them_up() -> String:
	for missing: int in [1, 2]:
		var team: CoopWaitingTeam = CoopWaitingTeam.new()
		team.held = missing
		var problem: String = team.launch(3, RUN_SEED)
		if problem == "":
			_hurry(team.flights[0].coop.lobby)
			problem = _wait_for_launch(team, missing)
		if problem == "":
			_pass(team, SHORT_LIMIT_MSEC)  # Nobody answers for them, and nobody says goodbye.
			if team.flights[0].end_reason != "Pilot %d did not reach the game" % (missing + 1):
				problem = "the host reads '%s'" % team.flights[0].end_reason
		team.stop()
		if problem != "":
			return "pilot %d: %s" % [missing + 1, problem]
	return ""


func test_three_joiners_get_their_launch_in_turn_and_leave_the_lobby_once_in() -> String:
	var team: CoopWaitingTeam = CoopWaitingTeam.new()
	var problem: String = ""
	for turn: int in [1, 2, 3]:
		if turn == 1:
			problem = team.launch_all_but(1, 4)
		elif problem == "":
			team.held = turn
			problem = team.take_launches()
			if problem == "":
				problem = _wait_for_launch(team, turn)
		if problem != "":
			break
		team.fly_on(200)
		var lobby: CoopLobbyHost = team.flights[0].coop.lobby
		for player: int in [1, 2, 3]:
			if lobby.holds(player) != (player >= turn) or lobby.lost_on_way(player):
				problem = "on pilot %d's turn the lobby holds pilot %d: %s, lost: %s" % [turn + 1, player + 1,
					lobby.holds(player), lobby.lost_on_way(player)]
			if player > turn and team.stations[player].flight != null:
				problem = "pilot %d had their launch on pilot %d's turn" % [player + 1, turn + 1]
	if problem == "":
		team.held = -1
		problem = team.take_launches()
	if problem == "" and not team._until(team.everyone_flies):
		problem = "the level did not start: '%s'" % team.flights[0].end_reason
	for player: int in [1, 2, 3]:
		if problem == "" and team.flights[player].coop.client.own_ship != player:
			problem = "pilot %d flies ship %d" % [player + 1, team.flights[player].coop.client.own_ship]
		if problem == "" and team.flights[player].coop.lobby_guest != null:
			problem = "pilot %d is in the game and still in the lobby" % (player + 1)
	team.stop()
	return problem


## The launch's show at the base lasts seconds, before the level is built.
func test_a_pilot_at_the_base_answers_while_the_launch_plays() -> String:
	var host: CoopBasePilot = CoopBasePilot.new(RUN_SEED)
	var joiner: CoopBasePilot = CoopBasePilot.new(RUN_SEED)
	var both: Array[CoopBasePilot] = [host, joiner]
	var problem: String = CoopBasePilot.launch_together(host, joiner)
	if problem == "":
		_hurry(host.hub.coop.lobby_host if host.hub.coop.lobby_host != null else host.hub.coop.flight.lobby_host)
		if not CoopBasePilot.until([host] as Array[CoopBasePilot], func() -> bool:
				joiner.hub.step_coop(ShipState.TICK_DT)  # Never `launch`: the view is not dark yet.
				return joiner.level_start.coop != null):
			problem = "the launch never reached the joiner"
	if problem == "":
		var until_msec: int = Time.get_ticks_msec() + SHORT_LIMIT_MSEC
		while Time.get_ticks_msec() < until_msec:
			host.step()
			joiner.hub.step_coop(ShipState.TICK_DT)
			OS.delay_msec(5)
		if not host.flight().coop.lobby.holds(1):
			problem = "the host lost a pilot whose launch was playing"
	for pilot: CoopBasePilot in both:
		pilot.stop()
	return problem


func test_a_launch_that_is_never_flown_leaves_the_lobby() -> String:
	var team: CoopWaitingTeam = CoopWaitingTeam.new()
	var problem: String = team.launch_all_but(1, 2)
	if problem == "":
		var flight: CoopFlight = team.stations[1].take_flight()
		if flight.lobby_guest == null:
			problem = "the flight did not keep the lobby"
		flight.stop()
		if flight.lobby_guest != null:
			problem = "the flight stopped and kept the lobby"
		team.fly_on(1000)
		if problem == "" and not team.flights[0].coop.lobby.lost_on_way(1):
			problem = "the host never saw them go"
	team.stop()
	return problem


## The host flies on for `msec` of real time while the held pilot does nothing; the
## team's own clock, which the 20 seconds count on, goes as fast.
func _pass(team: CoopWaitingTeam, msec: int) -> void:
	var from: int = Time.get_ticks_msec()
	var clock: float = team.now_msec
	while Time.get_ticks_msec() - from < msec and team.flights[0].end_reason == "":
		team.now_msec = clock + Time.get_ticks_msec() - from
		team.tick()
		OS.delay_msec(5)


func _wait_for_launch(team: CoopWaitingTeam, player: int) -> String:
	var problem: Array[String] = [""]
	var came: bool = team._until(func() -> bool:
		problem[0] = team.take_launches()
		return problem[0] != "" or team.stations[player].flight != null)
	return problem[0] if came else "pilot %d never had their launch" % (player + 1)


## Has `lobby` give a launched pilot up sooner than the shipped patience.
static func _hurry(lobby: CoopLobbyHost) -> void:
	lobby._way.rules.timeout_min_msec = SHORT[0]
	lobby._way.rules.timeout_max_msec = SHORT[1]
