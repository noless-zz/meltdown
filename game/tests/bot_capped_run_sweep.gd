extends SceneTree

## Flies the bot through runs as long as a run grows to (#1932, RUN-1, GEN-3,
## DEV-6). Since #1889 a run's level count grows with finished runs up to the
## run file's `cap` (8 today), but `bot_run_sweep.gd` and gate G4's pinned run
## still fly the seeded 3-5 draw from before, so no bot flew a run past level 5.
## G4's pinned run stays on that draw (the owner is judging it); this sweep flies
## runs of exactly `cap` levels, each level built and flown as the run sweep
## builds and flies it (robots, debris, the shaft at `--shaft` in each offer):
##
##     godot --headless --path game -s res://tests/bot_capped_run_sweep.gd -- --runs=4 --first=1
##
## Options as `bot_run_sweep.gd`'s `--runs`, `--first` and `--shaft`; the
## defaults here are 4 runs from run seed 1, a few seeds as the Planner asked.
## The cap is read from `data/run/run.json` (`RunPlan.cap`), so a new cap is
## flown without a code change.
##
## Prints one `MELTDOWN_BOT_CAPPED_RUN` line per run, the run sweep's line with
## its levels finished (`escaped`) and how it ended (`ended`: "completed", or
## how the level it was lost on ended), then
## `MELTDOWN_BOT_CAPPED_RUNS {"cap":8,"runs":N,...}`, the run sweep's summary
## with the cap in front. There is no completion bar (the owner, 22 Nov): it
## reports, it does not judge. The exit code is 0 unless the run file cannot be
## read, a run seed fails to build or the summary cannot be printed.
##
## A full capped run flies eight bot levels, too slow for a unit-test shard, so
## CI does not fly it; the nightly job can call the line above (#1932's pull
## request names the workflow line). `test_bot_capped_run_sweep.gd` checks the
## plumbing with a stubbed level.

const RunSweep := preload("res://tests/bot_run_sweep.gd")
const RUN_TAG: String = "MELTDOWN_BOT_CAPPED_RUN"
const SUMMARY_TAG: String = "MELTDOWN_BOT_CAPPED_RUNS"
const DEFAULT_RUNS: int = 4


## The run file's cap, or an "error" naming why it cannot be read.
static func read_cap(run_text: String) -> Dictionary:
	var plan: RunPlan = RunPlan.build(0, run_text)
	if plan.error != "":
		return {"cap": 0, "error": "run.json: %s" % plan.error}
	return {"cap": plan.cap, "error": ""}


## Flies `count` runs of the run file's cap from `first_seed`, as
## `RunSweep.run` does; the result gains "cap". With no `fly_level` the bot
## flies them. A run file that cannot be read gives cap 0 and one error.
static func run(first_seed: int, count: int, fly_level: Callable = Callable(),
		shaft_index: int = 0) -> Dictionary:
	var read: Dictionary = read_cap(FileAccess.get_file_as_string(RunSweep.RUN_FILE))
	if read["error"] != "":
		return {"cap": 0, "runs": count, "lines": [] as Array[String],
				"errors": [read["error"]] as Array[String]}
	var result: Dictionary = RunSweep.run(first_seed, count, fly_level, null, RUN_TAG,
			shaft_index, int(read["cap"]))
	result["cap"] = read["cap"]
	return result


## `MELTDOWN_BOT_CAPPED_RUNS {"cap":C,"runs":N,...}`: the run sweep's summary
## fields after the cap.
static func summary(result: Dictionary) -> String:
	var fields: String = RunSweep.summary(result, "").strip_edges().trim_prefix("{")
	return '%s {"cap":%d,%s' % [SUMMARY_TAG, result["cap"], fields]


## The run sweep's options, with this sweep's default run count; profile and
## fitting are refused, since this sweep flies the ship file only.
static func parse_options(arguments: PackedStringArray) -> Dictionary:
	var given_runs: bool = false
	for argument: String in arguments:
		given_runs = given_runs or argument.begins_with("--runs=")
	var options: Dictionary = RunSweep.parse_options(arguments)
	if options["error"] == "" and options["profile"] != "":
		options["error"] = "--profile and --fitting are not flown by the capped sweep"
	if not given_runs:
		options["runs"] = DEFAULT_RUNS
	return options


func _init() -> void:
	var options: Dictionary = parse_options(OS.get_cmdline_user_args())
	if options["error"] != "":
		printerr(options["error"])
		quit(2)
		return
	var result: Dictionary = run(options["first"], options["runs"], Callable(), options["shaft"])
	for line: String in result["lines"]:
		print(line)
	for problem: String in result["errors"]:
		printerr(problem)
	if int(result["cap"]) == 0:
		quit(1)
		return
	var line: String = summary(result)
	if not line.begins_with(SUMMARY_TAG):
		quit(1)
		return
	print(line)
	quit(0 if result["errors"].is_empty() else 1)
