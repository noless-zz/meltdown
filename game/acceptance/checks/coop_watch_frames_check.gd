extends RefCounted

## The `coop_watch_frames` check (#3199, PRF-1, PRF-2, PRF-9, MP-10): what watching a
## teammate costs a headset. A pilot who is out has a second picture of the mine drawn,
## and on a host it comes on top of the simulation for the whole team.
##
## `CoopWatchFrames` measures six windows: as a joiner and as the host, each with a new
## picture every frame, every second and every third. The report gives each window's
## frames, its CPU and GPU time with the picture's in them, and what one picture took. One
## device run so gives the numbers to choose the rate in `view/watch_picture_look.json`.
##
## Judged are the two windows at the shipped rate, with the budget of `coop_host`: the
## host by the time between drawn frames, the joiner by its CPU and GPU time, because its
## host runs in the same process (`CoopWatchWindow`). The other windows are only
## reported. As in `coop_host`, off the headset a run that works says "skipped", never
## "passed" (decision record 0005), and its windows are short. The settings are in
## `coop_watch_frames.json` beside this file (ARC-4).

const CHECK: String = "coop_watch_frames"
const SETTINGS_PATH: String = "res://acceptance/checks/coop_watch_frames.json"
const HOST_CHECK: GDScript = preload("res://acceptance/checks/coop_host_check.gd")
const NUMBERS: Array[String] = ["run_seed", "settle_seconds", "measure_seconds", "off_headset_seconds",
	"min_ticks_per_second", "max_over_budget_share", "budget_slack_ms"]
const KEY_BY_DROPPED: String = "judge_by_dropped_frames"


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func frame_work() -> Dictionary[String, Callable]:
	return {CHECK: _start}


## The settings in `path`, or {"error": ...} naming the key.
static func settings(path: String = SETTINGS_PATH) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		return {"error": "%s is not a JSON object" % path}
	var found: Dictionary = parsed
	for key: String in NUMBERS:
		if typeof(found.get(key)) not in [TYPE_FLOAT, TYPE_INT] or float(found[key]) < 0.0:
			return {"error": "%s: %s must be a number from 0" % [path, key]}
	if typeof(found.get(KEY_BY_DROPPED)) != TYPE_BOOL:
		return {"error": "%s: %s must be true or false" % [path, KEY_BY_DROPPED]}
	for key: String in found:
		if key != KEY_BY_DROPPED and not NUMBERS.has(key):
			return {"error": "%s: %s is not a setting" % [path, key]}
	return found


static func _start(_step: AcceptanceStep, runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> void:
	var found: Dictionary = settings()
	if found.has("error"):
		frames.results[CHECK] = found["error"]
		return
	var here: bool = HOST_CHECK.on_headset(runner)
	frames.results[CHECK] = CoopWatchFrames.start(frames, runner.main, int(found["run_seed"]),
		float(found["settle_seconds"]) if here else 0.0,
		float(found["measure_seconds"]) if here else float(found["off_headset_seconds"]))


static func _judge(step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	var hook: AcceptanceFrameHook = runner.frame_hook()
	var result: Variant = hook.results.get(CHECK) if hook != null else null
	if typeof(result) == TYPE_STRING:
		return [AcceptanceReport.RESULT_FAIL, result]
	var work: CoopWatchFrames = result as CoopWatchFrames
	if work == null:
		return [AcceptanceReport.RESULT_FAIL, "nothing was watched: the check's frame work did not run"]
	if work.error != "" or not work.done:
		return [AcceptanceReport.RESULT_FAIL, work.error if work.error != "" else "the watching did not run to its end"]
	var hz: float = RefreshRate.UNKNOWN
	if HOST_CHECK.on_headset(runner):
		var rate: RefreshRate = runner.main.get("refresh_rate") as RefreshRate
		if rate == null:
			return [AcceptanceReport.RESULT_FAIL, "the scene has no refresh rate"]
		hz = rate.in_use_hz
	var verdict: Array = judge_windows(work.windows, WatchPictureLook.load_file()[WatchPictureLook.EVERY_KEY],
		settings(), HOST_CHECK.on_headset(runner), hz, HOST_CHECK.limit_ms(runner, settings()), measurements)
	if HOST_CHECK.on_headset(runner):
		return verdict
	return [AcceptanceReport.RESULT_FAIL if step.required else AcceptanceReport.RESULT_SKIPPED,
		"frame times %s; %s" % [AcceptanceFrameBudgetCheck.not_measured_reason(runner.xr_available()), verdict[1]]]


## [result, message] over all windows, the numbers of each in `measurements` under
## "<seat>_every_<n>". The worst of the judged ones, those at `shipped`, is the result.
static func judge_windows(windows: Array[CoopWatchWindow], shipped: int, found: Dictionary, here: bool, hz: float,
		limit_ms: float, measurements: Dictionary) -> Array:
	var results: Array[String] = []
	var lines: PackedStringArray = PackedStringArray()
	measurements["shipped_every_frames"] = shipped
	for window: CoopWatchWindow in windows:
		var numbers: Dictionary = {}
		var verdict: Array = judge_window(window, found, here, hz, limit_ms, numbers)
		if window.every == shipped and numbers.has("parts_summary"):
			verdict[1] = "%s; %s" % [verdict[1], numbers["parts_summary"]]
		measurements["%s_every_%d" % [window.seat, window.every]] = numbers
		if window.every == shipped:
			results.append(verdict[0])
		numbers["judged"] = window.every == shipped
		lines.append("[%s%s] %s" % [window.label(), "" if window.every == shipped else ", only reported", verdict[1]])
	var result: String = AcceptanceReport.RESULT_PASS
	for worse: String in [AcceptanceReport.RESULT_SKIPPED, AcceptanceReport.RESULT_FAIL]:
		if results.has(worse) or results.is_empty():
			result = worse
	return [result, " ".join(lines)]


## [result, message] for one window, its numbers in `numbers`.
static func judge_window(window: CoopWatchWindow, found: Dictionary, here: bool, hz: float, limit_ms: float,
		numbers: Dictionary) -> Array:
	var seconds: float = window.seconds()
	numbers["frames"] = window.frames.size()
	numbers["ticks_per_second"] = snappedf(window.ticks_per_second(), 0.01)
	numbers["pictures"] = window.pictures
	numbers["robots"] = window.robots
	var said: PackedStringArray = PackedStringArray(["%d pictures in %d frames over %.1f s, %.1f ticks/s, %d robots" % [
		window.pictures, window.frames.size(), seconds, window.ticks_per_second(), window.robots],
		window.picture.report(numbers)])
	if window.held != "":
		said.append(window.held)
	var limit: float = limit_ms if here else INF
	var sides: Array = window.times.judge(limit, float(found["max_over_budget_share"]), numbers)
	if window.parts != null:
		# Long, so only the judged window's is in the message too.
		numbers["parts_summary"] = window.parts.report_hosting(window.ticks, limit, numbers)
	said.append(sides[1])
	if not here:
		for side: String in [AcceptanceCpuGpuTimes.CPU, AcceptanceCpuGpuTimes.GPU]:  # Held against nothing.
			numbers[AcceptanceCpuGpuTimes.RESULT_KEY % side] = AcceptanceReport.RESULT_SKIPPED
		return [AcceptanceReport.RESULT_SKIPPED, "; ".join(said)]
	var drawn: Array = AcceptanceFrameBudgetCheck.judge(window.frames, hz, HOST_CHECK.budget_step(found), numbers)
	var result: String = drawn[0]
	if window.seat == CoopWatchWindow.JOINER:
		result = sides[0]
		said.append("its host in the same process, so the drawn frames are not judged: %s" % drawn[1])
	else:
		said.append(drawn[1])
	if window.ticks_per_second() < float(found["min_ticks_per_second"]):
		result = AcceptanceReport.RESULT_FAIL
		said.insert(0, "the game stepped %.1f ticks/s, below %.0f" % [window.ticks_per_second(),
			float(found["min_ticks_per_second"])])
	return [result, "; ".join(said)]
