extends RefCounted

## The `station_signs` check (#1713, playtest, CRW-2, GFX-2, DEV-7, decision
## record 0005), lane-b's file under `acceptance/checks/`. In
## `suites/m6/base.json`:
##
##     {"id": "station_signs", "run": 12345, "replay": "res://...craft_and_fit_idle.replay",
##      "profile": "res://acceptance/fittings/hub_boards_profile.json",
##      "checks": ["no_script_errors", "station_signs"]}
##
## Its frame work (`BaseStationSigns`) opens every station in turn. With each
## one open, no other station's name sign may draw over it, its own sign must
## be hidden (its panel names it), and every line of its item card must keep
## to the card box. One screenshot per open station is saved, its neighbours'
## signs in view (skipped on a headless display). Whether stray letters are
## gone stays a headset check.

const CHECK: String = "station_signs"


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func frame_work() -> Dictionary[String, Callable]:
	return {CHECK: _start}


static func _start(step: AcceptanceStep, runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> void:
	frames.results[CHECK] = BaseStationSigns.start(runner, step.id, frames)


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	var hook: AcceptanceFrameHook = runner.frame_hook() if runner != null else null
	var work: BaseStationSigns = hook.results.get(CHECK) as BaseStationSigns if hook != null else null
	if work == null:
		return [AcceptanceReport.RESULT_FAIL, "no station was opened: the check's frame work did not run"]
	return judge(work, measurements)


## [result, message] for the finished `work`; adds each station's screenshot to `measurements`.
static func judge(work: BaseStationSigns, measurements: Dictionary) -> Array:
	if work.error != "":
		return [AcceptanceReport.RESULT_FAIL, work.error]
	if not work.done:
		return [AcceptanceReport.RESULT_FAIL, "the stations were not all opened"]
	var shots: Dictionary = {}
	for each: Dictionary in work.looked:
		shots[each["id"]] = each["screenshot"]
	measurements["screenshots"] = shots
	for each: Dictionary in work.looked:
		if str(each["problem"]) != "":
			return [AcceptanceReport.RESULT_FAIL, str(each["problem"])]
	if work.looked.is_empty():
		return [AcceptanceReport.RESULT_FAIL, "no station was looked at"]
	return [AcceptanceReport.RESULT_PASS, "%d stations opened: no other sign over the open one, each named once, every card line in its box"
		% work.looked.size()]
