extends RefCounted

## The `hands_no_shadow` check (#3153, GFX-4, PLT-5, DEV-6, decision record
## 0005), lane-b's file under `acceptance/checks/`. In `suites/m6/hands.json`:
##
##     {"id": "hands_no_shadow", "replay": "res://acceptance/replays/basic_flight.replay",
##      "checks": ["no_script_errors", "hands_no_shadow"]}
##
## After a flight in the mine nothing drawn under either controller casts a
## shadow: the generic shape, the labels, and on the headset the model the
## runtime sent meanwhile, which no unit test has. Fails with the first caster
## named, also when a controller has no drawn node at all or the headlight casts
## no shadows, for then the check would prove nothing. Whether a shadow is seen
## on the wall stays human-checked in the headset.

const CHECK: String = "hands_no_shadow"
const RIG_PATH: NodePath = ^"XRRig"
const HANDS: Array[String] = ["LeftHand", "RightHand"]


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	var main: Node = runner.main if runner != null else null
	var problem: String = judge_rig(main.get_node_or_null(RIG_PATH) if main != null else null, measurements)
	if problem != "":
		return [AcceptanceReport.RESULT_FAIL, problem]
	return [AcceptanceReport.RESULT_PASS, "none of %d drawn nodes under the controllers casts a shadow" %
		int(measurements["hand_nodes"])]


## Why the controllers of `rig` may throw a shadow, or "". Adds the number of
## drawn nodes under both hands to `measurements`.
static func judge_rig(rig: Node, measurements: Dictionary) -> String:
	var lamp: Light3D = rig.get_node_or_null(NodePath(Headlight.NODE_NAME)) as Light3D if rig != null else null
	if lamp == null or not lamp.shadow_enabled:
		return "the rig has no headlight that casts shadows"
	var total: int = 0
	for hand: String in HANDS:
		var root: Node = rig.get_node_or_null(NodePath(hand))
		var drawn: int = root.find_children("*", "GeometryInstance3D", true, false).size() if root != null else 0
		if drawn == 0:
			return "%s has nothing drawn" % hand
		total += drawn
		var found: Array[GeometryInstance3D] = HandLayer.casters(root)
		if not found.is_empty():
			return "%d nodes under %s cast a shadow, first %s" % [found.size(), hand, found[0].name]
	measurements["hand_nodes"] = total
	return ""
