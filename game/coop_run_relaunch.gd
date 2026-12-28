class_name CoopRunRelaunch
extends RefCounted

## Flies a kept co-op run on from a later level, with whoever is in the lobby
## (#3207, RUN-8, MP-1, MP-2, COOP-1, decision record 0027). The host's `start`
## puts the run `CoopRunKeep.rebuild` gave on its flight, `name_level` has the
## launch say which level that is and through which shafts, and each joiner
## builds the same run from it (`joined`) or reads why it cannot (`refusal`).
##
## From there on it is a run like any other: the launched ships set the robots,
## the team votes for the next shafts and a dropped pilot can come back. It sits
## beside `main.gd` with `CoopRun`, and writes no simulation state.


## Host: `flight`, taken from the lobby, flies `run` on from where it stands
## instead of a new run. A choice still due takes the first shaft offered: the
## team's vote lives in a running game, and before the launch there is none.
## Returns "" or why not, changing nothing on the flight then.
static func start(flight: CoopFlight, run: CoopRun) -> String:
	if run == null or not run.is_host or not run.active():
		return "there is no team run to fly on"
	if run.state.needs_choice() and not run.state.choose(run.state.offer()[0]):
		return "the team run offers no shaft into level %d" % run.state.current_depth()
	run.launched_at = run.state.level_index
	run.start_counted = true  # On the evening it was first launched (#2997).
	flight.coop_run = run
	flight.run_seed = run.state.plan.run_seed
	flight.level_seed = run.state.current_level_seed()
	flight.level_index = run.state.level_index
	flight.terms = null
	print("%s %d flies on from level %d of %d through %s (seed %d)" % [CoopRunKeep.LOG_PREFIX, flight.run_seed,
		run.state.current_depth(), run.state.plan.level_count(), run.state.current_shaft(), flight.level_seed])
	return ""


## Host: has `launch` name the level `run` starts on. A run's first level needs no
## naming, nor does a level outside a run (`run` null).
static func name_level(launch: CoopLaunch, run: CoopRun) -> void:
	if run == null or run.launched_at == 0:
		return
	launch.start_index = run.launched_at
	launch.start_shafts = run.state.chosen.slice(0, run.launched_at + 1)


## Joiner: the host's run as `launch` names it, standing on the level launched.
## Null when this build plans or offers something else, or another level.
static func joined(launch: CoopLaunch) -> CoopRun:
	var run: CoopRun = CoopRun.new(launch.run_seed, false, launch.levels)
	if launch.start_index > 0:
		if run.state == null or launch.start_shafts.size() != launch.start_index + 1:
			return null
		var state: RunState = RunState.resumed(run.state.plan, run.shafts, null, launch.start_index + 1,
			launch.start_shafts.slice(1), launch.start_shafts[0])
		if state.error != "":
			print("%s %d: %s" % [CoopRunKeep.LOG_PREFIX, launch.run_seed, state.error])
			return null
		run.stand_at(state)
		run.launched_at = launch.start_index
	return run if run.starts_at(launch.level_seed) else null


## Joiner: why this headset cannot fly `launch`, in words for the Co-op station,
## or "": its number of levels (`CoopRun.refusal`), or a later level that this
## build would not make as the host does.
static func refusal(launch: CoopLaunch) -> String:
	var levels: String = CoopRun.refusal(launch.levels)
	if levels != "" or launch.start_index == 0:
		return levels
	if launch.levels > 0 and joined(launch) != null:
		return ""
	return "this game cannot fly on the host's run from level %d" % (launch.start_index + 1)
