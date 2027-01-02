extends RefCounted

## Why a co-op run's first level does not start, on the host (#3101, MP-8, MP-4,
## MP-1). Teams of two to four over 127.0.0.1, by address or by room code: each
## pilot in turn never comes, and the host reads their number, the one the
## waiting sign showed. Of a pilot who has gone it reads so within a second, as it
## does when the room-code server goes; one who is only slow keeps the full 20
## seconds. On this network the lobby connection tells (#3148), and what it does in
## real time is in `test_coop_lost_on_way`.

const RUN_SEED: int = 3101
const SOON_MSEC: int = 1000
const PARTS: GDScript = preload("res://tests/test_relay_parts.gd")


## The server loses the first part of the next packet that goes as parts.
class LosingRelay:
	extends RoomRelay

	var lost: int = 0

	func from_host(host: Object, number: int, packet: PackedByteArray, lane: int = 0) -> String:
		if lost == 0 and RelayFrames.unwrap(packet).get("channel") == RelayFrames.PART_CHANNEL:
			lost += 1
			return ""
		return super(host, number, packet, lane)


func test_on_this_network_a_pilot_gone_after_their_launch_is_named_within_a_second() -> String:
	for players: int in [2, 3, 4]:
		for missing: int in range(1, players):
			var team: CoopWaitingTeam = CoopWaitingTeam.new()
			var problem: String = team.launch_all_but(missing, players)
			if problem == "":
				team.stations[missing].stop()
				problem = _ends_soon(team, "Pilot %d did not reach the game" % (missing + 1))
			team.stop()
			if problem != "":
				return "pilot %d of %d: %s" % [missing + 1, players, problem]
	return ""


func test_on_this_network_a_pilot_who_never_comes_is_waited_for_the_full_time() -> String:
	for missing: int in [1, 2, 3]:
		var team: CoopWaitingTeam = CoopWaitingTeam.new()
		var problem: String = team.launch_all_but(missing, 4)
		if problem == "":
			problem = _waits_the_full_time(team, "Pilot %d did not reach the game" % (missing + 1))
		team.stop()
		if problem != "":
			return "pilot %d: %s" % [missing + 1, problem]
	return ""


## Lobby names are out of order once pilot 2 left and another came: the new one,
## last in the lobby, takes the free name.
func test_the_number_is_the_signs_when_a_pilot_left_the_lobby() -> String:
	var team: CoopWaitingTeam = CoopWaitingTeam.new()
	var problem: String = team.launch_all_but(1, 3)
	if problem == "":
		team.flights[0].coop.lobby.lobby.players[1].name = "Pilot 3"
		team.flights[0].coop.lobby.lobby.players[2].name = "Pilot 2"
		team.stations[1].stop()
		problem = _ends_soon(team, "Pilot 2 did not reach the game")
	team.stop()
	return problem


func test_by_code_a_pilot_gone_after_their_launch_is_named_within_a_second() -> String:
	for players: int in [2, 3, 4]:
		for missing: int in range(1, players):
			var team: CoopWaitingTeam = CoopWaitingTeam.new()
			team.by_code.assign(range(1, players))
			var problem: String = team.launch_all_but(missing, players)
			if problem == "":
				team.stations[missing].stop()
				problem = _ends_soon(team, "Pilot %d did not reach the game" % (missing + 1))
			team.stop()
			if problem != "":
				return "pilot %d of %d: %s" % [missing + 1, players, problem]
	return ""


func test_a_pilot_who_leaves_before_the_start_is_named_within_a_second() -> String:
	for by_code: Array in [[], [1], [2]]:
		var team: CoopWaitingTeam = CoopWaitingTeam.new()
		team.by_code.assign(by_code)
		var problem: String = team.launch_all_but(2, 3)
		if problem == "":  # Pilot 2 is in the game, pilot 3 is loading.
			team.flights[1].stop()
			team.idle.append(1)
			problem = _ends_soon(team, "Pilot 2 left before the level started")
		team.stop()
		if problem != "":
			return "by code %s: %s" % [by_code, problem]
	return ""


## Pilot 3 goes while the launch is still pilot 2's.
func test_a_pilot_who_leaves_before_their_launch_is_named_within_a_second() -> String:
	for by_code: Array in [[], [1, 2]]:
		var team: CoopWaitingTeam = CoopWaitingTeam.new()
		team.by_code.assign(by_code)
		var problem: String = team.launch_all_but(1, 3)
		if problem == "":
			team.stations[2].stop()
			problem = _ends_soon(team, "Pilot 3 left before the level started")
		team.stop()
		if problem != "":
			return "by code %s: %s" % [by_code, problem]
	return ""


func test_the_room_servers_end_ends_the_wait_with_its_reason() -> String:
	for by_code: Array in [[1], [2]]:  # The pilot who is in, and the one who is missing.
		var team: CoopWaitingTeam = CoopWaitingTeam.new()
		team.by_code.assign(by_code)
		var problem: String = team.launch_all_but(2, 3)
		if problem == "":
			team.close_server()
			problem = _ends_soon(team, "the room-code server closed the connection")
		team.stop()
		if problem != "":
			return "by code %s: %s" % [by_code, problem]
	return ""


## Nobody came through the room, so its end is nothing to them.
func test_a_team_on_this_network_waits_on_without_the_room_server() -> String:
	var team: CoopWaitingTeam = CoopWaitingTeam.new()
	var problem: String = team.launch_all_but(1, 2)
	if problem == "":
		team.close_server()
		problem = _comes_after_nineteen_seconds(team)
	if problem == "" and team.flights[0].relay.problem() == "":
		problem = "test is wrong: the room never ended"
	team.stop()
	return problem


func test_a_slow_pilot_by_code_has_the_full_time_and_a_stranger_changes_nothing() -> String:
	var team: CoopWaitingTeam = CoopWaitingTeam.new()
	team.by_code = [1]
	var problem: String = team.launch_all_but(1, 2)
	if problem == "":
		problem = _stranger_is_turned_away(team)
	if problem == "":
		problem = _comes_after_nineteen_seconds(team)
	team.stop()
	return problem


## A stranger on their way out may still hold a seat when the seats are counted.
func test_a_strangers_seat_counted_at_the_launch_does_not_end_the_wait() -> String:
	var team: CoopWaitingTeam = CoopWaitingTeam.new()
	team.by_code = [1]
	var problem: String = team.launch_all_but(1, 2)
	if problem == "":
		team.flights[0]._start_wait._seats += 1
		problem = _comes_after_nineteen_seconds(team)
	team.stop()
	return problem


func test_a_next_level_goes_on_without_the_room_server_or_a_pilot() -> String:
	var team: CoopWaitingTeam = CoopWaitingTeam.new()
	team.by_code = [2]
	var problem: String = team.start(3, RUN_SEED)
	if problem == "":
		problem = team.pick_and_move_on()
	if problem == "":
		problem = team.bring(1)
	if problem == "":
		team.flights[2].stop()
		team.idle.append(2)
		team.close_server()
		var handoff: CoopHandoff = team.flights[0].coop.handoff
		if handoff == null:
			return "test is wrong: level 2 waited for nobody"
		handoff.arrive_msec = handoff.waited_msec + 2000  # Not the shipped 30 s.
		team.fly_on(3000)
		if team.flights[0].end_reason != "" or team.flights[0].coop.waiting():
			problem = "level 2 waits %s, ended '%s'" % [team.flights[0].coop.waiting(), team.flights[0].end_reason]
	team.stop()
	return problem


func test_a_launch_that_lost_a_part_gives_both_pilots_the_reason() -> String:
	var team: CoopWaitingTeam = CoopWaitingTeam.new()
	team.by_code = [1]
	team.ship_text = PARTS.armed_ship()
	var relay: LosingRelay = LosingRelay.new()
	team.service.relay = relay
	var problem: String = team.launch(2, RUN_SEED)
	if problem == "":
		problem = _ends_soon(team, "Pilot 2 did not reach the game")
	var joiner: String = team.stations[1].join_problem if problem == "" else ""
	if problem == "" and (relay.lost != 1 or not joiner.begins_with("a packet was lost on the way")):
		problem = "%d parts were lost and the joiner reads '%s'" % [relay.lost, joiner]
	team.stop()
	return problem


## The host's level ends within a second of now with `reason`.
func _ends_soon(team: CoopWaitingTeam, reason: String) -> String:
	if team.flights[0].end_reason != "":
		return "it had ended before: '%s'" % team.flights[0].end_reason
	var took: int = team.fly_on(SOON_MSEC)
	return "" if team.flights[0].end_reason == reason else "after %d ms the host reads '%s'" % [
		took, team.flights[0].end_reason]


## The host waits the 20 seconds from the launch, no less, then reads `reason`.
func _waits_the_full_time(team: CoopWaitingTeam, reason: String) -> String:
	team.fly_on(SOON_MSEC)
	team.now_msec = CoopFlight.START_WAIT_MSEC - 2 * SOON_MSEC + team.waits_from_msec
	if team.fly_on(100) < 100:
		return "the host gave up early: '%s'" % team.flights[0].end_reason
	team.fly_on(2 * SOON_MSEC)
	return "" if team.flights[0].end_reason == reason else "the host reads '%s'" % team.flights[0].end_reason


## The held pilot loads for 19 of the 20 seconds, then flies.
func _comes_after_nineteen_seconds(team: CoopWaitingTeam) -> String:
	team.fly_on(2 * SOON_MSEC)
	team.now_msec = CoopFlight.START_WAIT_MSEC - SOON_MSEC + team.waits_from_msec
	team.fly_on(100)
	if team.flights[0].end_reason != "":
		return "the host gave up on a slow pilot: '%s'" % team.flights[0].end_reason
	var slow: int = team.held
	team.held = -1
	var problem: String = team.take_launches()
	team.fly_on(SOON_MSEC - 200)
	if problem == "" and (team.flights[0].coop.waiting() or team.flights[0].end_reason != ""):
		problem = "pilot %d came and the level did not start: '%s'" % [slow + 1, team.flights[0].end_reason]
	return problem


## Someone else types the code while the level waits, and leaves again.
func _stranger_is_turned_away(team: CoopWaitingTeam) -> String:
	var stranger: CoopRelay = CoopRelay.joining("127.0.0.1", team.service.port, team.flights[0].relay.code())
	var guest: CoopLobbyGuest = CoopLobbyGuest.new()
	guest.start("127.0.0.1", stranger.local_port(), "Stranger", "")
	for tick: int in 120:
		stranger.poll()
		guest.poll()
		team.tick()
	var told: String = guest.problem
	guest.stop()
	stranger.stop()
	team.fly_on(SOON_MSEC)
	if told == "":
		return "test is wrong: the stranger was not turned away"
	return "" if team.flights[0].end_reason == "" else "a stranger ended the wait: '%s'" % team.flights[0].end_reason
