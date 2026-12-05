extends RefCounted

## `AcceptanceCpuParts` (#1855, PRF-1, PRF-2): a frame_budget step's CPU time
## split into the simulation tick, the robots' thinking, the view update and
## draw submission, reported on every platform and never judged.


class FakeMain:
	extends Node
	var session: LocalSession = LocalSession.new()


func test_the_view_update_is_the_scripts_without_the_tick() -> String:
	var parts: AcceptanceCpuParts = AcceptanceCpuParts.new()
	parts.add(2.0, 1.5, 6.0, 3.0)
	parts.add(1.0, 0.5, 4.0, 2.0)
	var measurements: Dictionary = {}
	var summary: String = parts.report(measurements)
	var expected: Dictionary = {"cpu_sim_tick_mean_ms": 1.5, "cpu_robots_mean_ms": 1.0,
		"cpu_view_update_mean_ms": 3.5, "cpu_draw_submission_mean_ms": 2.5, "cpu_sim_tick_p95_ms": 2.0,
		"cpu_view_update_p95_ms": 4.0, "cpu_parts_frames": 2}
	for key: String in expected:
		if not is_equal_approx(float(measurements.get(key, -1.0)), float(expected[key])):
			return "%s is %s, expected %s" % [key, measurements.get(key), expected[key]]
	for label: String in AcceptanceCpuParts.LABELS.values():
		if not summary.contains(label):
			return "the summary does not name %s: %s" % [label, summary]
	return ""


func test_a_part_not_read_is_said_so_and_not_counted_as_zero() -> String:
	var parts: AcceptanceCpuParts = AcceptanceCpuParts.new()
	parts.add(1.0, 0.5, 0.0, -1.0)
	var measurements: Dictionary = {}
	var summary: String = parts.report(measurements)
	if measurements.has("cpu_view_update_mean_ms") or measurements.has("cpu_draw_submission_mean_ms"):
		return "a part never read was reported with a number"
	if not summary.contains("view update not read") or not summary.contains("draw submission not read"):
		return "the summary does not say which parts were not read: %s" % summary
	if not is_equal_approx(float(measurements["cpu_sim_tick_mean_ms"]), 1.0):
		return "the tick was not kept"
	return ""


func test_no_frames_reports_none() -> String:
	var measurements: Dictionary = {}
	var summary: String = AcceptanceCpuParts.new().report(measurements)
	if measurements["cpu_parts_frames"] != 0 or not summary.contains("no frames"):
		return "an empty sampler reported %s" % summary
	return ""


func test_the_settle_period_is_left_out_and_the_measured_one_is_kept() -> String:
	var parts: AcceptanceCpuParts = AcceptanceCpuParts.new(0.5, 1.0)
	var last: Array[float] = [3.0, 1.0, 0.5]
	parts.set("_last", last)
	for frame: int in 30:
		parts.add_frame(0.1)
	var kept: int = (parts.samples[AcceptanceCpuParts.PART_TICK] as Array).size()
	# 0.5 s settling is 5 frames; the next 10 fill the measured second.
	if kept != 10:
		return "%d frames kept, expected 10" % kept
	return ""


func test_the_simulation_gets_the_clock_and_loses_it_at_the_end() -> String:
	var main: FakeMain = FakeMain.new()
	var parts: AcceptanceCpuParts = AcceptanceCpuParts.new(0.0, 1.0)
	parts.begin(main)
	var result: String = ""
	if main.session.sim.phase_marks != parts.clock:
		result = "the simulation was not given the clock"
	main.session = LocalSession.new()  # A level switch builds a new simulation.
	parts.add_frame(0.01)
	if result == "" and main.session.sim.phase_marks != parts.clock:
		result = "the new simulation was not given the clock"
	parts.end()
	if result == "" and main.session.sim.phase_marks != null:
		result = "the simulation kept the clock after the step"
	main.free()
	return result


func test_the_clock_times_the_tick_and_the_robots_and_hashes_the_same() -> String:
	var scene: StressScene = StressScene.load_file()
	if scene.error != "":
		return scene.error
	var replay: Replay = scene.replay(30)
	var clock: AcceptanceCpuParts.Clock = AcceptanceCpuParts.Clock.new()
	var timed: Sim = preload("res://tests/test_sim_phase_marks.gd").fly(replay, clock)
	var plain: Sim = replay.run()
	if timed == null or plain == null or timed.state_hash() != plain.state_hash():
		return "the clock changed the simulation"
	var taken: Array[float] = clock.take()
	if not taken[0] > 0.0 or taken[1] > taken[0]:
		return "30 ticks timed at %.3f ms with robots at %.3f ms" % [taken[0], taken[1]]
	var zero: Array[float] = [0.0, 0.0]
	if clock.take() != zero:
		return "a second take did not start from zero"
	return ""
