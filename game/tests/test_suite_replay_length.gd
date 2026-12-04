extends RefCounted

## No shipped acceptance step measures frames past its replay's end (#1584,
## PRF-1, PRF-3, PRF-8, DEV-6). The runner flies one 60 Hz tick per drawn
## frame, so at 120 Hz a replay lasts half its tick count in seconds. #1528
## held the m1 steps to this; the m6 `stress_scene` step measured 62 s against
## a 5,600-tick replay (46.7 s at 120 Hz) and still had to keep its final hash,
## so it was split: `stress_scene` keeps the hash and the screenshots and no
## longer measures frames, and `stress_scene_frames` loops the same replay for
## the frame budget. This file walks every suite file, not only m1, so a new
## step cannot bring the overrun back.

const M1Length := preload("res://tests/test_m1_frame_budget_replay_length.gd")
const STRESS_REPLAY: String = "res://acceptance/replays/stress_scene.replay"
const STRESS_HASH: int = 4143297517
## The stress_scene step as it was shipped before #1584.
const OLD_STRESS_STEP: String = "{\"name\": \"x\", \"steps\": [{\"id\": \"stress_scene\", \"level\": \"stress\", " \
	+ "\"replay\": \"res://acceptance/replays/stress_scene.replay\", " \
	+ "\"checks\": [\"final_hash\", \"stress_scene\", \"frame_budget\", \"no_script_errors\"], " \
	+ "\"expected_hash\": 4143297517, \"settle_seconds\": 2.0, \"measure_seconds\": 60.0, " \
	+ "\"max_over_budget_share\": 0.01, \"budget_slack_ms\": 1.0, \"screenshot_at_ticks\": [90, 1800, 5400]}]}"


## Every suite file in SUITES_DIR with its parts, `by_name_only` and
## `manual_only` ones included; [error] if one cannot be read.
static func _every_suite() -> Array[AcceptanceSuite]:
	var found: Array[AcceptanceSuite] = []
	for file: String in DirAccess.get_files_at(AcceptanceSuite.SUITES_DIR):
		if file.ends_with(AcceptanceSuite.SUITE_EXTENSION):
			found.append(AcceptanceSuite.load_file(AcceptanceSuite.SUITES_DIR.path_join(file)))
	return found


## Why any frame-measuring step in `suites` would fly past its replay at 120 Hz, or "".
static func overruns(suites: Array[AcceptanceSuite]) -> String:
	for suite: AcceptanceSuite in suites:
		if suite.error != "":
			return "suite did not load: %s" % suite.error
		for step: AcceptanceStep in suite.steps:
			# A controls step flies no replay, so it has no end to run past.
			if not step.has_check(AcceptanceStep.CHECK_FRAME_BUDGET) or step.replay_path == "":
				continue
			var problem: String = M1Length.overrun_problem(step)
			if problem != "":
				return "%s: %s" % [suite.name, problem]
	return ""


static func _m6_step(id: String) -> AcceptanceStep:
	var found: Array[AcceptanceSuite] = AcceptanceSuite.load_named("m6")
	if found.size() != 1 or found[0].error != "":
		return null
	for step: AcceptanceStep in found[0].steps:
		if step.id == id:
			return step
	return null


func test_no_shipped_step_measures_frames_past_its_replay_at_120_hz() -> String:
	var suites: Array[AcceptanceSuite] = _every_suite()
	if suites.size() < 8:
		return "only %d suite files found" % suites.size()
	var measured: int = 0
	for suite: AcceptanceSuite in suites:
		for step: AcceptanceStep in suite.steps:
			if step.has_check(AcceptanceStep.CHECK_FRAME_BUDGET):
				measured += 1
	# m1 has two, m6 at least one: a walk that saw none walked nothing.
	if measured < 3:
		return "only %d frame_budget steps found" % measured
	return overruns(suites)


func test_the_old_stress_scene_step_is_caught() -> String:
	var old: AcceptanceSuite = AcceptanceSuite.parse_json(OLD_STRESS_STEP)
	if old.error != "":
		return old.error
	var suites: Array[AcceptanceSuite] = [old]
	var problem: String = overruns(suites)
	if not problem.contains("stress_scene") or not problem.contains("loop_replay"):
		return "the old 62 s step on a 5,600-tick replay gave '%s'" % problem
	return ""


func test_stress_scene_keeps_its_hash_and_screenshots_and_measures_no_frames() -> String:
	var step: AcceptanceStep = _m6_step("stress_scene")
	if step == null:
		return "m6 has no stress_scene step"
	if step.replay_path != STRESS_REPLAY or step.expected_hash != STRESS_HASH or step.level != "stress":
		return "the step flies %s at %d on %s" % [step.replay_path, step.expected_hash, step.level]
	for check: String in [AcceptanceStep.CHECK_FINAL_HASH, "stress_scene", AcceptanceStep.CHECK_NO_SCRIPT_ERRORS]:
		if not step.has_check(check):
			return "the step does not list %s: %s" % [check, step.checks]
	if step.has_check(AcceptanceStep.CHECK_FRAME_BUDGET) or step.loop_replay:
		return "the step still measures frames or loops: %s" % [step.checks]
	if Array(step.screenshot_ticks) != [90, 1800, 5400]:
		return "the step's screenshots moved: %s" % [step.screenshot_ticks]
	return ""


func test_stress_scene_frames_loops_the_same_replay_for_60_seconds() -> String:
	var step: AcceptanceStep = _m6_step("stress_scene_frames")
	if step == null:
		return "m6 has no stress_scene_frames step"
	if step.replay_path != STRESS_REPLAY or step.level != "stress" or not step.loop_replay:
		return "the step flies %s on %s, loop %s" % [step.replay_path, step.level, step.loop_replay]
	if step.has_check(AcceptanceStep.CHECK_FINAL_HASH) or not step.has_check(AcceptanceStep.CHECK_FRAME_BUDGET) \
			or not step.has_check("stress_scene"):
		return "the step's checks: %s" % [step.checks]
	if step.settle_seconds != 2.0 or step.measure_seconds != 60.0 or step.max_over_budget_share != 0.01 \
			or step.budget_slack_ms != 1.0:
		return "the step settles %s s, measures %s s, allows %s over by %s ms" % [step.settle_seconds,
			step.measure_seconds, step.max_over_budget_share, step.budget_slack_ms]
	return ""
