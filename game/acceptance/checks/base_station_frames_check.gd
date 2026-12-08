extends RefCounted

## The `base_station_frames` check (#1537, PRF-1, CRW-2, CMF-8, DEV-6,
## decision record 0005), lane-b's file under `acceptance/checks/`. In
## `suites/m6/base.json`:
##
##     {"id": "base_station_frames", "run": 12345, "replay": "res://...craft_and_fit_idle.replay",
##      "profile": "res://acceptance/fittings/hub_boards_profile.json",
##      "checks": ["no_script_errors", "base_station_frames"]}
##
## Its frame work (`BaseStationFrames`) opens the home base, waits out the
## arrival fade, then opens, steps through and closes every station in turn,
## twice, timing every frame. In the first round it also builds one upgrade
## at the Workbench (#1568) and times that moment until the crafting moment has
## played out (`build`); a round with nothing to build fails.
##
## Everywhere it fails when the home base made a node, mesh, material or
## texture in those rounds (`HubCensus`): the stations' pictures are built
## once, as the base opens, and only shown, hidden and placed after; the
## craft's too (the tree's node states, the moment's plate, glows and icons).
##
## On the headset it also fails when more frames than `frames_over_allowed`
## took longer than the refresh rate's frame time plus `budget_slack_ms`
## (`acceptance/checks/base_station_frames.json`), and names the station and
## moment of the worst. It also fails there when the longest frame of the
## opening, from the hub opening until its arrival fade is clear (the
## stations' pictures are built over those frames, #1567), took longer than
## the frame time plus `opening_slack_ms`. The worst frame of each station and moment is in the
## measurements either way. Off the headset the times are reported and not
## judged: they are another machine's, and headless draws nothing. The build's
## frames go to the over-budget log as well (`log_build`, #1993).

const CHECK: String = "base_station_frames"
## The rate the budget is taken at where the scene reports none.
const FALLBACK_HZ: float = 72.0
const DECIMALS: float = 0.01


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func frame_work() -> Dictionary[String, Callable]:
	return {CHECK: _start}


static func _start(_step: AcceptanceStep, runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> void:
	frames.results[CHECK] = BaseStationFrames.start(runner.main, frames)


static func _judge(step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	var hook: AcceptanceFrameHook = runner.frame_hook() if runner != null else null
	var work: BaseStationFrames = hook.results.get(CHECK) as BaseStationFrames if hook != null else null
	if work == null:
		return [AcceptanceReport.RESULT_FAIL, "no station was opened: the check's frame work did not run"]
	if work.error != "":
		return [AcceptanceReport.RESULT_FAIL, work.error]
	if not work.done:
		return [AcceptanceReport.RESULT_FAIL, "the rounds of the stations did not finish"]
	var rate: RefreshRate = runner.main.get("refresh_rate") as RefreshRate
	var hz: float = rate.in_use_hz if rate != null and rate.in_use_hz > 0.0 else FALLBACK_HZ
	var here: bool = AcceptanceFrameBudgetCheck.measures_here(runner.xr_available(), runner.on_headset) and work.drawn
	measurements["stations"] = work.stations_used
	measurements["built"] = work.built
	if work.built == "":
		return [AcceptanceReport.RESULT_FAIL, "no upgrade could be built at the Workbench: the profile banks too little"]
	var verdict: Array = judge(work.frames, work.made, work.data, hz, here, measurements, work.opening)
	log_build(step, runner.main, work.frames, measurements)
	return verdict


## The build's frames on the over-budget log (#1953, #1993): each `build`
## frame over the budget gets its line in the run log, and A's frame, the
## first, is `build_frame_ms` in `measurements` whatever its time. Reported,
## never judged. Needs `judge`'s `budget_ms` in `measurements`.
static func log_build(step: AcceptanceStep, main: Node, frames: Array[Dictionary], measurements: Dictionary) -> void:
	var over: AcceptanceOverBudgetLog = AcceptanceOverBudgetLog.load_file()
	var at: float = 0.0
	for index: int in frames.size():
		var ms: float = float(frames[index]["seconds"]) * 1000.0
		if frames[index]["moment"] == BaseStationFrames.BUILD:
			if not measurements.has("build_frame_ms"):
				measurements["build_frame_ms"] = snappedf(ms, DECIMALS)
			over.add(index, at, ms, {}, AcceptanceOverBudgetLog.NOT_READ, AcceptanceOverBudgetLog.NOT_READ)
		at += float(frames[index]["seconds"])
	over.log_step(step, main, measurements)


## [result, message] for the timed `frames` (`BaseStationFrames.frames`) and
## what was `made` in the rounds, against `data` at `hz`; `on_headset` says
## whether the times count. `opening` holds the opening's frame times in
## seconds (`BaseStationFrames.opening`). Adds the numbers to `measurements`.
static func judge(frames: Array[Dictionary], made: Dictionary[String, int], data: Dictionary, hz: float,
		on_headset: bool, measurements: Dictionary, opening: Array[float] = []) -> Array:
	if frames.is_empty():
		return [AcceptanceReport.RESULT_FAIL, "no frame was timed"]
	var opening_ms: float = snappedf(opening.max() * 1000.0, DECIMALS) if not opening.is_empty() else 0.0
	var opening_budget_ms: float = 1000.0 / hz + float(data.get("opening_slack_ms", 0.0))
	measurements["opening_frames"] = opening.size()
	measurements["opening_worst_ms"] = opening_ms
	measurements["opening_budget_ms"] = snappedf(opening_budget_ms, DECIMALS)
	var budget_ms: float = 1000.0 / hz + float(data["budget_slack_ms"])
	var worst: Dictionary[String, float] = {}
	var worst_where: String = ""
	var over: int = 0
	for frame: Dictionary in frames:
		var where: String = "%s/%s" % [frame["station"], frame["moment"]]
		var ms: float = float(frame["seconds"]) * 1000.0
		worst[where] = maxf(worst.get(where, 0.0), snappedf(ms, DECIMALS))
		if worst_where == "" or worst[where] > worst[worst_where]:
			worst_where = where
		over += 1 if ms > budget_ms else 0
	measurements["made"] = made
	measurements["frames_timed"] = frames.size()
	measurements["worst_ms"] = worst
	measurements["budget_ms"] = snappedf(budget_ms, DECIMALS)
	measurements["frames_over_budget"] = over
	measurements["times_judged"] = on_headset
	var worst_line: String = "worst frame %.2f ms at %s; opening %d frames, longest %.2f ms" % [worst[worst_where],
		worst_where, opening.size(), opening_ms]
	if HubCensus.total(made) > 0:
		return [AcceptanceReport.RESULT_FAIL, "opening, stepping through, building at and closing the stations made %s after the base was built; %s"
			% [made, worst_line]]
	var kept: String = "nothing was made in %d timed frames of the stations" % frames.size()
	if not on_headset:
		return [AcceptanceReport.RESULT_PASS, "%s; %s, not judged here: frame times count only on the headset" % [kept, worst_line]]
	if opening_ms > opening_budget_ms:
		return [AcceptanceReport.RESULT_FAIL, "the opening's longest frame took %.2f ms, over %.2f ms at %d Hz; %s" %
			[opening_ms, opening_budget_ms, roundi(hz), worst_line]]
	if over > int(data["frames_over_allowed"]):
		return [AcceptanceReport.RESULT_FAIL, "%d frames over the %.2f ms budget at %d Hz (%d allowed); %s" %
			[over, budget_ms, roundi(hz), int(data["frames_over_allowed"]), worst_line]]
	return [AcceptanceReport.RESULT_PASS, "%s; every frame within %.2f ms at %d Hz, %s" % [kept, budget_ms, roundi(hz), worst_line]]
