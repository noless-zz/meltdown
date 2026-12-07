extends RefCounted

## The `drop_compare` check (#1919, part of #1886, SLV-1, CMB-1, ARC-3, DEV-6,
## decision record 0005), lane-c's file under `acceptance/checks/`. In
## `suites/m6/ship.json` it follows lane-a's rolled-drop flight (#1918), in
## which the bot flies to a robot's rolled primary and takes it:
##
##     {"id": "drop_compare", "replay": "res://acceptance/replays/rolled_drop.replay",
##      "checks": ["final_hash", "no_script_errors", "drop_compare"], "screenshot_at_ticks": [...], ...}
##
## The scene's frames feed `CombatWiring.drop_compare`; the check reads what
## the pop-up opened with. It flies the step's replay again to each opening's
## tick and passes when the pop-up opened on the nearest primary drop with its
## name and its roll's tag, compared with the slot it would go to, and each
## row is that drop's rolled number against that slot's, and when it closed
## once the drop was taken. It reads after the flight and changes nothing, so
## the simulation never notices (the step's `final_hash`).

const CHECK: String = "drop_compare"


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func _judge(step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	if not runner.flown():
		return [AcceptanceReport.RESULT_FAIL, "no replay was flown"]
	var combat: CombatWiring = runner.main.get("combat") as CombatWiring
	if combat == null:
		return [AcceptanceReport.RESULT_FAIL, "the scene has no combat wiring"]
	var compare: DropCompare = combat.drop_compare
	var shown: PackedStringArray = []
	for opening: Dictionary in compare.openings:
		shown.append("tick %d: %s '%s' vs slot %d" % [opening["tick"], opening["title"], opening["tag"], opening["slot"] + 1])
	measurements["openings"] = "; ".join(shown)
	measurements["closings"] = ", ".join(PackedStringArray(compare.closings))
	return judge(Replay.load_file(step.replay_path), compare.openings, compare.closings, compare.look)


## [result, why] for the pop-up's `openings` and `closings` against `replay`
## flown again, in `look`'s numbers.
static func judge(replay: Replay, openings: Array[Dictionary], closings: Array[String], look: DropCompareLook) -> Array:
	var rolled: Array[Dictionary] = openings.filter(func(o: Dictionary) -> bool: return o["tag"] != "")
	if rolled.is_empty():
		return [AcceptanceReport.RESULT_FAIL, "the pop-up never opened on a rolled primary"]
	if not closings.has("taken"):
		return [AcceptanceReport.RESULT_FAIL, "the pop-up never closed on a taken drop: %s" % [closings]]
	var wanted: Array[Dictionary] = expected(replay, openings, look)
	if wanted.size() == 1 and wanted[0].has("error"):
		return [AcceptanceReport.RESULT_FAIL, wanted[0]["error"]]
	for index: int in openings.size():
		var opening: Dictionary = openings[index]
		var want: Dictionary = wanted[index]
		for key: String in ["part_id", "title", "tag", "slot"]:
			if opening[key] != want[key]:
				return [AcceptanceReport.RESULT_FAIL, "at tick %d the pop-up's %s is %s, the flight gives %s" % [
					opening["tick"], key, opening[key], want[key]]]
		if str(opening["rows"]) != str(want["rows"]):
			return [AcceptanceReport.RESULT_FAIL, "at tick %d the pop-up lists %s, the flight gives %s" % [
				opening["tick"], opening["rows"], want["rows"]]]
	return [AcceptanceReport.RESULT_PASS, "opened %d times, '%s' %s vs slot %d with %d rows; closed %s" % [
		openings.size(), rolled[0]["tag"], rolled[0]["title"], rolled[0]["slot"] + 1, rolled[0]["rows"].size(),
		", ".join(PackedStringArray(closings))]]


## What each opening should show, flown again from `replay`: at its tick, the
## nearest primary drop within the open distance, with its roll applied, and
## the slot `PartSlotting` would fill (else the same gun's, else slot 1).
## [{"error"}] when the replay cannot be flown or an opening finds no drop.
static func expected(replay: Replay, openings: Array[Dictionary], look: DropCompareLook) -> Array[Dictionary]:
	if replay.error != "":
		return [{"error": "the step's replay: %s" % replay.error}]
	var frames: Array[Array] = replay.frames
	replay.frames = []
	var sim: Sim = replay.run()
	replay.frames = frames
	if sim == null:
		return [{"error": "the step's replay: %s" % replay.run_error}]
	var out: Array[Dictionary] = []
	var frame_index: int = 0
	for opening: Dictionary in openings:
		while sim.tick < int(opening["tick"]) and frame_index < frames.size():
			var inputs: Array[ShipInput] = []
			inputs.assign(frames[frame_index])
			frame_index += 1
			sim.step(inputs)
		if sim.tick != int(opening["tick"]):
			return [{"error": "the replay never reached tick %d" % opening["tick"]}]
		var ship: ShipState = sim.ships[0]
		var nearest: SalvageItem = null
		for item: SalvageItem in sim.salvage:
			var weapon: WeaponDef = sim.part(item.part_id)
			if weapon != null and weapon.slot_kind == WeaponDef.SLOT_PRIMARY \
					and item.position.distance_to(ship.position) <= look.numbers["close_distance_m"] \
					and (nearest == null or item.position.distance_to(ship.position) < nearest.position.distance_to(ship.position)):
				nearest = item
		if nearest == null:
			return [{"error": "at tick %d no primary floats near the ship" % opening["tick"]}]
		var base: WeaponDef = sim.part(nearest.part_id)
		var drop: WeaponDef = nearest.roll.apply(base) if nearest.roll != null else base
		var slot: int = ship.primary_slots.find(null)
		if slot < 0:
			slot = maxi(ship.primary_ids.find(nearest.part_id), 0)
		out.append({"part_id": nearest.part_id, "title": drop.name if drop.name != "" else nearest.part_id.capitalize(),
			"tag": nearest.roll.tag if nearest.roll != null else "", "slot": slot,
			"rows": DropCompare.compare(drop, ship.primary_slots[slot], look)})
	return out
