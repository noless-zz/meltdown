extends RefCounted

## What fails the m5 `coop_watch_frames` step on the headset (#3199, PRF-1, PRF-2, PRF-9),
## from windows with known times.

const Check: GDScript = preload("res://acceptance/checks/coop_watch_frames_check.gd")
const HZ: float = 90.0
const LIMIT_MS: float = 1000.0 / 90.0 + 1.0
const SHIPPED: int = 2
const GOOD_MS: float = 11.1
const SLOW_MS: float = 14.0


## A window of 200 frames, `frame_ms` long, with `cpu` and `gpu` milliseconds each.
static func _window(seat: String, every: int, frame_ms: float = GOOD_MS, cpu: float = 6.0, gpu: float = 8.0) -> CoopWatchWindow:
	var window: CoopWatchWindow = CoopWatchWindow.new(seat, every)
	for frame: int in 200:
		window.frames.append(frame_ms / 1000.0)
		window.times.add(cpu, gpu)
	window.ticks = roundi(window.seconds() * 60.0)
	return window


## All six, each good but for `other`, which takes its own's place.
static func _judged(other: CoopWatchWindow = null, here: bool = true, measurements: Dictionary = {}) -> Array:
	var windows: Array[CoopWatchWindow] = []
	for seat: String in CoopWatchWindow.SEATS:
		for every: int in CoopWatchFrames.RATES:
			var same: bool = other != null and other.seat == seat and other.every == every
			windows.append(other if same else _window(seat, every))
	return Check.judge_windows(windows, SHIPPED, Check.settings(), here, HZ, LIMIT_MS, measurements)


func test_good_windows_pass_and_every_one_is_in_the_report() -> String:
	var measurements: Dictionary = {}
	var verdict: Array = _judged(null, true, measurements)
	if verdict[0] != AcceptanceReport.RESULT_PASS:
		return "good windows gave %s" % [verdict]
	return "" if measurements.size() == 7 and measurements["host_every_3"]["cpu_p95_ms"] == 6.0 else "reported %s" % measurements


func test_only_the_shipped_rate_fails_the_step() -> String:
	for every: int in CoopWatchFrames.RATES:
		for window: CoopWatchWindow in [_window(CoopWatchWindow.HOST, every, SLOW_MS),
				_window(CoopWatchWindow.JOINER, every, GOOD_MS, 6.0, SLOW_MS)] as Array[CoopWatchWindow]:
			var wanted: String = AcceptanceReport.RESULT_FAIL if every == SHIPPED else AcceptanceReport.RESULT_PASS
			var verdict: Array = _judged(window)
			if verdict[0] != wanted:
				return "a slow window (%s) gave %s" % [window.label(), verdict[0]]
	return ""


func test_a_joiner_is_judged_by_its_own_work_and_a_host_by_its_frames() -> String:
	var joiner: Array = _judged(_window(CoopWatchWindow.JOINER, SHIPPED, SLOW_MS))
	if joiner[0] != AcceptanceReport.RESULT_PASS or not str(joiner[1]).contains("p99 14.00"):
		return "a joiner's slow drawn frames gave %s" % [joiner]
	var cpu: Array = _judged(_window(CoopWatchWindow.JOINER, SHIPPED, GOOD_MS, SLOW_MS))
	if cpu[0] != AcceptanceReport.RESULT_FAIL:
		return "a joiner's slow CPU gave %s" % [cpu[0]]
	var unread: CoopWatchWindow = _window(CoopWatchWindow.JOINER, SHIPPED)
	unread.times.gpu_ms.clear()
	return "" if _judged(unread)[0] == AcceptanceReport.RESULT_SKIPPED else "a joiner without GPU times is judged"


func test_a_game_that_steps_too_slowly_fails() -> String:
	var window: CoopWatchWindow = _window(CoopWatchWindow.HOST, SHIPPED)
	window.ticks = roundi(window.seconds() * 50.0)
	var verdict: Array = _judged(window)
	return "" if verdict[0] == AcceptanceReport.RESULT_FAIL and str(verdict[1]).contains("below 54") else "50 ticks/s gave %s" % [verdict]


func test_nothing_is_judged_off_the_headset() -> String:
	var verdict: Array = _judged(_window(CoopWatchWindow.HOST, SHIPPED, SLOW_MS, 90.0, 90.0), false)
	return "" if verdict[0] == AcceptanceReport.RESULT_SKIPPED else "gave %s" % [verdict]


func test_bad_settings_are_refused_by_name() -> String:
	var path: String = "user://test_coop_watch_frames.json"
	var problem: String = ""
	for bad: Array in [["settle_seconds", null], ["measure_seconds", "long"], ["run_seed", -1], ["colour", 1],
			["judge_by_dropped_frames", 1]] as Array[Array]:
		var data: Dictionary = Check.settings().duplicate()
		data[bad[0]] = bad[1]
		var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
		file.store_string(JSON.stringify(data))
		file.close()
		if problem == "" and not str(Check.settings(path).get("error", "")).contains(bad[0]):
			problem = "%s = %s gave %s" % [bad[0], bad[1], Check.settings(path)]
	DirAccess.remove_absolute(path)
	return problem
