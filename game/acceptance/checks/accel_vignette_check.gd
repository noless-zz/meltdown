extends RefCounted

## The `accel_vignette` check (#1607; CMF-1, CMF-6, ARC-3, DEV-6, decision
## record 0005), lane-c's file under `acceptance/checks/`. In
## `suites/m6/ship.json` it has its own step on preset 1, flying
## `m1_afterburner.replay`: thrust from rest, cruise, a boost, then a coast
## from boost speed that stops the ship.
##
##     {"id": "accel_vignette", "preset": 1,
##      "replay": "res://acceptance/replays/m1_afterburner.replay",
##      "checks": ["final_hash", "no_script_errors", "accel_vignette"], ...}
##
## It passes when the speed-change vignette (`AccelVignette`) closed in and
## opened again in the session the step flew, is open at the end, and never
## showed more than the slider's strongest. In this replay the coast follows
## the boost at once, so the two show as one closing: it closes as the boost
## starts, stays closed through the stop, and opens as the ship comes to
## rest. Thrust from rest alone (tick 130) is too gentle to close it. The
## step's screenshot is taken at its strongest; its
## `final_hash` is the afterburner step's, so the effect did not change the
## flight (CMF-6, ARC-3).

const CHECK: String = "accel_vignette"
## The boost and the stop, which follows it at once in the replay.
const MIN_CLOSINGS: int = 1


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	if not runner.flown():
		return [AcceptanceReport.RESULT_FAIL, "no replay was flown"]
	var comfort: ComfortWiring = runner.main.get("comfort") as ComfortWiring
	var wiring: VignetteWiring = runner.main.get("vignette") as VignetteWiring
	if comfort == null or wiring == null:
		return [AcceptanceReport.RESULT_FAIL, "the scene has no comfort or vignette wiring"]
	if not AccelVignette.allowed(comfort.preset):
		return [AcceptanceReport.RESULT_FAIL, "preset %d does not offer the speed-change vignette" % comfort.number]
	return judge_accel(wiring.accel, measurements)


## [result, message] for what `accel` noted in the session flown, adding the measurements.
static func judge_accel(accel: AccelVignette, measurements: Dictionary) -> Array:
	var reopened: Array[String] = []
	for closing: Vector2i in accel.closings:
		if closing.y >= 0:
			reopened.append("%d→%d" % [closing.x, closing.y])
	measurements["accel_closings"] = reopened.size()
	measurements["accel_peak"] = accel.peak
	measurements["accel_peak_tick"] = accel.peak_tick
	var summary: String = "closed and reopened %d times (ticks %s), strongest %.2f at tick %d" % [
		reopened.size(), ", ".join(reopened), accel.peak, accel.peak_tick]
	if accel.peak > accel.strongest + 0.0001:
		return [AcceptanceReport.RESULT_FAIL, "showed %.3f, above the slider's %.2f; %s" % [
			accel.peak, accel.strongest, summary]]
	if reopened.size() < MIN_CLOSINGS:
		return [AcceptanceReport.RESULT_FAIL, "needs %d; %s" % [MIN_CLOSINGS, summary]]
	if accel.shown >= AccelVignette.OPEN_FLOOR:
		return [AcceptanceReport.RESULT_FAIL, "still closed at %.3f at the end; %s" % [accel.shown, summary]]
	return [AcceptanceReport.RESULT_PASS, summary]
