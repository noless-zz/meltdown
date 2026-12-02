extends RefCounted

## The frame_budget check judges CPU and GPU time each (#1615, PRF-2, PRF-1,
## DEV-6): CPU over with GPU under fails on CPU, GPU over with CPU under fails
## on GPU, both under passes with p95 and max for each beside the whole-frame
## figures, and a side the platform does not report is skipped, never passed.
## The m6 `stress_scene_frames` step's sampler reads both.

const FRAME_90: float = 1.0 / 90.0
const PERF_PART: String = "res://acceptance/suites/m6/perf.json"


func _step() -> AcceptanceStep:
	var step: AcceptanceStep = AcceptanceStep.new()
	step.id = "frame_budget"
	step.checks.append(AcceptanceStep.CHECK_FRAME_BUDGET)
	step.settle_seconds = 2.0
	step.measure_seconds = 30.0
	step.max_over_budget_share = 0.01
	step.budget_slack_ms = 1.0
	return step


## 2700 whole frames that hold 90 Hz: the display wait hides which side is late.
func _frames() -> Array[float]:
	var frames: Array[float] = []
	for index: int in 2700:
		frames.append(FRAME_90 + (0.0002 if index % 2 == 0 else -0.0002))
	return frames


## 2700 frames' CPU and GPU times, `cpu_ms` and `gpu_ms` each (0 = not reported).
func _times(cpu_ms: float, gpu_ms: float) -> AcceptanceCpuGpuTimes:
	var times: AcceptanceCpuGpuTimes = AcceptanceCpuGpuTimes.new()
	for index: int in 2700:
		times.add(cpu_ms, gpu_ms)
	return times


func _judge(times: AcceptanceCpuGpuTimes, measurements: Dictionary) -> Array:
	return AcceptanceFrameBudgetCheck.judge(_frames(), 90.0, _step(), measurements, FrameStats.BUDGET_PATH,
		null, RenderBudget.BUDGET_PATH, null, times)


func test_cpu_over_and_gpu_under_fails_on_cpu() -> String:
	var measurements: Dictionary = {}
	var outcome: Array = _judge(_times(13.0, 8.0), measurements)
	if outcome[0] != AcceptanceReport.RESULT_FAIL or not str(outcome[1]).contains("CPU p99 13.00 ms over"):
		return "CPU 13 ms, GPU 8 ms: %s" % [outcome]
	if str(outcome[1]).contains("GPU p99") or measurements["gpu_result"] != AcceptanceReport.RESULT_PASS:
		return "the GPU was blamed too: %s, %s" % [outcome[1], measurements]
	return ""


func test_gpu_over_and_cpu_under_fails_on_gpu() -> String:
	var measurements: Dictionary = {}
	var outcome: Array = _judge(_times(7.0, 12.8), measurements)
	if outcome[0] != AcceptanceReport.RESULT_FAIL or not str(outcome[1]).contains("GPU p99 12.80 ms over"):
		return "CPU 7 ms, GPU 12.8 ms: %s" % [outcome]
	if str(outcome[1]).contains("CPU p99") or measurements["cpu_result"] != AcceptanceReport.RESULT_PASS:
		return "the CPU was blamed too: %s, %s" % [outcome[1], measurements]
	return ""


func test_both_under_passes_with_p95_and_max_beside_the_whole_frame() -> String:
	var times: AcceptanceCpuGpuTimes = _times(7.5, 9.0)
	times.add(10.5, 11.9)  # One slow frame: the max, under the 12.1 ms limit.
	var measurements: Dictionary = {}
	var outcome: Array = _judge(times, measurements)
	if outcome[0] != AcceptanceReport.RESULT_PASS:
		return "CPU 7.5 ms, GPU 9 ms: %s" % [outcome]
	var wanted: Dictionary = {"cpu_p95_ms": 7.5, "cpu_max_ms": 10.5, "gpu_p95_ms": 9.0, "gpu_max_ms": 11.9,
		"cpu_frame_count": 2701, "gpu_frame_count": 2701}
	for key: String in wanted:
		if not measurements.has(key) or not is_equal_approx(float(measurements[key]), float(wanted[key])):
			return "%s is %s, expected %s" % [key, measurements.get(key), wanted[key]]
	for key: String in ["p95_ms", "max_ms", "cpu_result", "gpu_result"]:
		if not measurements.has(key):
			return "%s missing beside the whole-frame figures: %s" % [key, measurements]
	var summary: String = str(measurements["summary"])
	if outcome[1] != summary or not summary.contains("p95") or not summary.contains("CPU p95 7.50, max 10.50 ms") \
			or not summary.contains("GPU p95 9.00, max 11.90 ms"):
		return "the report does not list both sides: %s" % summary
	return ""


func test_a_side_not_reported_is_skipped_never_passed() -> String:
	var measurements: Dictionary = {}
	var outcome: Array = _judge(_times(7.0, 0.0), measurements)
	if measurements.get("gpu_result") != AcceptanceReport.RESULT_SKIPPED or measurements.get("gpu_frame_count") != 0:
		return "GPU not reported, yet %s" % [measurements]
	if not str(outcome[1]).contains("GPU time skipped: not reported by this platform"):
		return "the report does not say the GPU was skipped: %s" % outcome[1]
	if measurements.has("gpu_p95_ms") or measurements.get("cpu_result") != AcceptanceReport.RESULT_PASS:
		return "numbers for an unreported side, or the CPU not judged: %s" % [measurements]
	var alone: Array = _times(7.0, 0.0).judge(12.1, 0.01, {})
	if alone[0] != AcceptanceReport.RESULT_SKIPPED:
		return "CPU passed and GPU missing judged %s, expected skipped" % alone[0]
	# A side missing never hides the other being over.
	if _times(14.0, 0.0).judge(12.1, 0.01, {})[0] != AcceptanceReport.RESULT_FAIL:
		return "CPU over with GPU missing did not fail"
	return ""


func test_readings_not_reported_are_left_out() -> String:
	var times: AcceptanceCpuGpuTimes = AcceptanceCpuGpuTimes.new()
	for bad: float in [0.0, -1.0, NAN, INF]:
		times.add(bad, bad)
	times.add(5.0, 6.0)
	if times.cpu_ms != [5.0] or times.gpu_ms != [6.0]:
		return "kept %s and %s" % [times.cpu_ms, times.gpu_ms]
	return ""


func test_too_many_frames_over_on_one_side_fails() -> String:
	# 0.9% of GPU frames at 12.5 ms: the p99 stays under the 12.1 ms limit, the share allowed is 0.5%.
	var times: AcceptanceCpuGpuTimes = AcceptanceCpuGpuTimes.new()
	for index: int in 1000:
		times.add(6.0, 12.5 if index < 9 else 9.0)
	var measurements: Dictionary = {}
	var outcome: Array = times.judge(12.1, 0.005, measurements)
	if outcome[0] != AcceptanceReport.RESULT_FAIL or not str(outcome[1]).contains("GPU time: 0.9% of frames over budget"):
		return "0.9%% of GPU frames over with 0.5%% allowed: %s" % [outcome]
	return ""


func test_the_m6_stress_scene_frames_step_reads_both() -> String:
	var found: Array[AcceptanceSuite] = AcceptanceSuite.load_named("m6")
	if found.size() != 1 or found[0].error != "":
		return "m6 does not load"
	var step: AcceptanceStep = null
	for candidate: AcceptanceStep in found[0].steps:
		if candidate.id == "stress_scene_frames":
			step = candidate
	if step == null or not step.has_check(AcceptanceStep.CHECK_FRAME_BUDGET):
		return "%s has no stress_scene_frames step with the frame_budget check" % PERF_PART
	var measured: AcceptanceFrameBudgetCheck = AcceptanceFrameBudgetCheck.new(step)
	if measured.times == null:
		return "the step's sampler takes no CPU and GPU times"
	for index: int in 90:
		measured.frames.append(FRAME_90)
		measured.times.add(14.0, 8.0)
	var measurements: Dictionary = {}
	var outcome: Array = AcceptanceFrameBudgetCheck.judge(measured.frames, 90.0, step, measurements,
		FrameStats.BUDGET_PATH, null, RenderBudget.BUDGET_PATH, null, measured.times)
	if outcome[0] != AcceptanceReport.RESULT_FAIL or not measurements.has("cpu_p95_ms") \
			or not measurements.has("gpu_p95_ms"):
		return "a 14 ms CPU on the m6 step: %s, %s" % [outcome, measurements]
	return ""


func test_settle_frames_take_no_cpu_or_gpu_time() -> String:
	var measured: AcceptanceFrameBudgetCheck = AcceptanceFrameBudgetCheck.new(_step())
	for index: int in 90:  # One second, inside the two-second settle.
		measured.add(FRAME_90)
	measured.times.end(Engine.get_main_loop() as SceneTree)
	if not measured.times.cpu_ms.is_empty() or not measured.times.gpu_ms.is_empty():
		return "settle frames were sampled: %d CPU, %d GPU" % [measured.times.cpu_ms.size(), measured.times.gpu_ms.size()]
	return ""
