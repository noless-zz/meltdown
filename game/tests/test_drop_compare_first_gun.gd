extends RefCounted

## The gun pop-up shows from the first gun of a run (#2547, SLV-1, CMB-1,
## LOT-4, DEV-7). The owner: "I have to pick up two or three guns to have in
## the hold until I stop picking up and I start seeing". With room in the hold
## the sim pulls a gun in from `pull_reach` beyond the hull, which lay past the
## old 8 m open distance, so the gun was taken before the pop-up could be read;
## once the hold was full nothing was pulled and the pop-up showed. Here a
## real sim with empty slots and an empty hold flies at one dropped primary.

const GUN: String = "needle_gun"
const FORWARD: Vector3i = Vector3i(0, 0, -1000)
const DROP_AT: Vector3 = Vector3(0.0, 0.0, -40.0)
## Sim ticks the pilot needs to read the pop-up: name, slot and a row or two.
const READ_TICKS: int = 90


## A fresh run's ship, slots and hold empty, facing a floating primary with
## no pickup delay, under the shipped salvage rules and catalogue.
static func _sim() -> Sim:
	var sim: Sim = Sim.new(3, 1)
	sim.set_parts(LocalSession.load_parts())
	sim.set_salvage_rules(SpawnLoader.load_salvage_rules())
	for slot: int in sim.ships[0].primary_slots.size():
		sim.ships[0].primary_slots[slot] = null
		sim.ships[0].primary_ids[slot] = ""
	sim.ships[0].hold.clear()
	sim.salvage.append(SalvageItem.new(GUN, DROP_AT))
	return sim


static func _step(sim: Sim, thrust: Vector3i) -> void:
	var inputs: Array[ShipInput] = [ShipInput.new(thrust, Vector3i.ZERO, false, false, false)]
	sim.step(inputs)


## Flies at the drop for `ticks`, feeding the pop-up every tick as the scene
## does. Returns [ticks open, tick taken or -1, distance when it opened].
static func _fly(sim: Sim, compare: DropCompare, ticks: int) -> Array:
	var open_ticks: int = 0
	var taken: int = -1
	var opened_at: float = -1.0
	for i: int in ticks:
		_step(sim, FORWARD if taken < 0 else Vector3i.ZERO)
		compare.update(sim.ships[0], SessionSnapshots.salvage(sim.salvage), sim.part, sim.tick, 1)
		if compare.is_open:
			open_ticks += 1
			if opened_at < 0.0:
				opened_at = DROP_AT.distance_to(sim.ships[0].position)
		if taken < 0 and sim.salvage.is_empty():
			taken = sim.tick
	return [open_ticks, taken, opened_at]


func test_the_open_distance_lies_past_where_the_pull_starts() -> String:
	var look: DropCompareLook = DropCompareLook.load_file()
	var rules: SalvageRules = SpawnLoader.load_salvage_rules()
	var radius: float = Sim.new(1, 1).ships[0].radius
	if look.numbers["open_distance_m"] <= radius + rules.pull_reach:
		return "the pop-up opens at %s m, but a ship with room pulls a part in from %s m" % [
			look.numbers["open_distance_m"], radius + rules.pull_reach]
	return ""


func test_the_first_gun_of_a_run_opens_the_pop_up_long_enough_to_read() -> String:
	var sim: Sim = _sim()
	var compare: DropCompare = DropCompare.new(DropCompareLook.load_file())
	var result: Array = _fly(sim, compare, 600)
	if int(result[1]) < 0:
		return "the ship never took the gun"
	if sim.ships[0].hold != ([GUN] as Array[String]):
		return "hold %s, wanted the gun" % [sim.ships[0].hold]
	if compare.openings.size() != 1 or compare.openings[0]["part_id"] != GUN or compare.openings[0]["slot"] != 0:
		return "openings %s, wanted one on the gun against the empty slot 1" % [compare.openings]
	if float(result[2]) > compare.look.numbers["open_distance_m"] + 0.5:
		return "opened with the ship %s m from where the gun dropped, past the open distance" % result[2]
	if int(result[0]) < READ_TICKS:
		return "open for %d ticks, wanted at least %d to read it" % [result[0], READ_TICKS]
	if compare.closings != (["taken"] as Array[String]):
		return "closings %s, wanted the take" % [compare.closings]
	if compare.is_open:
		return "still open %d ticks after the take" % (sim.tick - int(result[1]))
	return ""


func test_after_the_take_it_stays_up_unmarked_then_closes() -> String:
	var sim: Sim = _sim()
	var compare: DropCompare = DropCompare.new(DropCompareLook.load_file())
	var hold: int = compare.look.taken_hold_ticks()
	while sim.tick < 600 and not sim.salvage.is_empty():
		_step(sim, FORWARD)
		compare.update(sim.ships[0], SessionSnapshots.salvage(sim.salvage), sim.part, sim.tick, 1)
		if not sim.salvage.is_empty() and compare.is_open and not compare.marked:
			return "the floating gun is not marked at tick %d" % sim.tick
	var taken: int = sim.tick
	if not compare.is_open or compare.marked or compare.title != "Needle Gun":
		return "just after the take: open %s, marked %s, title %s" % [compare.is_open, compare.marked, compare.title]
	while sim.tick < taken + hold - 1:
		_step(sim, Vector3i.ZERO)
		compare.update(sim.ships[0], SessionSnapshots.salvage(sim.salvage), sim.part, sim.tick, 1)
		if not compare.is_open:
			return "closed %d ticks after the take, wanted %d" % [sim.tick - taken, hold]
	_step(sim, Vector3i.ZERO)
	compare.update(sim.ships[0], SessionSnapshots.salvage(sim.salvage), sim.part, sim.tick, 1)
	if compare.is_open or not compare.lines().is_empty():
		return "still open %d ticks after the take" % (sim.tick - taken)
	return ""


## A second gun coming into reach while the pop-up is held after a take
## opens on that gun at once.
func test_a_new_gun_replaces_the_held_pop_up() -> String:
	var compare: DropCompare = DropCompare.new(DropCompareLook.load_file())
	var sim: Sim = _sim()
	var ship: ShipState = sim.ships[0]
	compare.update(ship, [SalvageItem.new(GUN, Vector3(0, 0, -2))] as Array[SalvageItem], sim.part, 10, 1)
	compare.update(ship, [] as Array[SalvageItem], sim.part, 11, 1)
	if not compare.is_open or compare.marked:
		return "not held after the take"
	compare.update(ship, [SalvageItem.new("pulse_cannon", Vector3(0, 0, -5))] as Array[SalvageItem], sim.part, 12, 1)
	if compare.part_id != "pulse_cannon" or not compare.marked or compare.openings.size() != 2:
		return "the second gun shows %s, marked %s, openings %s" % [compare.part_id, compare.marked, compare.openings]
	return ""
