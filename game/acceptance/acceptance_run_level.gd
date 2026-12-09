class_name AcceptanceRunLevel
extends RefCounted

## The next-level hash a run step pins (`expected_next_level_hash`), worked out
## one way for the runner's checks and for their recorders (#2030, RUN-1, GEN-2,
## ARC-2, DEV-1).
##
## Before this the `run_advances` recorder built level 2 from its own copy of
## the source and session, which lost the depth #1540 added, so two values in
## `suites/m4.json` had to be set by hand from the runner's report. Now:
##
## - the runner's checks hash the session the scene built (`of_session`);
## - a recorder hashes the session `LevelStart.session_for` builds for the run's
##   current level (`of_run`), the same function the escape screen's restart
##   reaches through `LevelStart.fresh_session`, on the run the step flies
##   (`AcceptanceRunStep.run_for`). The depth, drop stream, robot scale, rules
##   and ship all come from that run, so nothing is copied.


## The source a run without shafts flies at level `index` (0 is the first):
## its seed, and its depth below the first level (#1540).
static func source(plan: RunPlan, index: int) -> String:
	return LevelSwitch.seed_source(plan.level_seed(index), 1.0, plan.depth(index))


## The level hash of `session`: everything its replay records before the
## inputs (`AcceptanceStepLevel.level_hash`).
static func of_session(session: LocalSession) -> int:
	return AcceptanceStepLevel.level_hash(session.replay)


## The level hash of the level `run` flies now, built as the scene builds it
## (`LevelStart.session_for`) under a scratch node that is freed again.
## `AcceptanceStep.NO_HASH` when the run flies nothing.
static func of_run(run: RunWiring) -> int:
	if run == null or not run.active():
		return AcceptanceStep.NO_HASH
	var level_start: LevelStart = LevelStart.new()
	level_start.run = run
	var world: Node3D = Node3D.new()
	var session: LocalSession = level_start.session_for(world, run.level_source(), null)
	world.free()
	return of_session(session) if session != null else AcceptanceStep.NO_HASH


## Moves `run` past `count` escaped levels with nothing collected, as the
## escape screen's restart does after a flight that banks nothing; a due shaft
## choice takes the first offered shaft (`RunOutcome.settle_choice`).
static func escape(run: RunWiring, count: int = 1) -> void:
	for i: int in count:
		run.after_level(ExitRule.Outcome.ESCAPED, 1.0, {})
