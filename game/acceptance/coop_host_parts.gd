class_name CoopHostParts
extends AcceptanceCpuParts

## Where the frame of the m5 `coop_host` step goes (#2703, PRF-9, PRF-2): the
## parts a frame_budget step reports (`AcceptanceCpuParts`), beside them each
## end of the hosted session (`CoopTimedHosting`), and the frame's CPU and GPU
## time. Reported, never judged: the step's limits are on whole frames.
##
## The hosted session is not the scene's own (`CoopBotHost`), so "simulation
## tick" is the solo game the scene keeps flying beside it. The session runs
## inside the runner's frame; its time is taken out of the view update, where
## it would look like the scene's work.
##
## Where nothing is drawn the frame ends as in `AcceptanceHeadlessParts`, always
## and not only by its launch switch, and frames are held to `HEADLESS_FPS`:
## a bare loop runs thousands of frames with no tick between two that have one,
## and the time per frame would say nothing.

const HEADLESS_FPS: int = 90
const SESSION_LABELS: Dictionary[String, String] = {CoopTimedHosting.HOST: "host",
	CoopTimedHosting.OWN_CLIENT: "own client (agreed step, copy, replay)",
	CoopTimedHosting.NEXT_TICK: "own ship's next tick", CoopTimedHosting.BOTS: "bots"}

## Milliseconds per measured frame by part of the hosted session.
var session_samples: Dictionary[String, Array] = {}
var times: AcceptanceCpuGpuTimes = AcceptanceCpuGpuTimes.new()

var _hosted: CoopTimedHosting = null
var _root: Viewport = null
var _tree: SceneTree = null
## The last finished frame's session parts, usec.
var _last_session: Dictionary[String, int] = {}
var _max_fps: int = 0


## `draws` is whether frames reach a GPU here (`AcceptanceFrameHook.draws`).
func _init(hosted: CoopTimedHosting, draws: bool) -> void:
	super(0.0, INF)  # `CoopHostFrames` settles, and adds only the frames it measures.
	_hosted = hosted
	if not draws:
		headless = AcceptanceHeadlessParts.new()
	for part: String in CoopTimedHosting.PARTS:
		session_samples[part] = [] as Array[float]


func listen(tree: SceneTree) -> void:
	if _listening:
		return
	super(tree)
	_tree = tree
	if headless != null:
		_max_fps = Engine.max_fps
		Engine.max_fps = HEADLESS_FPS
	elif tree.root.is_inside_tree():
		_root = tree.root
		times.start(_root)


## One measured frame: records the last finished one.
func add_frame(frame_seconds: float) -> void:
	var before: int = (samples[PART_TICK] as Array).size()
	super(frame_seconds)
	if (samples[PART_TICK] as Array).size() == before:
		return
	for part: String in CoopTimedHosting.PARTS:
		(session_samples[part] as Array).append(_last_session.get(part, 0) / 1000.0)
	if _root != null:
		times.add_frame(_root)


func end() -> void:
	if _listening:
		if headless != null:
			Engine.max_fps = _max_fps
		times.end(_tree)
	super()
	_tree = null
	_root = null


## The base's report, then the session's parts per frame and per tick of its
## `ticks`, the largest of them, and the frame's CPU and GPU time held against
## `limit_ms` for the report only.
func report_hosting(ticks: int, limit_ms: float, measurements: Dictionary) -> String:
	var lines: PackedStringArray = PackedStringArray([report(measurements)])
	lines.append(_report_session(ticks, measurements))
	lines.append(times.judge(limit_ms, 1.0, measurements)[1])
	return "; ".join(lines)


func _report_session(ticks: int, measurements: Dictionary) -> String:
	var shown: PackedStringArray = PackedStringArray()
	var largest: String = ""
	var largest_ms: float = 0.0
	for part: String in CoopTimedHosting.PARTS:
		var values: Array[float] = []
		values.assign(session_samples[part])
		if values.is_empty():
			continue
		var mean: float = mean_of(values)
		var p95: float = percentile(values, 0.95)
		var per_tick: float = mean * values.size() / maxi(ticks, 1)
		measurements["cpu_hosting_%s_mean_ms" % part] = snappedf(mean, 0.001)
		measurements["cpu_hosting_%s_p95_ms" % part] = snappedf(p95, 0.001)
		measurements["cpu_hosting_%s_per_tick_ms" % part] = snappedf(per_tick, 0.001)
		shown.append("%s %.2f/%.2f/%.2f" % [SESSION_LABELS[part], mean, p95, per_tick])
		if largest == "" or mean > largest_ms:
			largest = part
			largest_ms = mean
	var summary: String = "hosting parts: no frames sampled"
	if largest != "":
		summary = "hosting parts, mean/p95 ms per frame and ms per tick: %s; largest %s" % [", ".join(shown),
			SESSION_LABELS[largest]]
	measurements["hosting_largest"] = largest
	measurements["hosting_parts_summary"] = summary
	return summary


func _frame_drawn() -> void:
	super()
	_last_session = _hosted.take()
	for part: String in _last_session:
		_last[0] -= _last_session[part] / 1000.0
