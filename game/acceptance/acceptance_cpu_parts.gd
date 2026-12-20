class_name AcceptanceCpuParts
extends RefCounted

## Where a frame_budget step's CPU time goes (#1855, PRF-1, PRF-2): the
## stress scene's CPU p95 was 18.29 ms on the headset against 9.33 at
## 120 Hz, and whole-frame CPU time could not say which part to cut. Each
## measured frame is split into
## - the simulation tick (`Sim.step`, core), timed by `SimPhaseMarks`;
## - the robots' thinking inside it (`RobotTick.advance`);
## - the view update: every script's `_process` but the simulation (the
##   scene's views, cockpit, sound, and the acceptance samplers themselves);
## - draw submission: the render server's frame setup and the viewport's
##   render CPU time (`RenderFrameTimes`), which grows with draw calls.
##
## Reported on every platform, never judged: the simulator and the desktop
## say where time goes and how many draw calls there are, the headset says
## how long it takes (decision record 0005). Off the headset the frame_budget
## check is skipped, so the draw calls sampled here are the only ones there.
## Nothing here writes simulation state: the marks only read the clock.
##
## On a headless display nothing is drawn and no frame is sampled, unless the launch switch of
## `AcceptanceHeadlessParts` is given (#2720).

const PART_TICK: String = "sim_tick"
const PART_ROBOTS: String = "robots"
const PART_VIEW: String = "view_update"
const PART_DRAW: String = "draw_submission"
const PARTS: Array[String] = [PART_TICK, PART_ROBOTS, PART_VIEW, PART_DRAW]
const LABELS: Dictionary[String, String] = {PART_TICK: "simulation tick", PART_ROBOTS: "robot thinking",
	PART_VIEW: "view update", PART_DRAW: "draw submission"}
const DRAW_CALLS_KEY: String = "sampled_draw_calls"


## The clock `Sim.step` is given: microseconds in the tick and in the robots
## since the last `take`.
class Clock:
	extends SimPhaseMarks
	var _begun: Dictionary[int, int] = {}
	var _usec: Dictionary[int, int] = {}

	func begin(phase: SimPhaseMarks.Phase) -> void:
		_begun[phase] = Time.get_ticks_usec()

	func end(phase: SimPhaseMarks.Phase) -> void:
		if _begun.has(phase):
			var took: int = Time.get_ticks_usec() - _begun[phase]
			_usec[phase] = _usec.get(phase, 0) + took
			if phase == SimPhaseMarks.Phase.TICK:  # The robots think inside the tick.
				ViewPartTimes.skip(took)
			_begun.erase(phase)

	## [tick ms, robots ms] since the last call.
	func take() -> Array[float]:
		var taken: Array[float] = [_usec.get(SimPhaseMarks.Phase.TICK, 0) / 1000.0,
			_usec.get(SimPhaseMarks.Phase.ROBOTS, 0) / 1000.0]
		_usec.clear()
		return taken


var settle_seconds: float = 0.0
var measure_seconds: float = 0.0
## Milliseconds per frame by part; a part not read on a frame is left out.
var samples: Dictionary[String, Array] = {}
var draw_calls: Array[float] = []
var clock: Clock = Clock.new()
## The view update split by view system (#2583).
var view_parts: AcceptanceViewParts = AcceptanceViewParts.new()
## Each measured frame as a row, for the over-budget lines (#1953).
var over_budget: AcceptanceOverBudgetLog = AcceptanceOverBudgetLog.load_file()

## Ends the frames where none are drawn, when the launch switch asks for it, or null (#2720).
var headless: AcceptanceHeadlessParts = null

var _main: Node = null
var _seen_seconds: float = 0.0
var _seen_frames: int = 0
var _times: RenderFrameTimes = RenderFrameTimes.new()
## The last finished frame's [script, tick, robots] ms, taken when it was drawn.
var _last: Array[float] = []
## The last finished frame's view systems, usec by part (`ViewPartTimes`).
var _last_views: Dictionary[StringName, int] = {}
## Names the engine's work before the first script and after the last (#2654).
var _edges: AcceptanceFrameEdges = AcceptanceFrameEdges.new()
var _listening: bool = false
var _viewport: RID = RID()


func _init(p_settle_seconds: float = 0.0, p_measure_seconds: float = 0.0) -> void:
	settle_seconds = p_settle_seconds
	measure_seconds = p_measure_seconds
	for part: String in PARTS:
		samples[part] = [] as Array[float]


## Starts timing `main`'s simulation and its frames.
func begin(main: Node) -> void:
	_main = main
	_attach()
	ViewPartTimes.set_enabled(true)
	var tree: SceneTree = main.get_tree() if main != null and main.is_inside_tree() else null
	if tree != null:
		listen(tree)


## Starts timing `tree`'s frames; tests pass a tree of their own.
func listen(tree: SceneTree) -> void:
	if _listening:
		return
	tree.process_frame.connect(_times.begin_process)
	if headless != null:
		headless.start(_frame_drawn)
		_edges.attach(tree, headless.scripts_done.bind(tree))
	else:
		_edges.attach(tree)
		RenderingServer.frame_pre_draw.connect(_frame_drawn)
	_viewport = tree.root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(_viewport, true)
	_listening = true


## One frame of the step; the last finished frame's parts are recorded once
## the settle period is over, until the measured period is.
func add_frame(frame_seconds: float) -> void:
	_attach()  # A level switch builds a new simulation.
	if not frame_seconds > 0.0 or _seen_seconds >= settle_seconds + measure_seconds:
		return
	# Headless, every run samples the same ticks, however long its frames are.
	_seen_seconds += frame_seconds if headless == null else ShipState.TICK_DT
	_seen_frames += 1
	var counted: Array = over_budget.read_counters()  # Every frame, so a measured frame's counts are its own.
	if _seen_seconds <= settle_seconds or _last.is_empty():
		return
	if headless != null:  # Nothing is drawn, and no frame is held against a limit.
		add(_last[1], _last[2], _last[0], 0.0, _last_views)
		return
	var draw_ms: float = 0.0
	if _viewport.is_valid():
		draw_ms = RenderFrameTimes.cpu_ms_of(0.0, 0.0, RenderingServer.get_frame_setup_time_cpu(),
			RenderingServer.viewport_get_measured_render_time_cpu(_viewport))
	var parts: Dictionary = add(_last[1], _last[2], _last[0], draw_ms, _last_views)
	var calls: float = RenderStats.read_draw_calls()
	if calls >= 0.0:
		draw_calls.append(calls)
	var gpu: float = RenderFrameTimes.read_gpu_ms(_viewport) if _viewport.is_valid() else 0.0
	over_budget.add(_seen_frames, _seen_seconds, frame_seconds * 1000.0, parts,
		gpu if AcceptanceCpuGpuTimes.reported(gpu) else AcceptanceOverBudgetLog.NOT_READ, calls, counted[0], counted[1])


## Records one frame's parts in ms. `script_ms` is every script's `_process`,
## the simulation included; 0 or less means it was not read, as for `draw_ms`.
## `views` is the frame's view systems in usec, split out of the view update.
## Returns the parts recorded, by part name.
func add(tick_ms: float, robots_ms: float, script_ms: float, draw_ms: float, views: Dictionary = {}) -> Dictionary:
	var parts: Dictionary = {PART_TICK: maxf(tick_ms, 0.0), PART_ROBOTS: maxf(robots_ms, 0.0)}
	if AcceptanceCpuGpuTimes.reported(script_ms):
		parts[PART_VIEW] = maxf(script_ms - maxf(tick_ms, 0.0), 0.0)
		view_parts.add(parts[PART_VIEW], views)
	if AcceptanceCpuGpuTimes.reported(draw_ms):
		parts[PART_DRAW] = draw_ms
	for part: String in parts:
		(samples[part] as Array).append(parts[part])
	return parts


## Stops timing: the simulation loses its clock and the signals are let go.
func end() -> void:
	ViewPartTimes.set_enabled(false)
	var sim: Sim = _sim()
	if sim != null and sim.phase_marks == clock:
		sim.phase_marks = null
	if _listening:
		var tree: SceneTree = _main.get_tree() if _main != null and _main.is_inside_tree() else null
		_edges.detach(tree)
		if tree != null and tree.process_frame.is_connected(_times.begin_process):
			tree.process_frame.disconnect(_times.begin_process)
		if RenderingServer.frame_pre_draw.is_connected(_frame_drawn):
			RenderingServer.frame_pre_draw.disconnect(_frame_drawn)
		if headless != null:
			headless.stop()
		_listening = false
	_main = null


## Adds each part's mean and p95 (and the draw calls sampled) to
## `measurements` and returns the one-line summary.
func report(measurements: Dictionary) -> String:
	var frames: int = (samples[PART_TICK] as Array).size()
	measurements["cpu_parts_frames"] = frames
	if frames == 0:
		measurements["cpu_parts_summary"] = "CPU parts: no frames sampled"
		return measurements["cpu_parts_summary"]
	var shown: PackedStringArray = PackedStringArray()
	for part: String in PARTS:
		var values: Array[float] = []
		values.assign(samples[part])
		if values.is_empty():
			shown.append("%s not read" % LABELS[part])
			continue
		var mean: float = mean_of(values)
		var p95: float = percentile(values, 0.95)
		measurements["cpu_%s_mean_ms" % part] = snappedf(mean, 0.01)
		measurements["cpu_%s_p95_ms" % part] = snappedf(p95, 0.01)
		shown.append("%s %.2f/%.2f" % [LABELS[part], mean, p95])
	var summary: String = "CPU parts, mean/p95 ms over %d frames: %s" % [frames, ", ".join(shown)]
	if not draw_calls.is_empty():
		measurements["%s_p95" % DRAW_CALLS_KEY] = percentile(draw_calls, 0.95)
		measurements["%s_max" % DRAW_CALLS_KEY] = draw_calls.max()
		summary += "; draw calls p95 %d" % int(percentile(draw_calls, 0.95))
	summary += "; " + view_parts.report(measurements)
	if headless != null:
		measurements[AcceptanceHeadlessParts.MEASUREMENT_KEY] = AcceptanceHeadlessParts.NOTE
		summary = "%s: %s" % [AcceptanceHeadlessParts.NOTE, summary]
	measurements["cpu_parts_summary"] = summary
	return summary


static func mean_of(values: Array[float]) -> float:
	var total: float = 0.0
	for value: float in values:
		total += value
	return total / values.size() if not values.is_empty() else 0.0


## Nearest rank, as `FrameStats.percentile_ms`; 0 with no values.
static func percentile(values: Array[float], fraction: float) -> float:
	if values.is_empty():
		return 0.0
	var sorted: Array[float] = values.duplicate()
	sorted.sort()
	return sorted[clampi(ceili(fraction * sorted.size()), 1, sorted.size()) - 1]


func _sim() -> Sim:
	var session: LocalSession = _main.get("session") as LocalSession if _main != null else null
	return session.sim if session != null else null


func _attach() -> void:
	var sim: Sim = _sim()
	if sim != null and sim.phase_marks != clock:
		sim.phase_marks = clock


func _frame_drawn() -> void:
	_edges.drawn()
	var ticked: Array[float] = clock.take()
	_last = [_times.script_ms(), ticked[0], ticked[1]]
	_last_views = ViewPartTimes.take()
