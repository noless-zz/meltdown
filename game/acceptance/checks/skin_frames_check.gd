extends RefCounted

## The `skin_frames` check (#2788, PRF-1, PRF-2, PRF-6, SKN-2, SKN-3, DEV-8),
## lane-c's file under `acceptance/checks/`. In `suites/m6/skins.json` it goes
## on the one frame step that flies with a shipped skin pack on:
##
##     {"id": "stress_scene_skin_frames", "level": "stress", "skin": "<pack id>",
##      "replay": "res://acceptance/replays/stress_scene.replay",
##      "checks": ["final_hash", "stress_scene", "frame_budget", "skin_frames", "no_script_errors"], ...}
##
## The step's `skin` (`AcceptanceStepSkin`) puts the pack on as the step
## starts; `frame_budget` judges its frames by the same limits as the frame
## steps under `default`. This check says the frames were the pack's: it
## passes when the pack was on from the first frame a sampler counts to the
## end of the flight, and reports the pack's picture memory and how many live
## materials it dressed. An unknown or refused pack fails it with the pack's
## reason. The pack in use before comes back when the step ends, whatever
## happened (`AcceptanceChecks.end_step`).

const CHECK: String = "skin_frames"


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	return judge(runner.checks.step_skin if runner != null and runner.checks != null else null, measurements)


## [result, message] for the step's `held` pack, adding what it measured to `measurements`.
static func judge(held: AcceptanceStepSkin, measurements: Dictionary) -> Array:
	if held == null:
		return [AcceptanceReport.RESULT_FAIL, "the step names no skin pack to fly with"]
	measurements["skin"] = held.pack_id
	measurements["skin_before"] = held.before_id
	if held.problem != "":
		return [AcceptanceReport.RESULT_FAIL, held.problem]
	measurements["skin_on_first_frame"] = held.first_frame_id
	measurements["skin_picture_bytes"] = held.picture_bytes
	measurements["skin_dressed_materials"] = Skins.dressed_count()
	if held.first_frame_id != held.pack_id:
		return [AcceptanceReport.RESULT_FAIL, "%s was on at the first counted frame, not %s" % [
			held.first_frame_id if held.first_frame_id != "" else "no frame was counted", held.pack_id]]
	if Skins.active_id() != held.pack_id:
		return [AcceptanceReport.RESULT_FAIL, "%s was taken off during the step: %s is on" % [
			held.pack_id, Skins.active_id()]]
	return [AcceptanceReport.RESULT_PASS, "%s on from the first counted frame: %.1f MB of pictures, %d materials dressed" % [
		held.pack_id, held.picture_bytes / 1048576.0, Skins.dressed_count()]]
