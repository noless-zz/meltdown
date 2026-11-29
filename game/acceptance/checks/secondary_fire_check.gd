extends RefCounted

## The `secondary_fire` and `secondary_empty` checks (#1553, CMB-1, ARC-2,
## DEV-6), lane-a's file under `acceptance/checks/`. Each flies the step's
## replay again, tick by tick, from its own header, and reads what the
## secondaries did:
##
##     {"id": "secondary_fire", "replay": "res://acceptance/replays/secondary_fire.replay",
##      "checks": ["final_hash", "secondary_fire"], "expected_hash": 123}
##
## `secondary_fire` passes when a robot is destroyed and the primary trigger is
## never pressed, so secondary shots alone did it; it reports the secondary
## shots, robot hits and robots destroyed. `secondary_empty` passes when every
## filled secondary slot with ammunition ran down to zero, no shot left a slot
## with none, and a press with an empty slot raised SECONDARY_EMPTY.

const CHECK_FIRE: String = "secondary_fire"
const CHECK_EMPTY: String = "secondary_empty"


static func judges() -> Dictionary[String, Callable]:
	return {CHECK_FIRE: _judge_fire, CHECK_EMPTY: _judge_empty}


static func _judge_fire(step: AcceptanceStep, _runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	return judge_fire(Replay.load_file(step.replay_path), measurements)


static func _judge_empty(step: AcceptanceStep, _runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	return judge_empty(Replay.load_file(step.replay_path), measurements)


## The `secondary_fire` verdict on `replay`, adding its measurements.
static func judge_fire(replay: Replay, measurements: Dictionary) -> Array:
	var flown: Dictionary = fly(replay)
	if flown.has("error"):
		return [AcceptanceReport.RESULT_FAIL, flown["error"]]
	for key: String in ["secondary_shots", "robot_hits", "robots_destroyed", "primary_presses"]:
		measurements[key] = flown[key]
	if flown["primary_presses"] > 0:
		return [AcceptanceReport.RESULT_FAIL, "the primary trigger was held on %d ticks" % flown["primary_presses"]]
	if flown["robots_destroyed"] < 1:
		return [AcceptanceReport.RESULT_FAIL, "%d secondary shots, %d hits, no robot destroyed" % [
			flown["secondary_shots"], flown["robot_hits"]]]
	return [AcceptanceReport.RESULT_PASS, "%d secondary shots, %d hits, %d robots destroyed" % [
		flown["secondary_shots"], flown["robot_hits"], flown["robots_destroyed"]]]


## The `secondary_empty` verdict on `replay`, adding its measurements.
static func judge_empty(replay: Replay, measurements: Dictionary) -> Array:
	var flown: Dictionary = fly(replay)
	if flown.has("error"):
		return [AcceptanceReport.RESULT_FAIL, flown["error"]]
	for key: String in ["shots_by_slot", "ammo_left", "shots_while_empty", "dry_events"]:
		measurements[key] = flown[key]
	if not flown["has_ammo_slot"]:
		return [AcceptanceReport.RESULT_FAIL, "no secondary slot holds a weapon with ammunition"]
	var left: Array = flown["ammo_left"]
	for slot: int in left.size():
		if left[slot] > 0:
			return [AcceptanceReport.RESULT_FAIL, "secondary slot %d ended with %d rounds" % [slot + 1, left[slot]]]
	if flown["shots_while_empty"] > 0:
		return [AcceptanceReport.RESULT_FAIL, "%d shots left an empty slot" % flown["shots_while_empty"]]
	if flown["dry_events"] < 1:
		return [AcceptanceReport.RESULT_FAIL, "no SECONDARY_EMPTY event after the rounds ran out"]
	return [AcceptanceReport.RESULT_PASS, "shots %s, then %d dry presses" % [flown["shots_by_slot"],
		flown["dry_events"]]]


## Flies `replay` tick by tick and counts: secondary shots (by slot), robot
## hits and kills, ticks the primary trigger was held, shots fired from a slot
## that had no rounds before the tick, SECONDARY_EMPTY events, and the rounds
## left at the end (-1 for a slot without an ammunition weapon). "error" is set
## when the replay cannot be flown.
static func fly(replay: Replay) -> Dictionary:
	if replay.error != "":
		return {"error": "the step's replay: %s" % replay.error}
	var frames: Array[Array] = replay.frames
	replay.frames = []
	var sim: Sim = replay.run()
	replay.frames = frames
	if sim == null:
		return {"error": "the step's replay: %s" % replay.run_error}
	var result: Dictionary = {"secondary_shots": 0, "robot_hits": 0, "robots_destroyed": 0,
		"primary_presses": 0, "shots_by_slot": [0, 0], "shots_while_empty": 0, "dry_events": 0}
	var seen: Dictionary = {}
	for frame: Array in frames:
		var inputs: Array[ShipInput] = []
		inputs.assign(frame)
		if inputs[0].fire_primary:
			result["primary_presses"] += 1
		var before: Array[int] = sim.ships[0].secondary.ammo.duplicate()
		if not sim.step(inputs):
			return {"error": "the step's replay has a tick without one input per ship"}
		for projectile: Projectile in sim.projectiles:
			if projectile.secondary_slot < 0 or seen.has(projectile) or projectile.owner_index != 0:
				continue
			seen[projectile] = true
			result["secondary_shots"] += 1
			result["shots_by_slot"][projectile.secondary_slot] += 1
			var weapon: WeaponDef = sim.ships[0].secondary_slots[projectile.secondary_slot]
			if weapon != null and weapon.uses_ammo() and before[projectile.secondary_slot] <= 0:
				result["shots_while_empty"] += 1
		for event: SimEvent in sim.last_events:
			match event.kind:
				SimEvent.Kind.ROBOT_HIT:
					result["robot_hits"] += 1
				SimEvent.Kind.ROBOT_DESTROYED:
					result["robots_destroyed"] += 1
				SimEvent.Kind.SECONDARY_EMPTY:
					result["dry_events"] += 1
	var left: Array[int] = []
	var has_ammo_slot: bool = false
	for slot: int in sim.ships[0].secondary_slots.size():
		var weapon: WeaponDef = sim.ships[0].secondary_slots[slot]
		var uses: bool = weapon != null and weapon.uses_ammo()
		has_ammo_slot = has_ammo_slot or uses
		left.append(sim.ships[0].secondary.ammo[slot] if uses else -1)
	result["ammo_left"] = left
	result["has_ammo_slot"] = has_ammo_slot
	return result
