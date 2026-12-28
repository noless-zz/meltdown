class_name CoopRunKeep
extends RefCounted

## Keeps a co-op team's run on the host's headset from one day to another
## (#3206, RUN-8, MP-1, decision record 0027), as `RunSuspend` does for a solo
## run: `save` writes the run at its shaft choice, `rebuild` gives the same run
## back, standing at that choice, and `follow` lets the save go once the run is
## under way again, so that a run lost after that cannot be brought back.
##
## Beside `main.gd` with `CoopRun`, because it joins the core run to the `meta/`
## save. A `CoopRun` has no `saves` of its own: that is the solo run's store, and
## with one the shaft panel would offer the solo suspend row.

const LOG_PREFIX: String = "Meltdown: co-op run"


## Writes `run`, the host's at its open shaft choice, to `store`. Returns "" or
## why nothing was written: it is no host's run, its choice is not open, or the
## store refuses.
static func save(run: CoopRun, store: CoopRunSaveStore) -> String:
	if not run.is_host:
		return "only the host keeps the team's run"
	if not run.awaits_choice():
		return "a team's run is suspended only at the shaft choice"
	var saved: CoopRunSave = CoopRunSave.new()
	saved.run_seed = run.state.plan.run_seed
	saved.next_level = run.state.current_depth()
	saved.levels = run.state.plan.level_count()
	saved.first = run.state.first_shaft()
	saved.chosen = run.state.chosen_so_far()
	if not store.save(saved):
		return store.message
	print("%s %d suspended before level %d of %d" % [LOG_PREFIX, saved.run_seed, saved.next_level, saved.levels])
	return ""


## The host's run that `store` keeps, at the shaft choice it was suspended at.
## The save stays until `follow` sees the run fly. Null, with `store.message`
## set, when none is kept or this build's run file or shafts do not fit it.
static func rebuild(store: CoopRunSaveStore) -> CoopRun:
	var saved: CoopRunSave = store.read()
	if saved == null:
		return null
	var run: CoopRun = CoopRun.new(saved.run_seed, true, saved.levels)
	if run.state == null:
		store.message = run.error
		return null
	var state: RunState = RunState.resumed(run.state.plan, run.shafts, null, saved.next_level, saved.chosen, saved.first)
	if state.error != "":
		store.message = "the kept team run does not fit this build: %s" % state.error
		return null
	run.stand_at(state)
	run.kept = store
	return run


## Once per frame while a level is flown: discards the save `flight`'s run came
## from once its game has started with everyone in. A launch that fails never
## gets here. A file that cannot be deleted is tried again on the next level.
static func follow(flight: CoopFlight) -> void:
	var run: CoopRun = flight.coop_run if flight != null else null
	if run == null or run.kept == null or run.kept_tried == flight.level_index \
			or flight.coop == null or flight.coop.waiting():
		return
	run.kept_tried = flight.level_index
	if run.kept.discard():
		run.kept = null
	else:
		print("%s %d flies on, but its save stays: %s" % [LOG_PREFIX, run.state.plan.run_seed, run.kept.message])
