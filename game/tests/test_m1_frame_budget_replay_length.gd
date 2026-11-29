extends RefCounted

## The m1 frame_budget steps measure only frames flown from their replay
## (#1528, PRF-1, DEV-6). The runner flies one 60 Hz tick per drawn frame, so at
## 120 Hz a 3,000-tick replay ends after about 25 s; a step measuring for 32 s
## then flew on at real time past the replay's end. A step must either loop its
## replay or carry enough ticks for its whole settle and measured period at the
## fastest refresh rate, so neither step depends on a margin of a second.

const FASTEST_HZ: float = 120.0
const SHORT_REPLAY: String = "res://acceptance/replays/basic_flight.replay"
const M1_IDS: Array[String] = ["frame_budget", "frame_budget_120"]


## Why `step` would fly past its replay's end at FASTEST_HZ, or "".
static func overrun_problem(step: AcceptanceStep) -> String:
	if step.loop_replay:
		return ""
	var replay: Replay = Replay.load_file(step.replay_path)
	if replay.error != "":
		return "step '%s': %s" % [step.id, replay.error]
	var needed: int = ceili((step.settle_seconds + step.measure_seconds) * FASTEST_HZ)
	if replay.frames.size() < needed:
		return "step '%s' measures %s s but its replay has %d ticks, %d short at %d Hz; set loop_replay" % [
			step.id, step.settle_seconds + step.measure_seconds, replay.frames.size(),
			needed - replay.frames.size(), int(FASTEST_HZ)]
	return ""


func test_every_m1_frame_budget_step_loops_or_fits_at_120_hz() -> String:
	var found: Array[AcceptanceSuite] = AcceptanceSuite.load_named("m1")
	if found.size() != 1 or found[0].error != "":
		return "m1 did not load: %s" % (found[0].error if found.size() == 1 else "no suite")
	var seen: Array[String] = []
	for step: AcceptanceStep in found[0].steps:
		if not step.has_check(AcceptanceStep.CHECK_FRAME_BUDGET):
			continue
		seen.append(step.id)
		var problem: String = overrun_problem(step)
		if problem != "":
			return problem
	for id: String in M1_IDS:
		if not seen.has(id):
			return "m1 has no frame_budget step '%s' (found %s)" % [id, seen]
	return ""


func test_both_m1_frame_budget_steps_loop() -> String:
	var suite: AcceptanceSuite = AcceptanceSuite.load_named("m1")[0]
	for step: AcceptanceStep in suite.steps:
		if M1_IDS.has(step.id) and not step.loop_replay:
			return "step '%s' does not loop its replay" % step.id
	return ""


func test_a_short_plain_step_fails_and_the_same_step_looping_passes() -> String:
	var text: String = "{\"name\": \"x\", \"steps\": [{\"id\": \"short\", \"replay\": \"%s\", " % SHORT_REPLAY \
		+ "\"checks\": [\"frame_budget\"], \"settle_seconds\": 2, \"measure_seconds\": 30, " \
		+ "\"max_over_budget_share\": 0.01, \"budget_slack_ms\": 1%s}]}"
	var plain: AcceptanceSuite = AcceptanceSuite.parse_json(text % "")
	if plain.error != "":
		return plain.error
	var problem: String = overrun_problem(plain.steps[0])
	if not problem.contains("short") or not problem.contains("loop_replay"):
		return "a short replay that does not loop gave '%s'" % problem
	var looping: AcceptanceSuite = AcceptanceSuite.parse_json(text % ", \"loop_replay\": true")
	if looping.error != "":
		return looping.error
	if overrun_problem(looping.steps[0]) != "":
		return "a looping step was still flagged"
	return ""


func test_a_replay_long_enough_at_120_hz_passes_without_looping() -> String:
	var step: AcceptanceStep = AcceptanceStep.new()
	step.id = "long_enough"
	step.replay_path = "res://acceptance/replays/frame_budget_flight.replay"
	step.settle_seconds = 1.0
	step.measure_seconds = 20.0
	# 21 s at 120 Hz is 2,520 ticks; the flight has 3,000.
	if overrun_problem(step) != "":
		return overrun_problem(step)
	step.measure_seconds = 30.0
	if overrun_problem(step) == "":
		return "31 s at 120 Hz (3,720 ticks) was not flagged against 3,000"
	return ""
