class_name AcceptancePictureTimes
extends RefCounted

## What a second picture of the scene costs by itself (#3199, PRF-2): the CPU and GPU
## time of Godot's viewport timers for its viewport. The main viewport's times leave it
## out, so `add_to` puts it into the frame's.
##
## `AcceptanceEyeMirror` asks the render server for them, but the server keeps a reading
## only for a viewport that is drawn again in the frame the reading arrives in, some
## frames late. A picture drawn every second or third frame so has none. The timers' marks
## are therefore read from the rendering device, where they stand for one frame each.

const BEGIN: String = "vp_begin_%d"
const END: String = "vp_end_%d"

var cpu_ms: Array[float] = []
var gpu_ms: Array[float] = []

var _viewport: RID = RID()
## The device's number of the last frame read.
var _frame: int = -1


func start(viewport: Viewport) -> void:
	_viewport = viewport.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(_viewport, true)


## Once a frame: takes in the marks that arrived and returns the picture's (CPU, GPU)
## milliseconds among them, 0 when it was not drawn in their frame or they are not reported.
func read() -> Vector2:
	var device: RenderingDevice = RenderingServer.get_rendering_device()
	if device == null or not _viewport.is_valid() or device.get_captured_timestamps_frame() == _frame:
		return Vector2.ZERO
	_frame = device.get_captured_timestamps_frame()
	var cpu_usec: Dictionary[String, int] = {}
	var gpu_nsec: Dictionary[String, int] = {}
	for index: int in device.get_captured_timestamps_count():
		var mark: String = device.get_captured_timestamp_name(index)
		cpu_usec[mark] = device.get_captured_timestamp_cpu_time(index)
		gpu_nsec[mark] = device.get_captured_timestamp_gpu_time(index)
	return take(_viewport.get_id(), cpu_usec, gpu_nsec)


## `read` for the marks given, by name.
func take(viewport_id: int, cpu_usec: Dictionary[String, int], gpu_nsec: Dictionary[String, int]) -> Vector2:
	var begin: String = BEGIN % viewport_id
	var end_mark: String = END % viewport_id
	if not cpu_usec.has(begin) or not cpu_usec.has(end_mark):
		return Vector2.ZERO
	var spent: Vector2 = Vector2((cpu_usec[end_mark] - cpu_usec[begin]) / 1000.0,
		(gpu_nsec[end_mark] - gpu_nsec[begin]) / 1000000.0).max(Vector2.ZERO)
	if spent.x > 0.0:
		cpu_ms.append(spent.x)
	if spent.y > 0.0:
		gpu_ms.append(spent.y)
	return spent


## Adds `spent` (CPU, GPU) milliseconds to the last frame of `times`, whose sizes were
## `before` ahead of that frame. A side the frame has no reading of stays without one.
static func add_to(times: AcceptanceCpuGpuTimes, before: Vector2i, spent: Vector2) -> void:
	if times.cpu_ms.size() > before.x:
		times.cpu_ms[-1] = maxf(times.cpu_ms[-1] + spent.x, 0.0)
	if times.gpu_ms.size() > before.y:
		times.gpu_ms[-1] = maxf(times.gpu_ms[-1] + spent.y, 0.0)


func end() -> void:
	if _viewport.is_valid():
		RenderingServer.viewport_set_measure_render_time(_viewport, false)
	_viewport = RID()


## "each picture 0.52/0.70 ms CPU, 1.90/2.40 ms GPU (mean/p95)", with the numbers in `measurements`.
func report(measurements: Dictionary) -> String:
	return "each picture %s, %s (mean/p95)" % [_side("cpu", cpu_ms, measurements), _side("gpu", gpu_ms, measurements)]


static func _side(side: String, values: Array[float], measurements: Dictionary) -> String:
	if values.is_empty():
		return "%s not reported" % side.to_upper()
	var mean: float = AcceptanceCpuParts.mean_of(values)
	var p95: float = AcceptanceCpuParts.percentile(values, 0.95)
	measurements["picture_%s_mean_ms" % side] = snappedf(mean, 0.01)
	measurements["picture_%s_p95_ms" % side] = snappedf(p95, 0.01)
	return "%.2f/%.2f ms %s" % [mean, p95, side.to_upper()]
