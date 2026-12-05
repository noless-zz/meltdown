extends RefCounted

## The `control_label_poses` check (#1737, PLT-5, DEV-6, decision record
## 0005), lane-c's file under `acceptance/checks/`. In `suites/m6/hands.json`:
##
##     {"id": "controller_labels",
##      "checks": ["no_script_errors", "control_label_poses", "control_labels_clear"]}
##
## `control_labels_clear` measures the labels with the hands in two poses
## within one frame, so nothing is drawn in either. This check holds each pose
## for one drawn frame (`AcceptanceLabelPoses`) and saves a screenshot of it,
## `<step>_resting_grip.png` and `<step>_hands_close.png`, so a device run
## shows what the measured poses look like. Skipped, not passed, where nothing
## is drawn (the headless display) or a screenshot could not be saved; whether
## the labels read at a glance stays human-checked in the headset.

const CHECK: String = "control_label_poses"
const RIG_PATH: NodePath = ^"XRRig"


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func frame_work() -> Dictionary[String, Callable]:
	return {CHECK: _start}


static func _start(_step: AcceptanceStep, runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> void:
	var rig: Node = runner.main.get_node_or_null(RIG_PATH) if runner.main != null else null
	frames.results[CHECK] = AcceptanceLabelPoses.start(rig, frames, runner.screenshots)


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	var hook: AcceptanceFrameHook = runner.frame_hook() if runner != null else null
	var work: AcceptanceLabelPoses = hook.results.get(CHECK) as AcceptanceLabelPoses if hook != null else null
	if work == null:
		return [AcceptanceReport.RESULT_FAIL, "no pose was held: the check's frame work did not run"]
	return judge(work, measurements)


## [result, message] for the finished `work`; adds each pose's screenshot to `measurements`.
static func judge(work: AcceptanceLabelPoses, measurements: Dictionary) -> Array:
	if work.skipped != "":
		return [AcceptanceReport.RESULT_SKIPPED, work.skipped]
	if not work.done or work.held.size() != AcceptanceLabelPoses.POSES.size():
		return [AcceptanceReport.RESULT_FAIL, "the hands were held in %d of %d poses" %
			[work.held.size(), AcceptanceLabelPoses.POSES.size()]]
	for each: Dictionary in work.held:
		if str(each.get("hidden", "")) != "":
			return [AcceptanceReport.RESULT_FAIL, "%s: %s" % [each["pose"], each["hidden"]]]
	var shots: Dictionary = {}
	var missing: PackedStringArray = PackedStringArray()
	for each: Dictionary in work.held:
		var entry: Dictionary = each["screenshot"]
		shots[entry["name"]] = entry.get("path", "skipped: %s" % entry.get("skipped", ""))
		if not entry.has("path"):
			missing.append("%s: %s" % [each["pose"], entry.get("skipped", "")])
	measurements["pose_screenshots"] = shots
	if not missing.is_empty():
		return [AcceptanceReport.RESULT_SKIPPED, "poses held, no screenshot (%s)" % "; ".join(missing)]
	return [AcceptanceReport.RESULT_PASS, "resting grip and hands close each held for a drawn frame and saved"]
