extends RefCounted

## A run as a chain of levels from one run seed (#926, RUN-1, GEN-2, ARC-2).
## How the count grows with finished runs is in `test_run_depth_curve.gd`.

const SHIPPED: String = "res://data/run/run.json"


func _shipped() -> String:
	return FileAccess.get_file_as_string(SHIPPED)


func _valid() -> Dictionary:
	return {"first_levels": 3, "cap": 8, "curve": "plus_one", "seed_salt": 2654435769}


func test_shipped_file_starts_at_three_levels_and_grows_by_one_to_eight() -> String:
	var plan: RunPlan = RunPlan.build(0, _shipped())
	if plan.error != "" or plan.warning != "":
		return "shipped file: error '%s', warning '%s'" % [plan.error, plan.warning]
	if plan.first_levels != 3 or plan.cap != 8 or plan.curve != "plus_one":
		return "shipped file says first %d, cap %d, curve %s" % [plan.first_levels, plan.cap, plan.curve]
	if plan.cap > RunPlan.MOST_LEVELS:
		return "shipped cap %d is over %d" % [plan.cap, RunPlan.MOST_LEVELS]
	return ""


## RUN-1: the first run has exactly 3 levels, whatever its seed.
func test_every_first_run_has_three_distinct_levels() -> String:
	var text: String = _shipped()
	for run_seed: int in 1000:
		var plan: RunPlan = RunPlan.build(run_seed, text, 0)
		if plan.error != "":
			return plan.error
		var count: int = plan.level_count()
		if count != 3:
			return "run seed %d has %d levels" % [run_seed, count]
		var seen: Dictionary = {}
		for index: int in count:
			var level_seed: int = plan.level_seed(index)
			if seen.has(level_seed):
				return "run seed %d repeats level seed %d" % [run_seed, level_seed]
			seen[level_seed] = true
			if plan.depth(index) != index + 1:
				return "level %d has depth %d" % [index, plan.depth(index)]
	return ""


## A save from before #1889 holds no count: it gets the old seeded 3-5 draw.
func test_the_old_draw_still_gives_three_to_five_levels() -> String:
	var counts: Dictionary = {}
	for run_seed: int in 1000:
		var count: int = RunPlan.legacy_count(run_seed)
		if count < 3 or count > 5:
			return "run seed %d drew %d levels" % [run_seed, count]
		counts[count] = true
		if RunPlan.build_saved(run_seed, _shipped(), 0).level_count() != count:
			return "run seed %d: a save without a count did not get the old draw" % run_seed
	if counts.size() != 3:
		return "1,000 run seeds only ever drew %s levels" % str(counts.keys())
	return ""


func test_same_seed_gives_same_plan() -> String:
	var text: String = _shipped()
	for run_seed: int in [0, 7, -1, 123456789012]:
		var first: RunPlan = RunPlan.build(run_seed, text)
		var second: RunPlan = RunPlan.build(run_seed, text)
		if first.level_seeds != second.level_seeds or first.plan_hash() != second.plan_hash():
			return "run seed %d gave %s then %s" % [run_seed, first.level_seeds, second.level_seeds]
	if RunPlan.build(1, text).plan_hash() == RunPlan.build(2, text).plan_hash():
		return "run seeds 1 and 2 share a plan"
	return ""


## Pinned values, worked out independently, so a change to the mix that would
## give other devices or older saves different levels is caught (GEN-2). The
## counts are the old 3-5 draw, which a save without a count resumes with; a
## first run has the same seeds, three of them.
func test_plans_are_pinned() -> String:
	var text: String = _shipped()
	var expected: Dictionary = {
		0: [2462723854, 1020716019, 454327756],
		1: [2527132011, 314344336, 2535364964, 2041432039],
		12345: [1200724404, 818072533, 996137225, 2397394836, 4079075752],
		-1: [1447812726, 167562728, 3596535537],
	}
	for run_seed: int in expected:
		var want: Array[int] = []
		want.assign(expected[run_seed])
		var old: RunPlan = RunPlan.build_saved(run_seed, text, 0)
		if old.level_seeds != want:
			return "run seed %d gave %s, expected %s" % [run_seed, old.level_seeds, want]
		var first: RunPlan = RunPlan.build(run_seed, text, 0)
		if first.level_seeds != want.slice(0, 3):
			return "run seed %d's first run gave %s, expected %s" % [run_seed, first.level_seeds, want.slice(0, 3)]
	return ""


func test_fmix32_matches_reference() -> String:
	# MurmurHash3 fmix32 reference values.
	var cases: Dictionary = {0: 0, 1: 1364076727, 0xFFFFFFFF: 2180083513}
	for value: int in cases:
		if RunPlan.fmix32(value) != cases[value]:
			return "fmix32(%d) is %d, expected %d" % [value, RunPlan.fmix32(value), cases[value]]
	return ""


func test_bad_files_are_rejected_naming_the_key() -> String:
	var cases: Dictionary = {
		"[]": "top level must be a JSON object",
		"{": "invalid JSON",
	}
	var missing: Dictionary = _valid()
	missing.erase("seed_salt")
	cases[JSON.stringify(missing)] = "missing key \"seed_salt\""
	var unknown: Dictionary = _valid()
	unknown["levels"] = 4
	cases[JSON.stringify(unknown)] = "unknown key \"levels\""
	var fraction: Dictionary = _valid()
	fraction["first_levels"] = 3.5
	cases[JSON.stringify(fraction)] = "key \"first_levels\" must be a whole number"
	var flag: Dictionary = _valid()
	flag["seed_salt"] = true
	cases[JSON.stringify(flag)] = "key \"seed_salt\" must be a whole number"
	var over: Dictionary = _valid()
	over["first_levels"] = 9
	cases[JSON.stringify(over)] = "key \"first_levels\" is 9"
	var zero: Dictionary = _valid()
	zero["first_levels"] = 0
	cases[JSON.stringify(zero)] = "key \"first_levels\" is 0"
	var no_curve: Dictionary = _valid()
	no_curve.erase("curve")
	cases[JSON.stringify(no_curve)] = "missing key \"curve\""
	var old_keys: Dictionary = {"min_levels": 3, "max_levels": 5, "seed_salt": 2654435769}
	cases[JSON.stringify(old_keys)] = "unknown key \"max_levels\""
	var even: Dictionary = _valid()
	even["seed_salt"] = 4
	cases[JSON.stringify(even)] = "key \"seed_salt\" is 4"
	for text: String in cases:
		var plan: RunPlan = RunPlan.build(5, text)
		if not plan.error.begins_with(cases[text]):
			return "%s gave error \"%s\", expected \"%s\"" % [text, plan.error, cases[text]]
		if plan.level_count() != 0:
			return "%s was rejected but still planned %d levels" % [text, plan.level_count()]
	return ""


func test_one_level_bounds_are_allowed() -> String:
	var plan: RunPlan = RunPlan.build(9, JSON.stringify({"first_levels": 1, "cap": 1, "curve": "plus_one",
		"seed_salt": 1}), 5)
	if plan.error != "" or plan.level_count() != 1:
		return "1 to 1 levels gave %d levels, error \"%s\"" % [plan.level_count(), plan.error]
	return ""
