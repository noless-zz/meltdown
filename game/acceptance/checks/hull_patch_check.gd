extends RefCounted

## The `hull_patch` check (#1601, CMB-2, SLV-1, ARC-2), lane-a's file under
## `acceptance/checks/`. It flies the step's replay again, tick by tick, from
## its own header, and passes when the ship, already damaged, takes a repair
## heap a destroyed robot dropped and its hull rises by the replay's repair
## amount, capped at the ship's maximum:
##
##     {"id": "hull_patch", "replay": "res://acceptance/replays/hull_patch.replay",
##      "checks": ["final_hash", "hull_patch"], "expected_hash": 123}

const CHECK: String = "hull_patch"


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func _judge(step: AcceptanceStep, _runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	return judge(Replay.load_file(step.replay_path), measurements)


## The verdict on `replay`, adding its measurements.
static func judge(replay: Replay, measurements: Dictionary) -> Array:
	var flown: Dictionary = fly(replay)
	if flown.has("error"):
		return [AcceptanceReport.RESULT_FAIL, flown["error"]]
	for key: String in ["patch", "repair", "hull_before", "hull_after", "max_hull"]:
		measurements[key] = flown[key]
	if flown["patch"] == "":
		return [AcceptanceReport.RESULT_FAIL, "the ship never took a repair heap"]
	if flown["hull_before"] >= flown["max_hull"]:
		return [AcceptanceReport.RESULT_FAIL, "the ship took the %s at full hull, so nothing was shown" % flown["patch"]]
	var wanted: float = minf(flown["hull_before"] + flown["repair"], flown["max_hull"])
	if not is_equal_approx(flown["hull_after"], wanted):
		return [AcceptanceReport.RESULT_FAIL, "hull went from %.2f to %.2f taking the %s, want %.2f" % [
			flown["hull_before"], flown["hull_after"], flown["patch"], wanted]]
	return [AcceptanceReport.RESULT_PASS, "%s taken: hull %.2f to %.2f of %.2f" % [flown["patch"],
		flown["hull_before"], flown["hull_after"], flown["max_hull"]]]


## Flies `replay` tick by tick. "patch" is the first repair kind ship 0 took
## ("" for none), "repair" its hull points per item, and "hull_before" and
## "hull_after" ship 0's hull on the tick before and the tick it was taken.
## Nothing else in the tick changes the hull, since the step flies clear of the
## walls and the robot is unarmed. "error" is set when the replay cannot be flown.
static func fly(replay: Replay) -> Dictionary:
	if replay.error != "":
		return {"error": "the step's replay: %s" % replay.error}
	if replay.component_rules == null or replay.component_rules.repairs.is_empty():
		return {"error": "the step's replay has no repair kinds"}
	var frames: Array[Array] = replay.frames
	replay.frames = []
	var sim: Sim = replay.run()
	replay.frames = frames
	if sim == null:
		return {"error": "the step's replay: %s" % replay.run_error}
	var result: Dictionary = {"patch": "", "repair": 0.0, "hull_before": 0.0, "hull_after": 0.0,
		"max_hull": sim.ships[0].max_hull}
	for frame: Array in frames:
		var inputs: Array[ShipInput] = []
		inputs.assign(frame)
		var before: float = sim.ships[0].hull
		if not sim.step(inputs):
			return {"error": "the step's replay has a tick without one input per ship"}
		if result["patch"] != "":
			continue
		for event: SimEvent in sim.last_events:
			if event.kind == SimEvent.Kind.COMPONENT_COLLECTED and event.ship == 0 \
					and sim.component_rules.repairs.has(event.component):
				result["patch"] = event.component
				result["repair"] = sim.component_rules.repairs[event.component] * event.magnitude
				result["hull_before"] = before
				result["hull_after"] = sim.ships[0].hull
				break
	return result
