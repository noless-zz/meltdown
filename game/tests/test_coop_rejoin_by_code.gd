extends RefCounted

## A player who came in by room code rejoins (#2963, MP-4, MP-8, RUN-1, MP-5),
## the remote player of gate G5: a room server, the host and the players all in
## this process over 127.0.0.1. The player by code drops on level 1, the team
## flies on to level 2, and their Rejoin takes a new seat in the same room,
## asks the run's door through it, and flies their own ship on level 2 through
## the relay with every later hash matching. A drop and a return within one
## level work by code too.

const STEPS: GDScript = preload("res://tests/coop_rejoin_steps.gd")
const RUN_SEED: int = 2964


func test_a_player_by_code_dropped_on_level_one_rejoins_on_level_two() -> String:
	var team: CoopCodeTeam = CoopCodeTeam.new()
	team.by_code = [2]
	var offers: Array[CoopRejoin] = []
	var problem: String = team.start(3, RUN_SEED)
	if problem == "":
		problem = team.fly_in_step(60)
	if problem == "":
		problem = STEPS.drop(team, 2, offers)
	# The host's station hands its room to the game at launch, so the code is read from the game's relay.
	var host_code: String = ""
	if not team.flights.is_empty() and team.flights[0] != null and team.flights[0].relay != null:
		host_code = team.flights[0].relay.code()
	if problem == "" and (offers[0].room_code == "" or offers[0].room_code != host_code):
		problem = "the offer names room %s, the host's game is in room '%s'" % [offers[0].room_code, host_code]
	if problem == "" and not team.server_holds(1, 0):
		problem = "the dropped player's seat stayed taken"
	if problem == "":
		problem = team.pick_and_move_on()
	if problem == "":
		problem = team.bring(1)
	if problem == "":
		problem = team.fly_in_step(120)
	var relayed: int = 0
	if problem == "":
		problem = STEPS.rejoin(team, 2, offers[0])
	if problem == "" and team.flights[2].level_index != 1:
		problem = "the player by code came back on level index %d" % team.flights[2].level_index
	if problem == "":
		problem = STEPS.same_run(team, 2)
	if problem == "":
		relayed = team.relayed_bytes(2)
		problem = team.fly_in_step(240)
	if problem == "" and team.relayed_bytes(2) <= relayed:
		problem = "the player back sent nothing through the relay"
	if problem == "" and not team.server_holds(1, 1):
		problem = "the server holds %d rooms and %d seats" % [team.service.registry.open_rooms(),
			team.service.relay.seated()]
	team.stop()
	return problem


func test_a_player_by_code_drops_and_returns_within_one_level() -> String:
	var team: CoopCodeTeam = CoopCodeTeam.new()
	team.by_code = [1]
	var offers: Array[CoopRejoin] = []
	var problem: String = team.start(2, RUN_SEED + 1)
	if problem == "":
		problem = team.fly_in_step(60)
	if problem == "":
		problem = STEPS.drop(team, 1, offers)
	if problem == "" and not team.server_holds(1, 0):
		problem = "the dropped player's seat stayed taken"
	if problem == "":
		problem = STEPS.rejoin(team, 1, offers[0])
	if problem == "" and (team.flights[1].rejoin == null or team.flights[1].relay == null):
		problem = "the flight back is no rejoin through the relay"
	if problem == "":
		problem = team.fly_in_step(180)
	if problem == "" and team.flights[0].coop.host.rejoins != 1:
		problem = "the host counted %d rejoins" % team.flights[0].coop.host.rejoins
	team.stop()
	return problem
