class_name AcceptanceCpuGpuTimes
extends RefCounted

## The CPU and GPU time of each frame the `frame_budget` check measures, each
## judged against the refresh budget (#1615, PRF-2: "CPU and GPU frame time
## each under 11.1 ms at 90 Hz"). Whole-frame time alone cannot tell which
## side is late, and on the headset the whole frame also holds the wait for
## the display, so a frame can pass while the GPU is over its share.
##
## The times are read the way the render scaler reads them (`RenderFrameTimes`,
## #1509): the CPU time is only work, never the wait for the display; the GPU
## time is the viewport's GPU timestamps. The scripts' part runs from the
## tree's `process_frame` to the render server's `frame_pre_draw`, so it covers
## every node's `_process` whichever order they run in.
##
## A reading of 0, below 0 or not a number means the platform did not report
## it and is left out. A metric with no readings is reported as skipped, never
## as passed (DEV-6, decision record 0005). The arithmetic takes fed samples,
## so the judge is tested without a renderer.

const CPU: String = "cpu"
const GPU: String = "gpu"
const RESULT_KEY: String = "%s_result"

## Milliseconds per frame, only the readings the platform reported.
var cpu_ms: Array[float] = []
var gpu_ms: Array[float] = []

var _parts: RenderFrameTimes = RenderFrameTimes.new()
var _script_ms: float = 0.0
var _viewport: RID = RID()
var _listening: bool = false


## Records one frame's times; a value not reported is left out of its metric.
func add(p_cpu_ms: float, p_gpu_ms: float) -> void:
	if reported(p_cpu_ms):
		cpu_ms.append(p_cpu_ms)
	if reported(p_gpu_ms):
		gpu_ms.append(p_gpu_ms)


static func reported(ms: float) -> bool:
	return is_finite(ms) and ms > 0.0


## Starts measuring on `viewport`; the render times read back start with
## the next frame. Calling it again for the same viewport does nothing.
## Returns whether it was already measuring there.
func start(viewport: Viewport) -> bool:
	if viewport == null:
		return false
	var rid: RID = viewport.get_viewport_rid()
	if _viewport == rid:
		return true
	RenderingServer.viewport_set_measure_render_time(rid, true)
	_viewport = rid
	_listen(viewport.get_tree())
	return false


## Records the last frame the engine finished on `viewport`. A call that
## only starts the measuring records nothing.
func add_frame(viewport: Viewport) -> void:
	if not start(viewport):
		return
	var rid: RID = _viewport
	var render_cpu: float = RenderingServer.viewport_get_measured_render_time_cpu(rid)
	# Without the viewport's own CPU time the sum would be only the scripts' part, too low to judge.
	var cpu: float = RenderFrameTimes.cpu_ms_of(_script_ms,
		Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
		RenderingServer.get_frame_setup_time_cpu(), render_cpu) if reported(render_cpu) else 0.0
	add(cpu, RenderFrameTimes.read_gpu_ms(rid))


func _listen(tree: SceneTree) -> void:
	if _listening or tree == null:
		return
	tree.process_frame.connect(_parts.begin_process)
	RenderingServer.frame_pre_draw.connect(_scripts_done)
	_listening = true


func _scripts_done() -> void:
	_script_ms = _parts.script_ms()


## Stops listening to the tree and the render server, once.
func end(tree: SceneTree) -> void:
	if not _listening:
		return
	if tree != null and tree.process_frame.is_connected(_parts.begin_process):
		tree.process_frame.disconnect(_parts.begin_process)
	if RenderingServer.frame_pre_draw.is_connected(_scripts_done):
		RenderingServer.frame_pre_draw.disconnect(_scripts_done)
	_listening = false


## [result, message] for both metrics against `limit_ms` (the frame time at
## the rate in use plus the step's slack) and `max_share` of frames over it,
## the rules whole-frame time is judged by. Either over fails; a metric not
## reported is skipped. Adds p95, max, count and result per metric to
## `measurements`.
func judge(limit_ms: float, max_share: float, measurements: Dictionary) -> Array:
	var cpu: Array = judge_metric(CPU, cpu_ms, limit_ms, max_share, measurements)
	var gpu: Array = judge_metric(GPU, gpu_ms, limit_ms, max_share, measurements)
	var failed: bool = cpu[0] == AcceptanceReport.RESULT_FAIL or gpu[0] == AcceptanceReport.RESULT_FAIL
	var both_passed: bool = cpu[0] == AcceptanceReport.RESULT_PASS and gpu[0] == AcceptanceReport.RESULT_PASS
	var result: String = AcceptanceReport.RESULT_FAIL if failed \
		else (AcceptanceReport.RESULT_PASS if both_passed else AcceptanceReport.RESULT_SKIPPED)
	return [result, "%s; %s" % [cpu[1], gpu[1]]]


## [result, message] for one metric's `values` (milliseconds).
static func judge_metric(metric: String, values: Array[float], limit_ms: float, max_share: float,
		measurements: Dictionary) -> Array:
	var label: String = metric.to_upper()
	measurements["%s_frame_count" % metric] = values.size()
	if values.is_empty():
		measurements[RESULT_KEY % metric] = AcceptanceReport.RESULT_SKIPPED
		return [AcceptanceReport.RESULT_SKIPPED, "%s time skipped: not reported by this platform" % label]
	var sorted: Array[float] = values.duplicate()
	sorted.sort()
	var p95: float = _nearest_rank(sorted, 0.95)
	var p99: float = _nearest_rank(sorted, 0.99)
	var high: float = sorted[sorted.size() - 1]
	var over: int = 0
	for ms: float in sorted:
		if ms > limit_ms:
			over += 1
	var share: float = float(over) / sorted.size()
	measurements["%s_p95_ms" % metric] = snappedf(p95, 0.01)
	measurements["%s_p99_ms" % metric] = snappedf(p99, 0.01)
	measurements["%s_max_ms" % metric] = snappedf(high, 0.01)
	measurements["%s_over_budget_share" % metric] = snappedf(share, 0.0001)
	var numbers: String = "%s p95 %.2f, max %.2f ms (%d frames, %s over)" % [label, p95, high, sorted.size(),
		_percent(share)]
	var problem: String = ""
	if p99 > limit_ms:
		problem = "%s p99 %.2f ms over the %.2f ms limit" % [label, p99, limit_ms]
	elif share > max_share:
		problem = "%s time: %s of frames over budget, allowed %s" % [label, _percent(share), _percent(max_share)]
	measurements[RESULT_KEY % metric] = AcceptanceReport.RESULT_FAIL if problem != "" else AcceptanceReport.RESULT_PASS
	if problem != "":
		return [AcceptanceReport.RESULT_FAIL, "%s: %s" % [problem, numbers]]
	return [AcceptanceReport.RESULT_PASS, numbers]


## As `FrameStats.percentile_ms`, on values already sorted.
static func _nearest_rank(sorted: Array[float], fraction: float) -> float:
	var rank: int = ceili(fraction * sorted.size())
	return sorted[clampi(rank, 1, sorted.size()) - 1]


static func _percent(fraction: float) -> String:
	return "%s%%" % snappedf(fraction * 100.0, 0.1)
