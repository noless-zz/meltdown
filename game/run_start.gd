class_name RunStart
extends RefCounted

## A run's start for `RunWiring.start` (#2029, RUN-1, RUN-8): builds the plan
## from the run file, as long as the profile's finished runs make it (#1889),
## and the first level's shaft (#1837). Split out of `run_wiring.gd` to keep
## it under 300 lines; it works on the `RunWiring` it is handed, so the run's
## state stays in one place and its log lines are unchanged.


## Starts `run` with seed `run_seed` from its first level through the shaft
## `first` ("" lets the run seed pick one; a kind not offered is logged and the
## seeded pick flown). False, with `run.error` set and no run, when the run
## file is rejected. `counted` false leaves the statistics alone (#1920). A co-op
## run's launch names its `levels` (#2996); 0 takes them from the profile.
static func start(run: RunWiring, run_seed: int, first: String, counted: bool, levels: int = 0) -> bool:
	var finished: int = run.profile.stats.runs_won if run.profile != null else 0
	var plan: RunPlan = RunPlan.build_saved(run_seed, run.run_text, levels) if levels > 0 \
		else RunPlan.build(run_seed, run.run_text, finished)
	if plan.error != "":
		run.error = "%s rejected: %s" % [RunWiring.RUN_FILE, plan.error]
		print("%s: %s" % [RunWiring.LOG_PREFIX, run.error])
		run.state = null
		return false
	if plan.warning != "":
		print("%s: %s: %s" % [RunWiring.LOG_PREFIX, RunWiring.RUN_FILE, plan.warning])
	run.state = RunState.new(plan, run.shafts, null, first)
	if run.state.error != "":
		print("%s %d: %s" % [RunWiring.LOG_PREFIX, run_seed, run.state.error])
		run.state.error = ""
	run.error = ""
	run.escape_taken = false
	print("%s %d: %d levels, flying level 1 through %s (seed %d)" % [RunWiring.LOG_PREFIX, run_seed, plan.level_count(),
		run.state.first_shaft() if run.state.first_shaft() != "" else "no shaft", run.state.current_level_seed()])
	if counted:
		run.stats.run_started(run.profile, run.store)
	return true
