extends RefCounted

## The `steep_headlight` check (#1778, part 2 of #1717; CMB-5, CMF-1, CMF-6,
## ARC-3, DEV-6, decision record 0005), lane-c's file under
## `acceptance/checks/`. In `suites/m6/steep.json` it has its own step on
## preset 1, flying the same rise-then-sink replay in the shaft at the start of
## generated seed 57 as `steep_view`:
##
##     {"id": "steep_headlight", "seed": 57, "preset": 1,
##      "replay": "res://acceptance/replays/steep_rise_and_sink.replay",
##      "checks": ["final_hash", "no_script_errors", "steep_headlight"], ...}
##
## The check passes when the headlight's beam tilted above the nose while the
## ship rose and below it while it sank, never beyond the look's limit, and,
## after the last tick, the beam points where its tilt says. The step's
## screenshots are taken while rising; its `final_hash` is `steep_view`'s, so
## the beam changed nothing the ship flew (ARC-3).

const CHECK: String = "steep_headlight"
## Degrees the beam must have left the nose each way to count as following.
const MIN_TILT_DEG: float = 10.0


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	if not runner.flown():
		return [AcceptanceReport.RESULT_FAIL, "no replay was flown"]
	var main: Node = runner.main
	var comfort: ComfortWiring = main.get("comfort") as ComfortWiring
	if comfort == null or not HeadlightFollow.allowed(comfort.preset):
		return [AcceptanceReport.RESULT_FAIL, "the preset does not let the headlight follow the travel"]
	var lamp: Headlight = main.get_node_or_null("XRRig/" + Headlight.NODE_NAME) as Headlight
	if lamp == null:
		return [AcceptanceReport.RESULT_FAIL, "the rig has no headlight"]
	measurements["tilt_up_deg"] = snappedf(lamp.tilt_seen.y, 0.1)
	measurements["tilt_down_deg"] = snappedf(lamp.tilt_seen.x, 0.1)
	measurements["final_tilt_deg"] = snappedf(lamp.tilt_deg, 0.1)
	var problem: String = judge_lamp(lamp)
	if problem != "":
		return [AcceptanceReport.RESULT_FAIL, problem]
	return [AcceptanceReport.RESULT_PASS, "beam rose to %.1f and sank to %.1f degrees off the nose" % [
		lamp.tilt_seen.y, lamp.tilt_seen.x]]


## Why `lamp`'s flight does not show a beam that followed the climb within
## its limit, or "".
static func judge_lamp(lamp: Headlight) -> String:
	var limit: float = float(lamp.look()["follow_max_deg"])
	if lamp.tilt_seen.y < MIN_TILT_DEG or lamp.tilt_seen.x > -MIN_TILT_DEG:
		return "the beam tilted between %.1f and %.1f degrees; it must pass %.0f both ways" % [
			lamp.tilt_seen.x, lamp.tilt_seen.y, MIN_TILT_DEG]
	if lamp.tilt_seen.y > limit + 0.01 or lamp.tilt_seen.x < -limit - 0.01:
		return "the beam tilted between %.1f and %.1f degrees, past the %.0f limit" % [
			lamp.tilt_seen.x, lamp.tilt_seen.y, limit]
	var nose: Vector3 = Vector3.FORWARD
	var beam: Vector3 = lamp.transform.basis.orthonormalized() * Vector3.FORWARD
	var rig: Node = lamp.get_parent()
	var frame: Transform3D = rig.call("ship_frame") if rig != null and rig.has_method("ship_frame") else Transform3D.IDENTITY
	var off: float = rad_to_deg((frame.basis.orthonormalized().inverse() * beam).angle_to(nose))
	if absf(off - absf(lamp.tilt_deg)) > 0.5:
		return "the beam is %.1f degrees off the nose but its tilt is %.1f" % [off, lamp.tilt_deg]
	return ""
