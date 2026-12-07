extends SceneTree

## Flies the bot through whole runs with drops on and reports what a won run
## banks of each component kind (#1655, CRF-1, CRF-2):
##
##     godot --headless --path game -s res://tests/component_supply_sweep.gd -- --runs=50 --first=1
##
## Each run is as long as a player's run along the depth curve in
## `data/run/run.json` (`finished_runs_at` in `component_supply_flight.gd`,
## #1933): the first won run of `first_levels`, then the longer runs along the
## curve up to the cap, and again from the start.
##
## With `--model` nothing is flown: the runs are worked out as the unit test
## works them out (`component_supply_model.gd`, every robot's drop and the
## target's `taken_share` of it), so the two can be set side by side.
##
## Prints one `MELTDOWN_SUPPLY_RUN` line per run, one `MELTDOWN_SUPPLY` line per
## kind (`component_supply_report.gd`), then each way the result misses the
## target in `data/run/component_supply.json` as a `MELTDOWN_SUPPLY_MISS` line.
## The bot flies for the reactor, not the drops, so this is reported, never
## judged: the exit code is 0 unless a run or a data file could not be built.
## The unit test `test_component_supply.gd` judges the target, on the drops of
## every robot a run's levels spawn.

const Flight := preload("res://tests/component_supply_flight.gd")
const Report := preload("res://tests/component_supply_report.gd")
const Model := preload("res://tests/component_supply_model.gd")


func _init() -> void:
	var runs: int = 50
	var first: int = 1
	var model: bool = false
	for argument: String in OS.get_cmdline_user_args():
		var parts: PackedStringArray = argument.trim_prefix("--").split("=", true, 1)
		if argument == "--model":
			model = true
		elif parts.size() == 2 and parts[0] == "runs" and parts[1].is_valid_int():
			runs = maxi(parts[1].to_int(), 1)
		elif parts.size() == 2 and parts[0] == "first" and parts[1].is_valid_int():
			first = parts[1].to_int()
		else:
			printerr("unknown option %s; expected --runs=N, --first=S or --model" % argument)
			quit(2)
			return
	var target: Dictionary = Report.read_target(FileAccess.get_file_as_string(Report.TARGET_FILE))
	if target.has("error"):
		printerr("%s: %s" % [Report.TARGET_FILE, target["error"]])
		quit(1)
		return
	var result: Dictionary = Model.sweep(first, runs, float(target["taken_share"])) if model \
			else Flight.sweep(first, runs)
	for problem: String in result["errors"]:
		printerr(problem)
	var spawned: int = 0
	var destroyed: int = 0
	for run: Flight.RunSupply in result["runs"]:
		spawned += run.spawned
		destroyed += run.destroyed
		print('MELTDOWN_SUPPLY_RUN {"seed":%d,"won":%s,"levels":%d,"destroyed":%d,"spawned":%d,"banked":%s,"dropped":%s}' % [
				run.run_seed, run.won, run.levels, run.destroyed, run.spawned,
				JSON.stringify(run.banked, "", true), JSON.stringify(run.dropped, "", true)])
	var kinds: Array[String] = Report.kinds()
	var costs: Array[Dictionary] = Report.upgrade_costs()
	var report: Dictionary = Report.summarise(result["runs"], kinds)
	for line: String in Report.lines(report, costs):
		print(line)
	print('MELTDOWN_SUPPLY_ROBOTS {"spawned":%d,"destroyed":%d}' % [spawned, destroyed])
	for miss: String in Report.misses(report, target, costs):
		print("MELTDOWN_SUPPLY_MISS %s" % miss)
	quit(0 if result["errors"].is_empty() else 1)
