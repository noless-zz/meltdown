extends RefCounted

## A dropped player rejoins after the team has moved on (#2963, MP-8, RUN-1,
## MP-5): over 127.0.0.1, a player drops on level 1, the team flies on to
## level 2 without them, and their Rejoin on the Co-op station asks the run's
## door where the team is, brings their run up to the host's and flies their
## own ship on level 2 with every later hash matching, and on to level 3 with
## the team. A drop and a return within one level still work as before.

const STEPS: GDScript = preload("res://tests/coop_rejoin_steps.gd")
const RUN_SEED: int = 2963


func test_a_player_dropped_on_level_one_rejoins_the_team_on_level_two() -> String:
	var team: CoopTeamFlights = CoopTeamFlights.new()
	var offers: Array[CoopRejoin] = []
	var problem: String = team.start(3, RUN_SEED)
	if problem == "":
		problem = team.fly_in_step(60)
	if problem == "":
		problem = STEPS.drop(team, 1, offers)
	if problem == "":
		problem = team.pick_and_move_on()
	if problem == "":
		problem = team.bring(2)
	if problem == "":
		problem = team.fly_in_step(120)
	if problem == "" and offers[0].level_index != 0:
		problem = "the offer names level index %d" % offers[0].level_index
	if problem == "":
		problem = STEPS.rejoin(team, 1, offers[0])
	if problem == "" and (team.flights[1].rejoin != null or team.flights[1].level_index != 1):
		problem = "the flight back flies level index %d, as a rejoin of the same level %s" % [
			team.flights[1].level_index, team.flights[1].rejoin != null]
	if problem == "":
		problem = STEPS.same_run(team, 1)
	if problem == "":
		problem = team.fly_in_step(240)
	if problem == "" and team.flights[0].coop.host.slots.is_empty(1):
		problem = "ship 1 still counts as dropped with its player back"
	team.stop()
	return problem


func test_the_player_back_flies_on_to_level_three_with_the_team() -> String:
	var team: CoopTeamFlights = CoopTeamFlights.new()
	var offers: Array[CoopRejoin] = []
	var problem: String = team.start(2, RUN_SEED + 1)
	if problem == "":
		problem = STEPS.drop(team, 1, offers)
	if problem == "":
		problem = team.pick_and_move_on()
	if problem == "":
		problem = team.fly_in_step(60)
	if problem == "":
		problem = STEPS.rejoin(team, 1, offers[0])
	if problem == "":
		problem = team.fly_in_step(120)
	if problem == "":
		problem = team.pick_from(1)  # The player back picks the shaft into level 3.
	if problem == "":
		problem = team.bring(1)
	if problem == "":
		problem = team.fly_in_step(120)
	if problem == "" and team.flights[1].level_index != 2:
		problem = "the player back flies level index %d" % team.flights[1].level_index
	if problem == "":
		problem = STEPS.same_run(team, 1)
	team.stop()
	return problem


func test_a_drop_and_a_return_within_one_level_work_as_before() -> String:
	var team: CoopTeamFlights = CoopTeamFlights.new()
	var offers: Array[CoopRejoin] = []
	var problem: String = team.start(2, RUN_SEED + 2)
	if problem == "":
		problem = team.fly_in_step(60)
	if problem == "":
		problem = STEPS.drop(team, 1, offers)
	if problem == "" and offers[0].lobby_port <= 0:
		problem = "the offer knows no door to ask"
	if problem == "":
		problem = STEPS.rejoin(team, 1, offers[0])
	if problem == "" and (team.flights[1].rejoin == null or team.flights[1].level_index != 0):
		problem = "the flight back is no rejoin of level 1"
	if problem == "":
		problem = team.fly_in_step(180)
	if problem == "" and team.flights[0].coop.host.rejoins != 1:
		problem = "the host counted %d rejoins" % team.flights[0].coop.host.rejoins
	team.stop()
	return problem
