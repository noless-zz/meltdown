class_name RunLevelEnd
extends RefCounted

## How a `RunWiring` level ends and how a run is left early: whether a
## session has ended its level, the miners it counts as rescued, the source
## flown after it, and the menu's "Return to base" and the shaft panel's
## suspend row. Split out of `run_wiring.gd` (#2491, DEV-1) to keep it well
## under 300 lines; every function works on the `RunWiring` it is handed, so
## the run's state stays in one place and its log lines are unchanged.


## How many miners `sim` has rescued so far; 0 when it flies without rescue.
## With two or more ships only the miners in ships that escaped count
## (`MinerRescue.counted`, COOP-4, #2289).
static func rescued_in(sim: Sim) -> int:
	return MinerRescue.counted(sim)


## True when a session with `outcome` and ship `hull` has ended its level:
## escaped, or the ship is lost.
static func ends_level(outcome: int, hull: float) -> bool:
	return outcome == ExitRule.Outcome.ESCAPED or hull <= 0.0


## Whether `sim`'s level has ended for a player whose ship has `hull` left.
## One ship: `ends_level`, as always. Two or more (COOP-4, #2289): only once
## the level is decided, so a destroyed player waits while a teammate flies.
static func ends_level_in(sim: Sim, hull: float) -> bool:
	if sim.ships.size() > 1:
		return sim.outcome() != ExitRule.Outcome.RUNNING
	return ends_level(sim.outcome(), hull)


## The source after a session ended with `session`: the run's next level when
## it ended its level, otherwise the current one again.
static func after_session(run: RunWiring, session: LocalSession) -> String:
	return run.after_level(session.sim.outcome(), session.current_ship().hull, session.sim.collected.duplicate(),
		rescued_in(session.sim))


## The menu's "Return to base" (#1246, RUN-7, CRF-2): ends the run as a
## destroyed ship does (`RunOutcome.lose`), and deletes a suspended-run save
## so it cannot come back. False, changing nothing, without a run in flight.
static func abandon(run: RunWiring) -> bool:
	if not run.active():
		return false
	run.escape_taken = false
	RunOutcome.lose(run, "abandoned")
	if run.saves != null and run.saves.has_save() and not run.saves.discard():
		print("%s: %s" % [RunWiring.LOG_PREFIX, run.saves.message])
	return true


## The shaft panel's suspend row (#1107, RUN-8): saves the run at its choice
## through `RunSuspend` and leaves it, so the hub opens. False, changing
## nothing, when the save is refused.
static func suspend(run: RunWiring) -> bool:
	if not RunSuspend.save(run):
		return false
	run.suspended = true
	run.escape_taken = false
	run.state = null
	return true
