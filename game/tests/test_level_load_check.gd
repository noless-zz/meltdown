extends RefCounted

## The `level_load` check's judging and its plan (#1445, PRF-7, ARC-1, ARC-4).
## The judging tests use fake timings, so they pass on any machine's speed.
## Measuring real loads and the frame work are in `test_level_load_frames.gd` (#2149).

const CHECK_SCRIPT: String = "res://acceptance/checks/level_load_check.gd"
const GOOD_PLAN: String = '{"budget_seconds": 8.0, "run_seeds": [4, 8, 12], "shaft": "deep", "levels": ["stress"]}'


static func _timing(label: String, generate: float, build_view: float, first_tick: float) -> Dictionary:
	return {"label": label, "generate_s": generate, "build_view_s": build_view, "first_tick_s": first_tick,
		"total_s": generate + build_view + first_tick}


static func _judge(timings: Array[Dictionary], budget: float, measurements: Dictionary) -> Array:
	return (load(CHECK_SCRIPT) as GDScript).call("judge_timings", timings, budget, measurements)


static func _shafts() -> ShaftOffer:
	return ShaftOffer.build(SeedLevel.read_text(RunWiring.SHAFTS_FILE))


func test_loads_within_the_budget_pass_and_report_every_phase() -> String:
	var measurements: Dictionary = {}
	var timings: Array[Dictionary] = [_timing("run 4 level 5 seed 11", 1.0, 2.0, 0.1),
		_timing("level stress", 0.5, 3.0, 0.2)]
	var outcome: Array = _judge(timings, 8.0, measurements)
	if outcome[0] != AcceptanceReport.RESULT_PASS:
		return "judged %s" % [outcome]
	if not str(outcome[1]).contains("level stress") or not str(outcome[1]).contains("build_view_s"):
		return "the message does not name the worst load and its slowest phase: %s" % outcome[1]
	var rows: Array = measurements.get("level_loads", [])
	if rows.size() != 2 or not (rows[1] as Dictionary).has("first_tick_s") or measurements.get("worst_total_s") != 3.7:
		return "measured %s" % measurements
	return ""


func test_a_load_over_the_budget_fails_naming_the_seed_and_slowest_phase() -> String:
	var timings: Array[Dictionary] = [_timing("run 4 level 5 seed 11", 6.5, 2.0, 0.1),
		_timing("level stress", 0.5, 3.0, 0.2)]
	var outcome: Array = _judge(timings, 8.0, {})
	if outcome[0] != AcceptanceReport.RESULT_FAIL:
		return "judged %s" % [outcome]
	for part: String in ["seed 11", "generate_s", "8.0 s"]:
		if not str(outcome[1]).contains(part):
			return "the message lacks '%s': %s" % [part, outcome[1]]
	return ""


func test_a_load_exactly_on_the_budget_passes() -> String:
	var outcome: Array = _judge([_timing("level stress", 4.0, 4.0, 0.0)] as Array[Dictionary], 8.0, {})
	return "" if outcome[0] == AcceptanceReport.RESULT_PASS else "judged %s" % [outcome]


func test_the_confirm_to_first_frame_time_at_depth_8_is_logged() -> String:
	var deep: Dictionary = _timing("run 4 level 8 seed 11", 1.0, 2.0, 0.1)
	deep[LevelLoadTiming.DEPTH] = 8
	var deeper: Dictionary = _timing("run 8 level 8 seed 12", 1.0, 3.0, 0.1)
	deeper[LevelLoadTiming.DEPTH] = 8
	var shallow: Dictionary = _timing("run 4 level 5 seed 13", 1.0, 5.0, 0.1)
	shallow[LevelLoadTiming.DEPTH] = 5
	var measurements: Dictionary = {}
	var outcome: Array = _judge([deep, deeper, shallow] as Array[Dictionary], 8.0, measurements)
	var want: float = snappedf(4.1 + 1.0 / 72.0, 0.001)  # The slowest depth-8 load and the confirm's dark frame.
	if outcome[0] != AcceptanceReport.RESULT_PASS or measurements.get("confirm_to_first_frame_s") != want:
		return "judged %s, measured %s, wanted %s" % [outcome, measurements, want]
	if not str(outcome[1]).contains("confirm to first frame at depth 8") or not str(outcome[1]).contains("8.0 s"):
		return "the message does not log the confirm time against PRF-7: %s" % outcome[1]
	measurements = {}
	_judge([shallow] as Array[Dictionary], 8.0, measurements)
	return "" if not measurements.has("confirm_to_first_frame_s") else "logged with no depth-8 load: %s" % measurements


func test_no_loads_fail() -> String:
	var outcome: Array = _judge([] as Array[Dictionary], 8.0, {})
	return "" if outcome[0] == AcceptanceReport.RESULT_FAIL else "judged %s" % [outcome]


func test_the_slowest_phase_is_the_longest_one() -> String:
	var slowest: String = (load(CHECK_SCRIPT) as GDScript).call("slowest_phase", _timing("x", 0.1, 0.2, 0.9))
	return "" if slowest == "first_tick_s" else "slowest phase %s" % slowest


func test_the_shipped_plan_loads_depth_5_and_the_caps_depth_of_each_run_through_the_shaft() -> String:
	var plan: LevelLoadPlan = LevelLoadPlan.load_file()
	var run_text: String = SeedLevel.read_text(RunWiring.RUN_FILE)
	var loads: Array[Dictionary] = plan.loads(run_text, _shafts())
	if plan.error != "":
		return plan.error
	var cap: int = RunPlan.build(0, run_text).cap
	if cap <= LevelLoadPlan.TRACKED_DEPTH:
		return "the run file's cap %d no longer reaches past depth %d; the step times one depth" \
			% [cap, LevelLoadPlan.TRACKED_DEPTH]
	if plan.budget_seconds != 8.0 or loads.size() != 2 * plan.run_seeds.size() + plan.levels.size():
		return "budget %s, loads %s" % [plan.budget_seconds, loads]
	var robot_scale: float = float((_shafts().risks[plan.shaft] as Dictionary)["robot_count"])
	for index: int in plan.run_seeds.size():
		var run_seed: int = plan.run_seeds[index]
		var capped: RunPlan = RunPlan.build_saved(run_seed, run_text, cap)
		var deepest: int = capped.level_seed_through(cap - 1, _shafts(), plan.shaft)
		if loads[2 * index + 1]["source"] != LevelSwitch.seed_source(deepest, robot_scale, cap):
			return "run %d loads %s at the cap" % [run_seed, loads[2 * index + 1]]
		# Depth 5 is the level the step timed before #1911: a 5-level run's last level.
		var five: RunPlan = RunPlan.build_saved(run_seed, run_text, LevelLoadPlan.TRACKED_DEPTH)
		var tracked: int = five.level_seed_through(LevelLoadPlan.TRACKED_DEPTH - 1, _shafts(), plan.shaft)
		var expected: String = LevelSwitch.seed_source(tracked, robot_scale, LevelLoadPlan.TRACKED_DEPTH)
		if loads[2 * index]["source"] != expected \
				or not str(loads[2 * index]["label"]).begins_with("run %d level 5 " % run_seed):
			return "run %d loads %s at depth 5" % [run_seed, loads[2 * index]]
	if loads[-1]["source"] != LevelSwitch.path_for("stress") or loads[-1]["shaft"] != "":
		return "the stress level is not loaded alone: %s" % loads[-1]
	return ""


func test_the_depths_timed_never_repeat_and_end_at_the_deepest() -> String:
	var cases: Dictionary = {8: [5, 8], 6: [5, 6], 5: [5], 3: [3], 16: [5, 16]}
	for deepest: int in cases:
		var found: Array[int] = LevelLoadPlan.depths(deepest)
		if found != (cases[deepest] as Array):
			return "a run of %d levels times depths %s" % [deepest, found]
	return ""


func test_a_bad_plan_names_its_field() -> String:
	var cases: Dictionary = {
		'{"budget_seconds": 0, "run_seeds": [4, 8, 12], "shaft": "deep", "levels": []}': "budget_seconds",
		'{"budget_seconds": 8, "run_seeds": [4, 8], "shaft": "deep", "levels": []}': "run_seeds",
		'{"budget_seconds": 8, "run_seeds": [4, 8, -1], "shaft": "deep", "levels": []}': "run_seeds",
		'{"budget_seconds": 8, "run_seeds": [4, 8, 12], "shaft": "", "levels": []}': "shaft",
		'{"budget_seconds": 8, "run_seeds": [4, 8, 12], "shaft": "deep", "levels": ["../x"]}': "levels",
		'{"budget_seconds": 8, "run_seeds": [4, 8, 12], "shaft": "deep", "levels": [], "extra": 1}': "extra",
		'{"run_seeds": [4, 8, 12], "shaft": "deep", "levels": []}': "budget_seconds",
	}
	for text: String in cases:
		var plan: LevelLoadPlan = LevelLoadPlan.parse_json(text)
		if not plan.error.begins_with(cases[text]):
			return "%s gave '%s'" % [text, plan.error]
	return ""


func test_an_unknown_shaft_is_refused_and_a_short_old_draw_is_not() -> String:
	var plan: LevelLoadPlan = LevelLoadPlan.parse_json(GOOD_PLAN.replace("\"deep\"", "\"sideways\""))
	plan.loads(SeedLevel.read_text(RunWiring.RUN_FILE), _shafts())
	if not plan.error.begins_with("shaft"):
		return "unknown shaft gave '%s'" % plan.error
	# Before #1911 a run seed whose old 3-5 draw was short was refused; every run
	# seed now reaches the cap, so it loads both depths like any other.
	var run_text: String = SeedLevel.read_text(RunWiring.RUN_FILE)
	var shallow: int = 0
	while RunPlan.legacy_count(shallow) == RunPlan.LEGACY_MAX_LEVELS:
		shallow += 1
	plan = LevelLoadPlan.parse_json(GOOD_PLAN.replace("[4, 8, 12]", "[4, 8, %d]" % shallow))
	var loads: Array[Dictionary] = plan.loads(run_text, _shafts())
	if plan.error != "" or loads.size() != 7:
		return "run %d with a short old draw gave '%s', %d loads" % [shallow, plan.error, loads.size()]
	return ""


func test_a_run_level_measured_gets_the_shafts_rules_and_the_same_hash() -> String:
	var plan: LevelLoadPlan = LevelLoadPlan.load_file()
	var loads: Array[Dictionary] = plan.loads(SeedLevel.read_text(RunWiring.RUN_FILE), _shafts())
	if loads.is_empty():
		return plan.error
	if LevelLoadTiming.rules_for(loads[0]["shaft"]) == null:
		return "no run rules for shaft %s" % loads[0]["shaft"]
	var timing: Dictionary = LevelLoadTiming.measure(loads[0]["source"], loads[0]["shaft"])
	if timing.has("error"):
		return timing["error"]
	var unmeasured: int = LevelLoadTiming.unmeasured_hash(loads[0]["source"], loads[0]["shaft"])
	return "" if unmeasured == int(timing["hash"]) else "hash %d measured, %d without" % [timing["hash"], unmeasured]


func test_an_undrawn_first_frame_reports_skipped_not_passed() -> String:
	var timing: Dictionary = _timing("level stress", 0.5, 3.0, 0.2)
	timing[LevelLoadTiming.FIRST_FRAME] = 0.1
	timing[LevelLoadTiming.TOTAL] = 3.8
	timing[LevelLoadTiming.DRAWN] = false
	var measurements: Dictionary = {}
	var outcome: Array = _judge([timing] as Array[Dictionary], 8.0, measurements)
	if outcome[0] != AcceptanceReport.RESULT_SKIPPED or not str(outcome[1]).contains("not the GPU's"):
		return "judged %s" % [outcome]
	if measurements.get("first_frame_drawn") != false or (measurements["level_loads"][0] as Dictionary).get("first_frame_s") != 0.1:
		return "measured %s" % measurements
	timing[LevelLoadTiming.TOTAL] = 9.0
	outcome = _judge([timing] as Array[Dictionary], 8.0, {})
	return "" if outcome[0] == AcceptanceReport.RESULT_FAIL else "over the budget undrawn judged %s" % [outcome]
