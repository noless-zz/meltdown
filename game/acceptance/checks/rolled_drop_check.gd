extends RefCounted

## The `rolled_drop` check (#1918, SLV-1, CMB-1, ARC-2, DEV-6), lane-a's file
## under `acceptance/checks/`. It flies the step's replay again, tick by tick,
## from its own header (which carries the rolls table), and passes when a
## primary a robot dropped carried a roll, went into the hold, was slotted
## into a primary slot with that roll, and that slot then fired shots with the
## rolled numbers: the slot's weapon is the catalogue weapon with the roll
## applied, its shots carry the rolled damage, speed and size, and the slot
## waits the rolled fire interval between them.
##
##     {"id": "rolled_drop", "replay": "res://acceptance/replays/rolled_drop.replay",
##      "checks": ["final_hash", "rolled_drop", "ship_alive"], "expected_hash": 123}

const CHECK: String = "rolled_drop"
## The weapon numbers a roll may change, compared between the slot and the roll.
const NUMBERS: Array[String] = ["fire_interval_ticks", "damage", "projectile_speed", "energy_cost", "shot_radius"]


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func _judge(step: AcceptanceStep, _runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	return judge(Replay.load_file(step.replay_path), measurements)


## The verdict on `replay`, adding its measurements.
static func judge(replay: Replay, measurements: Dictionary) -> Array:
	var flown: Dictionary = fly(replay)
	if flown.has("error"):
		return [AcceptanceReport.RESULT_FAIL, flown["error"]]
	for key: String in ["dropped", "tag", "held", "slotted", "rolled_numbers", "wrong", "shots"]:
		measurements[key] = flown[key]
	if flown["dropped"] == "":
		return [AcceptanceReport.RESULT_FAIL, "no robot dropped a rolled primary"]
	if flown["held"] == "":
		return [AcceptanceReport.RESULT_FAIL, "the rolled %s never reached the hold" % flown["dropped"]]
	if flown["slotted"] < 0:
		return [AcceptanceReport.RESULT_FAIL, "the rolled %s was never slotted with its roll" % flown["held"]]
	if flown["wrong"] != "":
		return [AcceptanceReport.RESULT_FAIL, flown["wrong"]]
	if flown["shots"] < 2:
		return [AcceptanceReport.RESULT_FAIL, "primary slot %d fired %d shots, wanted 2 to time the interval" % [
			flown["slotted"] + 1, flown["shots"]]]
	return [AcceptanceReport.RESULT_PASS, "'%s' %s dropped, held, slotted in primary slot %d, %d shots at %s" % [
		flown["tag"], flown["held"], flown["slotted"] + 1, flown["shots"], flown["rolled_numbers"]]]


## Flies `replay` tick by tick. "dropped" is the first rolled primary a robot
## left and "tag" its roll's tag, "held" the first rolled part in the hold,
## "slotted" the primary slot it went to with its roll (-1 for none),
## "rolled_numbers" that slot's numbers, "shots" the shots the slot fired
## afterwards and "wrong" the first number that differed from the roll, or "".
## "error" is set when the replay cannot be flown.
static func fly(replay: Replay) -> Dictionary:
	if replay.error != "":
		return {"error": "the step's replay: %s" % replay.error}
	if replay.primary_rolls == null:
		return {"error": "the step's replay has no rolls line"}
	var frames: Array[Array] = replay.frames
	replay.frames = []
	var sim: Sim = replay.run()
	replay.frames = frames
	if sim == null:
		return {"error": "the step's replay: %s" % replay.run_error}
	var result: Dictionary = {"dropped": "", "tag": "", "held": "", "slotted": -1, "rolled_numbers": {},
		"wrong": "", "shots": 0}
	var last_shot: int = -1
	for frame: Array in frames:
		var inputs: Array[ShipInput] = []
		inputs.assign(frame)
		if not sim.step(inputs):
			return {"error": "the step's replay has a tick without one input per ship"}
		var ship: ShipState = sim.ships[0]
		if result["dropped"] == "":
			for item: SalvageItem in sim.salvage:
				if item.roll != null:
					result["dropped"] = item.part_id
					result["tag"] = item.roll.tag
					break
		if result["held"] == "" and ship.weapons.held_roll() != null:
			result["held"] = ship.hold[0]
		for event: SimEvent in sim.last_events:
			if event.kind == SimEvent.Kind.PART_SLOTTED and event.ship == 0 and result["slotted"] < 0 \
					and int(event.magnitude) < PartSlotting.SECONDARY_EVENT_OFFSET and result["held"] != "" \
					and ship.weapons.primary_rolls[int(event.magnitude)] != null:
				result["slotted"] = int(event.magnitude)
				_compare(sim, result)
		if result["slotted"] < 0 or result["wrong"] != "":
			continue
		for shot: Projectile in sim.projectiles:
			if shot.owner_index != 0 or shot.slot != result["slotted"] or shot.secondary_slot >= 0 \
					or shot.ticks_left != ship.primary_slots[result["slotted"]].lifetime_ticks():
				continue
			_check_shot(sim, shot, last_shot, result)
			last_shot = sim.tick
	return result


## Sets "rolled_numbers" and, when the slotted weapon is not the catalogue
## weapon with its roll applied, "wrong".
static func _compare(sim: Sim, result: Dictionary) -> void:
	var slot: int = result["slotted"]
	var ship: ShipState = sim.ships[0]
	var wanted: WeaponDef = ship.weapons.primary_rolls[slot].apply(sim.part(ship.primary_ids[slot]))
	var numbers: Dictionary = {}
	for key: String in NUMBERS:
		numbers[key] = ship.primary_slots[slot].get(key)
		if ship.primary_slots[slot].get(key) != wanted.get(key) and result["wrong"] == "":
			result["wrong"] = "slot %d's %s is %s, the roll gives %s" % [slot + 1, key,
				ship.primary_slots[slot].get(key), wanted.get(key)]
	result["rolled_numbers"] = numbers


## Counts one new shot of the rolled slot, fired on this tick, and sets
## "wrong" if it or the interval since `last_shot` differs from the roll.
static func _check_shot(sim: Sim, shot: Projectile, last_shot: int, result: Dictionary) -> void:
	var numbers: Dictionary = result["rolled_numbers"]
	result["shots"] += 1
	if shot.damage != numbers["damage"] or shot.shot_radius != numbers["shot_radius"] \
			or not is_equal_approx(shot.velocity.length(), numbers["projectile_speed"]):
		result["wrong"] = "a shot flew with damage %s, size %s, speed %s; the roll gives %s" % [shot.damage,
			shot.shot_radius, shot.velocity.length(), numbers]
	elif last_shot >= 0 and sim.tick - last_shot < int(numbers["fire_interval_ticks"]):
		result["wrong"] = "shots %d ticks apart; the rolled interval is %d" % [sim.tick - last_shot,
			numbers["fire_interval_ticks"]]
