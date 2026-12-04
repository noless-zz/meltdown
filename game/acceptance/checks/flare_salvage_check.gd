extends RefCounted

## The `flare_salvage` check (#1729, CMB-5, LGT-1, SLV-1, ARC-4), lane-a's
## file under `acceptance/checks/`. It flies the step's replay again, tick by
## tick, from its own header, and passes when a destroyed robot left a flare
## (a part whose weapon file gives `light_seconds`) and that flare then reached
## ship 0's hold:
##
##     {"id": "flare_salvage", "replay": "res://acceptance/replays/flare_salvage.replay",
##      "checks": ["final_hash", "flare_salvage"], "expected_hash": 123}

const CHECK: String = "flare_salvage"


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func _judge(step: AcceptanceStep, _runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	return judge(Replay.load_file(step.replay_path), measurements)


## The verdict on `replay`, adding its measurements.
static func judge(replay: Replay, measurements: Dictionary) -> Array:
	var flown: Dictionary = fly(replay)
	if flown.has("error"):
		return [AcceptanceReport.RESULT_FAIL, flown["error"]]
	for key: String in ["dropped", "dropped_tick", "held", "held_tick"]:
		measurements[key] = flown[key]
	if flown["dropped"] == "":
		return [AcceptanceReport.RESULT_FAIL, "no destroyed robot dropped a flare"]
	if flown["held"] == "":
		return [AcceptanceReport.RESULT_FAIL, "the dropped %s never reached the hold" % flown["dropped"]]
	return [AcceptanceReport.RESULT_PASS, "%s dropped on tick %d, in the hold on tick %d" % [
		flown["held"], flown["dropped_tick"], flown["held_tick"]]]


## Flies `replay` tick by tick. "dropped" is the first flare a robot left and
## "dropped_tick" its tick; "held" is that flare once it is in ship 0's hold and
## "held_tick" the first tick it was. "error" is set when the replay cannot be flown.
static func fly(replay: Replay) -> Dictionary:
	if replay.error != "":
		return {"error": "the step's replay: %s" % replay.error}
	var frames: Array[Array] = replay.frames
	replay.frames = []
	var sim: Sim = replay.run()
	replay.frames = frames
	if sim == null:
		return {"error": "the step's replay: %s" % replay.run_error}
	var result: Dictionary = {"dropped": "", "dropped_tick": -1, "held": "", "held_tick": -1}
	for frame: Array in frames:
		var inputs: Array[ShipInput] = []
		inputs.assign(frame)
		if not sim.step(inputs):
			return {"error": "the step's replay has a tick without one input per ship"}
		for event: SimEvent in sim.last_events:
			if event.kind != SimEvent.Kind.SALVAGE_DROPPED or result["dropped"] != "":
				continue
			var item: SalvageItem = sim.salvage[int(event.magnitude)]
			if is_flare(sim, item.part_id):
				result["dropped"] = item.part_id
				result["dropped_tick"] = sim.tick
		var hold: Array[String] = sim.ships[0].hold
		if result["dropped"] != "" and result["held"] == "" and hold.has(result["dropped"]):
			result["held"] = result["dropped"]
			result["held_tick"] = sim.tick
	return result


## True when `part_id` names a flare in `sim`'s part catalogue.
static func is_flare(sim: Sim, part_id: String) -> bool:
	var weapon: WeaponDef = sim.part(part_id)
	return weapon != null and weapon.is_flare()
