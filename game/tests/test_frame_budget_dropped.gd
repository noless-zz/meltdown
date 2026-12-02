extends RefCounted

## The frame_budget check counts dropped frames with `FrameStats` (#1616,
## PRF-3, PRF-1): 0.9% dropped passes, 1.1% fails, slow frames that miss no
## display refresh are never counted as dropped, and the 25-minute soak step
## is judged by the dropped-frame fraction alone.

const FRAME_90: float = 1.0 / 90.0
## Longer than 1.5 frame times at 90 Hz (16.7 ms): a missed refresh.
const DROPPED_MS: float = 25.0
## Over the 12.1 ms over-budget limit, under the 16.7 ms dropped threshold.
const SLOW_MS: float = 14.0


func _step(by_dropped: bool = false, share: float = 1.0) -> AcceptanceStep:
	var step: AcceptanceStep = AcceptanceStep.new()
	step.id = "frame_budget"
	step.checks.append(AcceptanceStep.CHECK_FRAME_BUDGET)
	step.settle_seconds = 2.0
	step.measure_seconds = 30.0
	step.max_over_budget_share = share
	step.budget_slack_ms = 1.0
	step.judge_by_dropped_frames = by_dropped
	return step


## 1000 frames: `dropped` of them DROPPED_MS long, `slow` SLOW_MS, the rest on time.
func _frames(dropped: int, slow: int = 0) -> Array[float]:
	var frames: Array[float] = []
	for index: int in 1000:
		if index < dropped:
			frames.append(DROPPED_MS / 1000.0)
		elif index < dropped + slow:
			frames.append(SLOW_MS / 1000.0)
		else:
			frames.append(FRAME_90)
	return frames


func test_nine_dropped_in_a_thousand_pass() -> String:
	var measurements: Dictionary = {}
	# The step allows any share over budget, so only the dropped fraction can fail it.
	var outcome: Array = AcceptanceFrameBudgetCheck.judge(_frames(9), 90.0, _step(), measurements)
	if outcome[0] != AcceptanceReport.RESULT_PASS:
		return "0.9%% dropped: %s" % [outcome]
	if measurements.get("dropped") != 9 or not is_equal_approx(float(measurements.get("dropped_fraction", -1)), 0.009) \
			or not is_equal_approx(float(measurements.get("max_dropped_fraction", -1)), 0.01):
		return "measurements: %s" % [measurements]
	if not str(outcome[1]).contains("dropped 9 (0.9%, allowed 1.0%)"):
		return "the summary does not give the dropped fraction: %s" % outcome[1]
	return ""


func test_eleven_dropped_in_a_thousand_fail() -> String:
	# Judged by the share over budget, 1.1% dropped also puts the p99 over the
	# limit, which fails first; the dropped fraction is still in the message.
	var outcome: Array = AcceptanceFrameBudgetCheck.judge(_frames(11), 90.0, _step(), {})
	if outcome[0] != AcceptanceReport.RESULT_FAIL or not str(outcome[1]).contains("dropped 11 (1.1%, allowed 1.0%)"):
		return "1.1%% dropped: %s" % [outcome]
	return ""


func test_the_soak_mode_judges_dropped_frames_too() -> String:
	if AcceptanceFrameBudgetCheck.judge(_frames(9), 90.0, _step(true, 0.001), {})[0] != AcceptanceReport.RESULT_PASS:
		return "0.9% dropped failed a step judged by dropped frames"
	var outcome: Array = AcceptanceFrameBudgetCheck.judge(_frames(11), 90.0, _step(true, 0.001), {})
	if outcome[0] != AcceptanceReport.RESULT_FAIL or not str(outcome[1]).begins_with("dropped 1.1% of frames"):
		return "1.1%% dropped, judged by dropped frames: %s" % [outcome]
	return ""


func test_slow_frames_that_miss_no_refresh_are_not_dropped() -> String:
	var measurements: Dictionary = {}
	# 30% of frames at 14 ms: far over budget, yet no display refresh missed.
	var outcome: Array = AcceptanceFrameBudgetCheck.judge(_frames(0, 300), 90.0, _step(true, 0.01), measurements)
	if measurements.get("dropped") != 0 or measurements.get("over_budget") != 300:
		return "slow frames counted as dropped: %s" % [measurements]
	if outcome[0] != AcceptanceReport.RESULT_PASS:
		return "judged by dropped frames, slow frames failed: %s" % [outcome]
	if measurements.get("judged_by") != "dropped_frames" or not str(outcome[1]).contains("over budget 300 (30.0%, not judged)"):
		return "the over-budget share is not reported as not judged: %s" % outcome[1]
	# The same frames still fail a step judged by the share over budget, as before.
	var share: Array = AcceptanceFrameBudgetCheck.judge(_frames(0, 300), 90.0, _step(false, 0.01), {})
	if share[0] != AcceptanceReport.RESULT_FAIL or str(share[1]).contains("dropped 30"):
		return "judged by the share over budget: %s" % [share]
	return ""


func test_the_soak_step_is_judged_by_dropped_frames_on_the_headset_only() -> String:
	var suite: AcceptanceSuite = AcceptanceSuite.load_named("soak")[0]
	if suite.error != "":
		return suite.error
	if not suite.manual_only:
		return "the soak suite is not manual_only"
	var step: AcceptanceStep = suite.steps[0]
	if step.id != "frame_budget_25min" or not step.judge_by_dropped_frames or step.measure_seconds != 1500.0:
		return "soak step: %s judged by dropped %s, %s s" % [step.id, step.judge_by_dropped_frames, step.measure_seconds]
	var m1: AcceptanceSuite = AcceptanceSuite.load_named("m1")[0]
	for m1_step: AcceptanceStep in m1.steps:
		if m1_step.judge_by_dropped_frames:
			return "m1 step %s is judged by dropped frames only" % m1_step.id
	return ""


func test_the_key_is_checked() -> String:
	var keys: String = "\"settle_seconds\": 2, \"measure_seconds\": 30, \"max_over_budget_share\": 0.01, \"budget_slack_ms\": 1"
	var cases: Dictionary = {
		"{\"id\": \"f\", \"checks\": [\"frame_budget\"], %s, \"judge_by_dropped_frames\": 1}" % keys: "must be true or false",
		"{\"id\": \"f\", \"checks\": [\"refresh_rate\"], \"judge_by_dropped_frames\": true}": "only used by the frame_budget check",
	}
	for step_json: String in cases:
		var suite: AcceptanceSuite = AcceptanceSuite.parse_json("{\"name\": \"x\", \"steps\": [%s]}" % step_json)
		if not suite.error.contains(cases[step_json]):
			return "%s gave '%s', expected %s" % [step_json, suite.error, cases[step_json]]
	return ""
