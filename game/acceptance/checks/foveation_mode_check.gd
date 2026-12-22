extends RefCounted

## The `foveation_mode` check (#2792, from #2758; GFX-1, PRF-1, DEV-6), lane-b's
## file under `acceptance/checks/`. In `suites/foveation.json`:
##
##     {"id": "foveation_mode", "checks": ["xr_session", "foveation_mode"]}
##
## A foveation level is only drawn right when the headset viewport's VRS mode is
## `xr`; with any other the picture was one flat colour (#2758). The check reads
## both from the scene's `FoveationSwitch` once the session has begun and fails,
## naming the two values, when a level above 0 is in use without the mode. Level 0
## passes with any mode.
##
## `FoveationSwitch` refuses such a level and stays at 0, so a launch that asked
## for a level it did not get fails here too: without that, a row of the sweep
## would pass with foveation off and read as an answer for its level.
##
## Without a headset session there is nothing to read and the check is skipped,
## or fails when the step is `required`. List `xr_session` before it: that check
## is what the runner waits for.

const CHECK: String = "foveation_mode"
const WANTED_MODE: String = "xr"


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func _judge(step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	if not runner.xr_available() or not runner.xr_begun:
		return [AcceptanceReport.RESULT_FAIL if step.required else AcceptanceReport.RESULT_SKIPPED,
			"no headset session, so no foveation in use"]
	var foveation: FoveationSwitch = runner.main.get("foveation") as FoveationSwitch
	if foveation == null:
		return [AcceptanceReport.RESULT_FAIL, "the scene has no foveation switch"]
	return judge(foveation.in_use().x, foveation.vrs_name(), foveation.refused, measurements)


## [result, message] for the `level` in use, the viewport's VRS `mode` by name
## and why the level asked for was refused ("": it was not).
static func judge(level: int, mode: String, refused: String, measurements: Dictionary) -> Array:
	measurements["foveation_level"] = level
	measurements["vrs_mode"] = mode
	if refused != "":
		measurements["foveation_refused"] = refused
		return [AcceptanceReport.RESULT_FAIL, "level %d in use with VRS mode %s; refused %s" % [level, mode, refused]]
	if level > 0 and mode != WANTED_MODE:
		return [AcceptanceReport.RESULT_FAIL, "level %d in use with VRS mode %s, not %s: the headset's density map is not drawn with" % [
			level, mode, WANTED_MODE]]
	return [AcceptanceReport.RESULT_PASS, "level %d in use with VRS mode %s" % [level, mode]]
