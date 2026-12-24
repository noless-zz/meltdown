extends RefCounted

## The m5 hosting checks (#2311, PRF-9, MP-7, G5), a file of their own under
## `acceptance/checks/`. Each hosts four players inside the running game while
## the scene draws (`CoopHostFrames`), then judges two things:
##
## - the session: every bot client let in and flying, no desync, the host
##   stepping at least `min_ticks_per_second`, and upstream traffic under
##   MP-7's 128 kbps per client and 512 kbps for the host;
## - the frames, on the headset only: the drawn frames against PRF-1 to PRF-3
##   with the same judge as `frame_budget` (`AcceptanceFrameBudgetCheck.judge`).
##
## `coop_host` hosts on a perfect local link for a few minutes (the nightly m5
## step), with only the work a hosting headset has (`CoopHostGame`), and also
## reports where each frame's time went (`CoopHostParts`, #2703). `coop_soak`
## is gate G5's 30-minute soak at 150 ms and 2% loss (`NetLink`, #2286), with
## four full, predicting clients whose hashes are compared (`CoopBotHost`), run
## by hand in the manual `m5_soak` suite. Three of those clients' work is done
## on other headsets in a real game, so the soak reports its frame times but
## does not fail on them (#2960): PRF-9 is `coop_host`'s to judge. Their numbers are in `coop_host.json` beside
## this file. Off the headset a session that works reports "skipped", never
## "passed": frame times count only on the Quest (decision record 0005), and
## the run there has no settling and is shortened to `off_headset_seconds`.

const CHECK_HOST: String = "coop_host"
const CHECK_SOAK: String = "coop_soak"
const SETTINGS_PATH: String = "res://acceptance/checks/coop_host.json"
const CLIENT_LIMIT_KBPS: float = 128.0
const HOST_LIMIT_KBPS: float = 512.0
const KEYS: Array[String] = ["settle_seconds", "measure_seconds", "off_headset_seconds", "latency_msec", "loss",
	"link_seed", "min_ticks_per_second", "max_over_budget_share", "budget_slack_ms", "judge_by_dropped_frames"]


static func judges() -> Dictionary[String, Callable]:
	return {CHECK_HOST: _judge_host, CHECK_SOAK: _judge_soak}


static func frame_work() -> Dictionary[String, Callable]:
	return {CHECK_HOST: _start_host, CHECK_SOAK: _start_soak}


## The settings of `check` from `coop_host.json`, or {"error": ...}.
static func settings(check: String, path: String = SETTINGS_PATH) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY or typeof((parsed as Dictionary).get(check)) != TYPE_DICTIONARY:
		return {"error": "%s has no %s settings" % [path, check]}
	var found: Dictionary = parsed[check]
	for key: String in KEYS:
		if not found.has(key):
			return {"error": "%s: %s.%s is missing" % [path, check, key]}
	for key: String in found:
		if not KEYS.has(key):
			return {"error": "%s: %s.%s is not a setting" % [path, check, key]}
	return found


## Whether the frames count here: the headset, as for `frame_budget`.
static func on_headset(runner: AcceptanceRunner) -> bool:
	return runner != null and AcceptanceFrameBudgetCheck.measures_here(runner.xr_available(), runner.on_headset)


static func _start_host(step: AcceptanceStep, runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> void:
	_start(CHECK_HOST, step, runner, frames)


static func _start_soak(step: AcceptanceStep, runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> void:
	_start(CHECK_SOAK, step, runner, frames)


static func _start(check: String, _step: AcceptanceStep, runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> void:
	var found: Dictionary = settings(check)
	if found.has("error"):
		frames.results[check] = found["error"]
		return
	var here: bool = on_headset(runner)
	var settle: float = float(found["settle_seconds"]) if here else 0.0
	var seconds: float = float(found["measure_seconds"]) if here else float(found["off_headset_seconds"])
	var latency: int = int(found["latency_msec"])
	var loss: float = float(found["loss"])
	var link_seed: int = int(found["link_seed"])
	frames.results[check] = CoopHostFrames.start_split(frames, CoopHostGame.new(latency, loss, link_seed),
		runner.main if runner != null else null, settle, seconds) if check == CHECK_HOST \
		else CoopHostFrames.start(frames, CoopBotHost.new(latency, loss, link_seed), settle, seconds)


static func _judge_host(step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	return judge(CHECK_HOST, step, runner, measurements)


static func _judge_soak(step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	return judge(CHECK_SOAK, step, runner, measurements)


static func judge(check: String, step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	var frames: AcceptanceFrameHook = runner.frame_hook() if runner != null else null
	var result: Variant = frames.results.get(check) if frames != null else null
	if typeof(result) == TYPE_STRING:
		return [AcceptanceReport.RESULT_FAIL, result]
	var work: CoopHostFrames = result as CoopHostFrames
	if work == null:
		return [AcceptanceReport.RESULT_FAIL, "no session was hosted: the check's frame work did not run"]
	var session: Array = judge_session(work, settings(check), measurements)
	if work.parts != null and work.done:  # Also when the session failed: the parts may say why.
		session[1] = "%s; %s" % [session[1], work.parts.report_hosting(work.measured_ticks,
			limit_ms(runner, settings(check)), measurements)]
	if session[0] == AcceptanceReport.RESULT_FAIL or not on_headset(runner):
		var where: String = AcceptanceFrameBudgetCheck.not_measured_reason(runner.xr_available()) if runner != null else ""
		return session if session[0] == AcceptanceReport.RESULT_FAIL \
			else [AcceptanceReport.RESULT_FAIL if step.required else AcceptanceReport.RESULT_SKIPPED,
				"%s; frame times %s" % [session[1], where]]
	var rate: RefreshRate = runner.main.get("refresh_rate") as RefreshRate
	if rate == null:
		return [AcceptanceReport.RESULT_FAIL, "the scene has no refresh rate"]
	var drawn: Array = AcceptanceFrameBudgetCheck.judge(work.frames, rate.in_use_hz, budget_step(settings(check)),
		measurements)
	return with_frames(check, session, drawn)


## [result, message] of `check` on the headset, from a `session` that passed and
## the verdict on its `drawn` frames. The soak's frames are only reported.
static func with_frames(check: String, session: Array, drawn: Array) -> Array:
	if check == CHECK_SOAK:
		return [session[0], "%s; frame times not judged here, PRF-9 is %s's: %s" % [session[1], CHECK_HOST, drawn[1]]]
	return [drawn[0], "%s; %s" % [session[1], drawn[1]]]


## [result, message] for the hosted session alone, adding its numbers to `measurements`.
static func judge_session(work: CoopHostFrames, found: Dictionary, measurements: Dictionary) -> Array:
	if found.has("error"):
		return [AcceptanceReport.RESULT_FAIL, found["error"]]
	if work.error != "":
		return [AcceptanceReport.RESULT_FAIL, work.error]
	if not work.done:
		return [AcceptanceReport.RESULT_FAIL, "the session did not run its %.0f s" % work.measure_seconds]
	var session: CoopBotHost = work.session
	var per_second: float = work.measured_ticks / maxf(work.measured_seconds, 0.001)
	var host_kbps: float = NetMeter.kbps(work.host_bytes, work.measured_ticks)
	var client_kbps: float = 0.0
	for bytes: int in work.client_bytes:
		client_kbps = maxf(client_kbps, NetMeter.kbps(bytes, work.measured_ticks))
	measurements["players"] = session.players()
	measurements["host_tick"] = session.host.sim.tick
	measurements["slowest_client_tick"] = session.slowest_tick()
	measurements["ticks_per_second"] = snappedf(per_second, 0.01)
	measurements["host_upstream_kbps"] = snappedf(host_kbps, 0.1)
	measurements["max_client_upstream_kbps"] = snappedf(client_kbps, 0.1)
	measurements["latency_msec"] = found["latency_msec"]
	measurements["loss"] = found["loss"]
	measurements["lost_packets"] = session.lost_packets()
	measurements["fewest_hash_checks"] = session.fewest_hash_checks()
	var summary: String = "%d players, %.1f ticks/s over %.0f s, host %.1f kbps, client up to %.1f kbps" % [
		session.players(), per_second, work.measured_seconds, host_kbps, client_kbps]
	if not session.connected():
		return [AcceptanceReport.RESULT_FAIL, "only %d of %d bot clients were let in" % [session.players(),
			CoopBotHost.PLAYERS]]
	var desyncs: Array[String] = session.desyncs()
	if not desyncs.is_empty():
		return [AcceptanceReport.RESULT_FAIL, "desync: %s; %s" % [desyncs[0], summary]]
	# "No desync" means nothing unless every client compared state hashes.
	if session.fewest_hash_checks() == 0:
		return [AcceptanceReport.RESULT_FAIL, "a bot client made no state-hash check; %s" % summary]
	if per_second < float(found["min_ticks_per_second"]):
		return [AcceptanceReport.RESULT_FAIL, "the host stepped %.1f ticks/s, below %.0f; %s" % [per_second,
			float(found["min_ticks_per_second"]), summary]]
	if host_kbps > HOST_LIMIT_KBPS or client_kbps > CLIENT_LIMIT_KBPS:
		return [AcceptanceReport.RESULT_FAIL, "over MP-7 (%.0f kbps per client, %.0f for the host); %s" % [
			CLIENT_LIMIT_KBPS, HOST_LIMIT_KBPS, summary]]
	return [AcceptanceReport.RESULT_PASS, summary]


## The longest a frame may take at the rate in use, for the CPU and GPU report.
static func limit_ms(runner: AcceptanceRunner, found: Dictionary) -> float:
	var rate: RefreshRate = runner.main.get("refresh_rate") as RefreshRate if runner.main != null else null
	var hz: float = rate.in_use_hz if rate != null and rate.in_use_hz > 0.0 else AcceptanceFrameBudgetCheck.REQUIRED_HZ
	return 1000.0 / hz + float(found["budget_slack_ms"])


## A step holding the frame-budget numbers of `found`, for `AcceptanceFrameBudgetCheck.judge`.
static func budget_step(found: Dictionary) -> AcceptanceStep:
	var budget: AcceptanceStep = AcceptanceStep.new()
	budget.settle_seconds = float(found.get("settle_seconds", 0.0))
	budget.measure_seconds = float(found.get("measure_seconds", 0.0))
	budget.max_over_budget_share = float(found.get("max_over_budget_share", 0.0))
	budget.budget_slack_ms = float(found.get("budget_slack_ms", 0.0))
	budget.judge_by_dropped_frames = bool(found.get("judge_by_dropped_frames", false))
	return budget
