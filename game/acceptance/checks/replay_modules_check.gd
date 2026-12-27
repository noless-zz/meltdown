extends RefCounted

## The `replay_modules` check (#3103, CRF-5, CMB-7, ARC-2, DEV-6, decision record
## 0005), lane-a's file under `acceptance/checks/`. On a run step whose fitting
## has a utility module:
##
##     {"id": "aim_assist_fitted", "run": 12345, "replay": "res://...",
##      "fitting": "res://...", "checks": ["final_hash", "replay_modules"], ...}
##
## The flight's own recording, read back from its text, must start a ship with
## the modules the flown ship has. Only the start is rebuilt: flying two minutes
## again in one frame would stop the headset, and the step's unit test does it.

const CHECK: String = "replay_modules"


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	if not runner.flown():
		return [AcceptanceReport.RESULT_FAIL, "no replay was flown"]
	return judge(runner.main.get("session") as LocalSession, measurements)


## [result, why] for the flight `session` recorded.
static func judge(session: LocalSession, measurements: Dictionary) -> Array:
	var flown: Array[String] = session.sim.ships[0].utility_slots.filter(_is_filled)
	measurements["modules"] = ", ".join(flown)
	if flown.is_empty():
		return [AcceptanceReport.RESULT_FAIL, "the flown ship has no utility module"]
	var again: Replay = AcceptanceCoopHost.header_of(session.replay)
	var sim: Sim = again.run() if again.error == "" else null
	if sim == null:
		return [AcceptanceReport.RESULT_FAIL, "the recording could not start: %s%s" % [again.error, again.run_error]]
	var recorded: Array[String] = sim.ships[0].utility_slots.filter(_is_filled)
	if recorded != flown:
		return [AcceptanceReport.RESULT_FAIL, "the ship flew with %s, its recording starts with %s" % [flown, recorded]]
	return [AcceptanceReport.RESULT_PASS, "the recording starts with %s" % ", ".join(flown)]


static func _is_filled(id: String) -> bool:
	return id != ""
