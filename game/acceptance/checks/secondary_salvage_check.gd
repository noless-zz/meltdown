extends RefCounted

## The `secondary_salvage` check (#1646, SLV-1, CMB-1, ARC-2, DEV-6), lane-a's
## file under `acceptance/checks/`. It flies the step's replay again, tick by
## tick, from its own header, and passes when a secondary part that a robot
## dropped was pulled into the hold, slotted into an empty secondary slot with
## its weapon file's rounds, and then fired from that slot on the secondary
## trigger, while both primary slots kept what they had:
##
##     {"id": "secondary_salvage", "replay": "res://acceptance/replays/secondary_salvage.replay",
##      "checks": ["final_hash", "secondary_salvage"], "expected_hash": 123}

const CHECK: String = "secondary_salvage"


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func _judge(step: AcceptanceStep, _runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	return judge(Replay.load_file(step.replay_path), measurements)


## The verdict on `replay`, adding its measurements.
static func judge(replay: Replay, measurements: Dictionary) -> Array:
	var flown: Dictionary = fly(replay)
	if flown.has("error"):
		return [AcceptanceReport.RESULT_FAIL, flown["error"]]
	for key: String in ["dropped", "held", "slotted", "rounds", "rounds_wanted", "shots", "primaries_moved"]:
		measurements[key] = flown[key]
	if flown["dropped"] == "":
		return [AcceptanceReport.RESULT_FAIL, "no robot dropped a secondary"]
	if flown["held"] == "":
		return [AcceptanceReport.RESULT_FAIL, "the dropped %s never reached the hold" % flown["dropped"]]
	if flown["slotted"] < 0:
		return [AcceptanceReport.RESULT_FAIL, "the held %s was never slotted" % flown["held"]]
	if flown["rounds"] != flown["rounds_wanted"]:
		return [AcceptanceReport.RESULT_FAIL, "slotted with %d rounds, the file gives %d" % [flown["rounds"],
			flown["rounds_wanted"]]]
	if flown["primaries_moved"]:
		return [AcceptanceReport.RESULT_FAIL, "slotting the secondary changed a primary slot"]
	if flown["shots"] < 1:
		return [AcceptanceReport.RESULT_FAIL, "secondary slot %d never fired" % (flown["slotted"] + 1)]
	return [AcceptanceReport.RESULT_PASS, "%s dropped, held, slotted in secondary slot %d with %d rounds, %d shots" % [
		flown["held"], flown["slotted"] + 1, flown["rounds"], flown["shots"]]]


## Flies `replay` tick by tick. "dropped" is the first secondary a robot left,
## "held" the first secondary in the hold, "slotted" the secondary slot it went
## to (-1 for none), "rounds" that slot's rounds on the tick it was slotted,
## "shots" the shots that slot fired afterwards and "primaries_moved" whether
## the primary ids changed on the slotting tick. "error" is set when the replay
## cannot be flown.
static func fly(replay: Replay) -> Dictionary:
	if replay.error != "":
		return {"error": "the step's replay: %s" % replay.error}
	var frames: Array[Array] = replay.frames
	replay.frames = []
	var sim: Sim = replay.run()
	replay.frames = frames
	if sim == null:
		return {"error": "the step's replay: %s" % replay.run_error}
	var result: Dictionary = {"dropped": "", "held": "", "slotted": -1, "rounds": -1, "rounds_wanted": -1,
		"shots": 0, "primaries_moved": false}
	var seen: Dictionary = {}
	for frame: Array in frames:
		var inputs: Array[ShipInput] = []
		inputs.assign(frame)
		var primaries: Array[String] = sim.ships[0].primary_ids.duplicate()
		if not sim.step(inputs):
			return {"error": "the step's replay has a tick without one input per ship"}
		var ship: ShipState = sim.ships[0]
		for event: SimEvent in sim.last_events:
			if event.kind == SimEvent.Kind.SALVAGE_DROPPED and result["dropped"] == "":
				result["dropped"] = _secondary_floating(sim)
			if event.kind == SimEvent.Kind.PART_SLOTTED and event.ship == 0 and result["slotted"] < 0 \
					and int(event.magnitude) >= PartSlotting.SECONDARY_EVENT_OFFSET and result["held"] != "":
				var slot: int = int(event.magnitude) - PartSlotting.SECONDARY_EVENT_OFFSET
				result["slotted"] = slot
				var weapon: WeaponDef = ship.secondary_slots[slot]
				result["rounds_wanted"] = weapon.ammo_start if weapon.uses_ammo() else 0
				# Read before this tick's shot: a shot on the slotting tick spent one.
				result["rounds"] = ship.secondary.ammo[slot] + _shots_this_tick(sim, slot, seen, false)
				result["primaries_moved"] = ship.primary_ids != primaries
		if result["held"] == "" and not ship.hold.is_empty():
			var held: WeaponDef = sim.part(ship.hold[0])
			if held != null and held.is_secondary():
				result["held"] = ship.hold[0]
		if result["slotted"] >= 0:
			result["shots"] += _shots_this_tick(sim, result["slotted"], seen, true)
	return result


## The id of a secondary part a robot left floating in `sim`, or "".
static func _secondary_floating(sim: Sim) -> String:
	for item: SalvageItem in sim.salvage:
		var weapon: WeaponDef = sim.part(item.part_id)
		if item.ignored_ship < 0 and weapon != null and weapon.is_secondary():
			return item.part_id
	return ""


## New shots of ship 0's secondary slot `slot` among `sim`'s projectiles,
## remembered in `seen` when `mark`.
static func _shots_this_tick(sim: Sim, slot: int, seen: Dictionary, mark: bool) -> int:
	var count: int = 0
	for projectile: Projectile in sim.projectiles:
		if projectile.owner_index != 0 or projectile.secondary_slot != slot or seen.has(projectile):
			continue
		count += 1
		if mark:
			seen[projectile] = true
	return count
