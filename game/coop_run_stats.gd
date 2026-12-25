class_name CoopRunStats
extends RefCounted

## Counts a co-op run in this pilot's own statistics (#2997, RUN-1, RUN-7,
## COOP-5, CRW-2), as a solo run is counted: one start when its first level
## starts here, each escape with what it banked, a win when the last level is
## escaped and a loss when every ship is lost. The host counts finished runs for
## the next run's length (`CoopRun.levels_after`), so a co-op win lengthens it too.
##
## A level that ended early for this pilot (a lost host, or they left) is still
## running in the agreed sim, so it is neither a win nor a loss. What was counted
## is kept on the `CoopRun`, which a rejoin keeps (`CoopRejoin.run`): coming
## back starts no second run and ends no level twice.
##
## Static, beside `main.gd` with `CoopFlight`; it writes with the recorder of
## the pilot's own run at the base and changes nothing else of that run.


## Once per frame while a level is flown: counts and saves the team's run as
## started, once its first level is under way here.
static func follow(level_start: LevelStart) -> void:
	var flight: CoopFlight = level_start.coop_flown
	var own: RunWiring = level_start.run
	if flight == null or flight.coop_run == null or flight.coop_run.start_counted or own == null or own.profile == null:
		return
	if flight.coop == null or flight.coop.waiting():
		return  # A game that never starts is no run.
	flight.coop_run.start_counted = true
	own.stats.run_started(own.profile, own.store)


## Banks the end of `flight`'s level, as the agreed `sim` has it, into the
## profile of `own`, the pilot's run at the base, and counts it. Saves nothing:
## the hub saves once for all of it. Returns "" or the banking problems.
static func end_level(flight: CoopFlight, own: RunWiring, sim: Sim) -> String:
	var team: CoopRun = flight.coop_run
	if team == null:
		return flight.bank(own.profile, own.roles, sim)  # One level outside a run counts nothing, as in solo.
	if sim == null or sim.outcome() == ExitRule.Outcome.RUNNING or team.ended_level >= flight.level_index:
		return ""
	team.ended_level = flight.level_index
	if sim.outcome() == ExitRule.Outcome.LOST:
		own.stats.run_lost(own.profile, null)
		return ""
	var problem: String = flight.bank(own.profile, own.roles, sim)
	own.stats.escaped(own.profile, flight.level_index, flight.banked_miners, flight.banked_components)
	if flight.level_index == team.state.plan.level_count() - 1:
		own.stats.run_won(own.profile, null)
	return problem
