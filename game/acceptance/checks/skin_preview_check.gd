extends RefCounted

## The `skin_preview` check (#1815, SKN-5, SKN-1, PLT-4, DEV-6, decision
## records 0005 and 0014), lane-a's file under `acceptance/checks/`. In
## `suites/m6/look.json` it has its own step:
##
##     {"id": "skin_preview", "replay": "res://acceptance/replays/frame_budget_flight.replay",
##      "checks": ["final_hash", "skin_preview", "no_script_errors"], "expected_hash": ...}
##
## Its frame work (`SkinPreviewShots`) opens the skin preview scene with
## `default` and saves one screenshot per view and lighting, one with T
## toggled to `default` and one of the pass / fail panel (#1816), then each view
## the test picture shows on with it on the walls and floors: the home base
## (#1954), the mine tunnel and room (#1955) and the rooms between flights (#2726). Every view must
## build; a display that draws nothing reports the check skipped, never
## passed. The preview is presentation only, so `final_hash` shows the flight
## is untouched.

const CHECK: String = "skin_preview"


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func frame_work() -> Dictionary[String, Callable]:
	return {CHECK: _start}


static func _start(step: AcceptanceStep, runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> void:
	frames.results[CHECK] = SkinPreviewShots.start(runner, step.id, frames)


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	var hook: AcceptanceFrameHook = runner.frame_hook() if runner != null else null
	var work: SkinPreviewShots = hook.results.get(CHECK) as SkinPreviewShots if hook != null else null
	if work == null:
		return [AcceptanceReport.RESULT_FAIL, "the preview was not opened: the check's frame work did not run"]
	return judge(work, measurements)


## [result, message] for the finished `work`; adds each screenshot to `measurements`.
static func judge(work: SkinPreviewShots, measurements: Dictionary) -> Array:
	if work.error != "":
		return [AcceptanceReport.RESULT_FAIL, work.error]
	if not work.done:
		return [AcceptanceReport.RESULT_FAIL, "the views were not all shown"]
	var shots: Dictionary = {}
	for each: Dictionary in work.shown:
		shots[each["shot"]] = each["screenshot"]
	measurements["screenshots"] = shots
	if work.shown.is_empty() or work.shown.size() != work.wanted.size():
		return [AcceptanceReport.RESULT_FAIL, "%d of %d shots taken" % [work.shown.size(), work.wanted.size()]]
	for each: Dictionary in work.shown:
		if str(each["problem"]) != "":
			return [AcceptanceReport.RESULT_FAIL, "%s: %s" % [each["shot"], each["problem"]]]
	if not work.drawn:
		return [AcceptanceReport.RESULT_SKIPPED, "%d shots built; headless display: nothing is drawn" % work.shown.size()]
	return [AcceptanceReport.RESULT_PASS, "%d shots of views, toggle, panel and the base test image drawn and saved" % work.shown.size()]
