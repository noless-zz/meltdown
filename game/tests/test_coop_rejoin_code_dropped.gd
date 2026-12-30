extends RefCounted

## The seat of a player who rejoined by room code (#3117, MP-8, MP-4): when the
## host's game drops them, on whatever level they came back, their seat in the
## room is free again and they read the same reason as a player dropped after a
## first join. A seat is not freed by the run's door or by the game of a level
## the team has left. A room server, the host and the player all run in this
## process over 127.0.0.1.

const STEPS: GDScript = preload("res://tests/coop_rejoin_steps.gd")
const RUN_SEED: int = 3117
const REASON: String = "the host left the game"


func test_a_first_join_dropped_by_the_host_frees_the_seat() -> String:
	var team: CoopCodeTeam = _team()
	var problem: String = team.start(2, RUN_SEED)
	if problem == "":
		problem = team.fly_in_step(60)
	if problem == "":
		problem = _dropped_by_the_host(team)
	team.stop()
	return problem


func test_a_player_back_on_level_two_dropped_by_the_host_frees_the_seat() -> String:
	var team: CoopCodeTeam = _team()
	var problem: String = _back_on_level_two(team)
	if problem == "":
		problem = _dropped_by_the_host(team)
	team.stop()
	return problem


func test_a_player_back_on_level_two_keeps_the_seat_into_level_three() -> String:
	var team: CoopCodeTeam = _team()
	var problem: String = _back_on_level_two(team)
	if problem == "":
		problem = team.pick_and_move_on()
	if problem == "":
		problem = team.bring(1)
	if problem == "":
		problem = team.fly_in_step(120)  # The game of level 2 has closed by now.
	if problem == "" and team.flights[0].coop.handoff != null:
		problem = "the game of level 2 stayed open"
	if problem == "" and not team.server_holds(1, 1):
		problem = "the player lost their seat on the way to level 3"
	if problem == "":
		problem = _dropped_by_the_host(team)
	team.stop()
	return problem


## The team starts level 3 without the player, and the game of level 2 closes
## while they are still on it: that is no drop from the run.
func test_a_player_slow_to_follow_keeps_the_seat_when_the_old_game_closes() -> String:
	var team: CoopCodeTeam = _team()
	var problem: String = _back_on_level_two(team)
	if problem == "":
		problem = team.pick_and_move_on()
	var host: HostedCoop = team.flights[0].coop
	if problem == "" and not team._until(func() -> bool: return host.handoff.told.has(1)):
		problem = "the player was never told of level 3"
	if problem == "":
		host.handoff.waited_msec = host.handoff.arrive_msec
		# The player goes on sending from level 2, as nobody tells them it closed.
		if not team._until(func() -> bool: return host.handoff == null and host.host.sim.tick >= 60):
			problem = "level 3 did not start without the player"
	if problem == "" and not team.server_holds(1, 1):
		problem = "the seat went with the game of level 2"
	if problem == "":
		problem = team.bring(1)
	if problem == "":
		problem = team.fly_in_step(120)
	team.stop()
	return problem


func _team() -> CoopCodeTeam:
	var team: CoopCodeTeam = CoopCodeTeam.new()
	team.by_code = [1]
	return team


## The player by code drops on level 1 and is back with the team on level 2.
func _back_on_level_two(team: CoopCodeTeam) -> String:
	var offers: Array[CoopRejoin] = []
	var problem: String = team.start(2, RUN_SEED)
	if problem == "":
		problem = STEPS.drop(team, 1, offers)
	if problem == "":
		problem = team.pick_and_move_on()
	if problem == "":
		problem = STEPS.rejoin(team, 1, offers[0])
	if problem == "":
		problem = team.fly_in_step(60)
	if problem == "" and (team.flights[1].level_index != 1 or not team.server_holds(1, 1)):
		problem = "the player is on level index %d with %d seats taken" % [team.flights[1].level_index,
			team.service.relay.seated()]
	return problem


## The host's game drops the player by code: "" when their seat is free and they
## read `REASON`. The flight's clock stands still, so its watch on a silent host
## cannot be what tells them.
func _dropped_by_the_host(team: CoopCodeTeam) -> String:
	var flight: CoopFlight = team.flights[1]
	if flight.ended_early(0):
		return "the flight had ended before the drop: %s" % flight.end_reason
	team.flights[0].coop.host.door.clients[1].peer_disconnect()
	if not team.server_holds(1, 0):
		return "the seat stayed taken: %d rooms, %d seats, the player reads '%s'" % [
			team.service.registry.open_rooms(), team.service.relay.seated(), flight.end_reason]
	if not team._until(func() -> bool: return flight.ended_early(0)):
		return "the player was never told"
	return "" if flight.end_reason == REASON else "the player reads '%s'" % flight.end_reason
