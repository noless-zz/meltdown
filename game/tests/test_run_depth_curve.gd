extends RefCounted

## Runs grow longer (#1889, RUN-1, RUN-7, RUN-8, ARC-2, ARC-4): a run's level
## count comes from the profile's finished runs by a named curve and cap in
## `data/run/run.json`; a lost ship does not shorten the next run; a suspended
## run keeps its own length, and a save from before the count was saved keeps
## its old 3-5 draw.

const RUN_SEED: int = 12345
const NEXT_SEED: int = 77
const SAVE_PATH: String = "user://t1889_run.json"
const LOADOUT: Dictionary = {"primary": ["pulse_cannon", ""], "secondary": ["", ""]}
## Finished runs asked for, and the count each curve gives with first 3, cap 8.
const FINISHED: Array[int] = [0, 1, 2, 5, 100]
const EXPECTED: Dictionary = {
	"plus_one": [3, 4, 5, 8, 8],
	"plus_one_every_two": [3, 3, 4, 5, 8],
	"doubling": [3, 6, 8, 8, 8],
}


func _text(curve: Variant, cap: Variant = 8) -> String:
	return JSON.stringify({"first_levels": 3, "cap": cap, "curve": curve, "seed_salt": 2654435769})


func _clean() -> void:
	for each: String in [SAVE_PATH, SafeFileWrite.temp_path(SAVE_PATH)]:
		if FileAccess.file_exists(each):
			DirAccess.remove_absolute(each)


## A run on the shipped files whose in-memory profile has finished `won` runs.
func _wiring(won: int, run_seed: int = RUN_SEED) -> RunWiring:
	var run: RunWiring = RunWiring.new(run_seed, null, func() -> int: return NEXT_SEED)
	run.profile.stats.runs_won = won
	run.start(run_seed)
	return run


func test_each_curve_gives_its_counts_and_never_passes_the_cap() -> String:
	for curve: String in EXPECTED:
		var plan: RunPlan = RunPlan.build(RUN_SEED, _text(curve))
		if plan.error != "" or plan.warning != "":
			return "%s: error '%s', warning '%s'" % [curve, plan.error, plan.warning]
		var want: Array = EXPECTED[curve]
		for i: int in FINISHED.size():
			var built: RunPlan = RunPlan.build(RUN_SEED, _text(curve), FINISHED[i])
			if plan.levels_for(FINISHED[i]) != want[i] or built.level_count() != want[i]:
				return "%s after %d finished runs gave %d levels, expected %d" % [curve, FINISHED[i],
					built.level_count(), want[i]]
		var last: int = 0
		for finished: int in range(-3, 300):
			var count: int = plan.levels_for(finished)
			if count > plan.cap or count < last or count < 1:
				return "%s after %d finished runs gave %d levels (cap %d, before %d)" % [curve, finished,
					count, plan.cap, last]
			last = count
	return ""


func test_the_same_seed_and_count_give_the_same_plan() -> String:
	for finished: int in [0, 1, 5]:
		var first: RunPlan = RunPlan.build(RUN_SEED, _text("plus_one"), finished)
		var second: RunPlan = RunPlan.build(RUN_SEED, _text("plus_one"), finished)
		if first.level_seeds != second.level_seeds or first.plan_hash() != second.plan_hash():
			return "%d finished runs gave %s then %s" % [finished, first.level_seeds, second.level_seeds]
	# A longer run flies the shorter run's levels first, then more.
	var short: RunPlan = RunPlan.build(RUN_SEED, _text("plus_one"), 0)
	var long: RunPlan = RunPlan.build(RUN_SEED, _text("plus_one"), 5)
	if long.level_seeds.slice(0, short.level_count()) != short.level_seeds:
		return "the 8-level run does not start with the 3-level run's levels"
	return ""


func test_a_bad_curve_or_cap_is_refused_naming_the_field_and_the_default_used() -> String:
	var cases: Dictionary = {
		_text("tripling"): "key \"curve\"",
		_text(3): "key \"curve\"",
		_text("plus_one", RunPlan.MOST_LEVELS + 1): "key \"cap\"",
		_text("plus_one", 0): "key \"cap\"",
		_text("plus_one", "eight"): "key \"cap\"",
	}
	for text: String in cases:
		var plan: RunPlan = RunPlan.build(RUN_SEED, text, 2)
		if plan.error != "" or not plan.warning.begins_with(cases[text]):
			return "%s gave error '%s', warning '%s'" % [text, plan.error, plan.warning]
		if plan.curve != RunPlan.DEFAULT_CURVE or plan.cap != RunPlan.DEFAULT_CAP or plan.level_count() != 5:
			return "%s used curve %s, cap %d, %d levels" % [text, plan.curve, plan.cap, plan.level_count()]
	var both: RunPlan = RunPlan.build(RUN_SEED, _text("tripling", 99))
	if not both.warning.contains("\"curve\"") or not both.warning.contains("\"cap\""):
		return "a bad curve and cap gave warning '%s'" % both.warning
	var shipped: RunPlan = RunPlan.build(RUN_SEED, FileAccess.get_file_as_string(RunWiring.RUN_FILE))
	if shipped.cap > RunPlan.MOST_LEVELS:
		return "the shipped cap %d is over %d" % [shipped.cap, RunPlan.MOST_LEVELS]
	return ""


## RUN-1 and RUN-7: a finished run lengthens the next one; losing the ship
## counts no run and takes none away.
func test_a_won_run_lengthens_the_next_and_a_lost_ship_does_not_shorten_it() -> String:
	var run: RunWiring = _wiring(0)
	if run.state.plan.level_count() != 3:
		return "the first run has %d levels" % run.state.plan.level_count()
	RunOutcome.win(run)
	if run.profile.stats.runs_won != 1 or run.state.plan.level_count() != 4:
		return "after a win: %d won, next run %d levels" % [run.profile.stats.runs_won,
			run.state.plan.level_count()]
	RunOutcome.lose(run, "destroyed")
	if run.profile.stats.runs_won != 1 or run.state.plan.level_count() != 4:
		return "after a loss: %d won, next run %d levels" % [run.profile.stats.runs_won,
			run.state.plan.level_count()]
	return ""


## RUN-8: the save holds the run's length, so a resume keeps it even after
## more runs were finished meanwhile.
func test_a_suspended_run_keeps_its_length_when_the_count_changed() -> String:
	_clean()
	var run: RunWiring = _wiring(0)
	run.saves = RunSaveStore.new(SAVE_PATH)
	run.escape_for_choice({}, 0)
	if not RunLevelEnd.suspend(run):
		_clean()
		return "the run did not suspend: '%s'" % run.error
	var fresh: RunWiring = _wiring(4, NEXT_SEED)
	fresh.saves = RunSaveStore.new(SAVE_PATH)
	var saved: RunSave = fresh.saves.take()
	_clean()
	if saved == null or saved.levels != 3:
		return "the save holds %s levels" % ("no" if saved == null else str(saved.levels))
	if fresh.state.plan.level_count() != 7:
		return "a new run after 4 finished runs has %d levels" % fresh.state.plan.level_count()
	if not fresh.resume(saved):
		return "the save did not resume: '%s'" % fresh.error
	if fresh.state.plan.run_seed != RUN_SEED or fresh.state.plan.level_count() != 3:
		return "resumed run %d with %d levels" % [fresh.state.plan.run_seed, fresh.state.plan.level_count()]
	return ""


## A version-2 save holds no length: it resumes with its old 3-5 draw.
func test_a_save_from_before_the_count_resumes_with_its_old_draw() -> String:
	var old: RunSave = RunSave.parse_json(JSON.stringify({"version": 2, "run_seed": str(RUN_SEED),
		"next_level": 2, "ship": "default_ship", "loadout": LOADOUT, "chosen": []}))
	if old.error != "" or old.levels != 0:
		return "the old save: '%s', levels %d" % [old.error, old.levels]
	var fresh: RunWiring = _wiring(0, NEXT_SEED)
	if not fresh.resume(old):
		return "the old save did not resume: '%s'" % fresh.error
	var count: int = fresh.state.plan.level_count()
	if count != RunPlan.legacy_count(RUN_SEED) or count != 5:
		return "the old save resumed with %d levels, its draw was %d" % [count, RunPlan.legacy_count(RUN_SEED)]
	return ""
