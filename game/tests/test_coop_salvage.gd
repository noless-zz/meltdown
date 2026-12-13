extends RefCounted

## Co-op salvage comes from one pool (COOP-2, #2299). Components any ship takes
## add to the one `Sim.collected` every player's sim shows and banks; floating
## parts sit in the one `Sim.salvage` any ship can take, a part one ship drops
## included. What a ship has taken into its hold stays its own, because each
## player flies their own fitted ship (decision record 0016).

const RULES: String = "{\"pickup_reach\": 2.5}"
const LEFT: Vector3 = Vector3(-20.0, 0.0, 0.0)
const RIGHT: Vector3 = Vector3(20.0, 0.0, 0.0)


static func _sim(ships: int) -> Sim:
	var sim: Sim = Sim.new(7, ships)
	sim.set_component_rules(ComponentPickup.parse_json(RULES))
	return sim


static func _step(sim: Sim) -> void:
	var inputs: Array[ShipInput] = []
	for i: int in sim.ships.size():
		inputs.append(ShipInput.new())
	sim.step(inputs)


static func _events(sim: Sim, kind: SimEvent.Kind) -> Array[SimEvent]:
	var found: Array[SimEvent] = []
	for event: SimEvent in sim.last_events:
		if event.kind == kind:
			found.append(event)
	return found


func test_either_ship_adds_to_the_one_pool() -> String:
	var sim: Sim = _sim(2)
	sim.set_start_pose(0, LEFT, Basis.IDENTITY)
	sim.set_start_pose(1, RIGHT, Basis.IDENTITY)
	sim.components.append(ComponentItem.new("scrap_alloy", 2, LEFT))
	sim.components.append(ComponentItem.new("scrap_alloy", 3, RIGHT))
	sim.components.append(ComponentItem.new("cell_salts", 1, RIGHT))
	# A part ship 0 swapped out: it cannot take it back yet, ship 1 can.
	var dropped: SalvageItem = SalvageItem.new("pulse_cannon", RIGHT)
	dropped.ignored_ship = 0
	sim.salvage.append(dropped)
	_step(sim)
	if sim.collected != {"scrap_alloy": 5, "cell_salts": 1}:
		return "pool is %s, expected scrap_alloy 5 and cell_salts 1 from both ships" % [sim.collected]
	var by: Array[int] = []
	for event: SimEvent in _events(sim, SimEvent.Kind.COMPONENT_COLLECTED):
		by.append(event.ship)
	by.sort()
	if by != [0, 1, 1]:
		return "component events by ships %s, expected [0, 1, 1]" % [by]
	if not sim.components.is_empty():
		return "heaps still floating: %d" % sim.components.size()
	if not sim.salvage.is_empty() or sim.ships[1].hold != ["pulse_cannon"]:
		return "ship 1 did not take the part ship 0 dropped: hold %s" % [sim.ships[1].hold]
	return ""


func test_a_pickup_both_ships_touch_is_taken_once_by_the_lower_index() -> String:
	var sim: Sim = _sim(2)
	sim.set_start_pose(0, Vector3(-3.2, 0.0, 0.0), Basis.IDENTITY)
	sim.set_start_pose(1, Vector3(3.2, 0.0, 0.0), Basis.IDENTITY)
	sim.ships[0].velocity = Vector3(60.0, 0.0, 0.0)
	sim.ships[1].velocity = Vector3(-60.0, 0.0, 0.0)
	sim.components.append(ComponentItem.new("scrap_alloy", 4, Vector3.ZERO))
	sim.salvage.append(SalvageItem.new("pulse_cannon", Vector3.ZERO))
	_step(sim)
	var reach: float = sim.ships[1].radius + sim.component_rules.pickup_reach
	if sim.ships[1].position.length() > reach:
		return "test is wrong: ship 1 did not reach the heap on the first tick"
	if sim.collected != {"scrap_alloy": 4}:
		return "pool is %s, expected the heap of 4 counted once" % [sim.collected]
	var taken: Array[SimEvent] = _events(sim, SimEvent.Kind.COMPONENT_COLLECTED)
	if taken.size() != 1 or taken[0].ship != 0:
		return "component events %s, expected one for ship 0" % [taken]
	var parts: Array[SimEvent] = _events(sim, SimEvent.Kind.SALVAGE_COLLECTED)
	if parts.size() != 1 or parts[0].ship != 0 or not sim.ships[1].hold.is_empty():
		return "salvage events %s, holds %s and %s, expected ship 0 alone" \
				% [parts, sim.ships[0].hold, sim.ships[1].hold]
	# The same tick again from a fresh sim gives the same winner (ARC-2).
	var again: Sim = _sim(2)
	again.set_start_pose(0, Vector3(-3.2, 0.0, 0.0), Basis.IDENTITY)
	again.set_start_pose(1, Vector3(3.2, 0.0, 0.0), Basis.IDENTITY)
	again.ships[0].velocity = Vector3(60.0, 0.0, 0.0)
	again.ships[1].velocity = Vector3(-60.0, 0.0, 0.0)
	again.components.append(ComponentItem.new("scrap_alloy", 4, Vector3.ZERO))
	again.salvage.append(SalvageItem.new("pulse_cannon", Vector3.ZERO))
	_step(again)
	if again.state_hash() != sim.state_hash():
		return "the same tie gave a different state"
	return ""


func test_a_single_ship_run_banks_as_before() -> String:
	var solo: Sim = _sim(1)
	solo.set_start_pose(0, LEFT, Basis.IDENTITY)
	var pair: Sim = _sim(2)
	pair.set_start_pose(0, LEFT, Basis.IDENTITY)
	pair.set_start_pose(1, RIGHT * 10.0, Basis.IDENTITY)
	for sim: Sim in [solo, pair]:
		sim.components.append(ComponentItem.new("scrap_alloy", 2, LEFT))
		sim.components.append(ComponentItem.new("core_glass", 1, LEFT + Vector3(1.0, 0.0, 0.0)))
		_step(sim)
	if solo.collected != {"scrap_alloy": 2, "core_glass": 1}:
		return "one ship collected %s, expected scrap_alloy 2 and core_glass 1" % [solo.collected]
	if pair.collected != solo.collected:
		return "a second ship far away changed the pool: %s against %s" % [pair.collected, solo.collected]
	var profile: Profile = Profile.new()
	profile.bank({"scrap_alloy": 1})
	var problem: String = RunBanking.bank_escape(profile, solo.collected)
	if problem != "":
		return "banking refused: %s" % problem
	if profile.banked != {"scrap_alloy": 3, "core_glass": 1}:
		return "profile banked %s, expected scrap_alloy 3 and core_glass 1" % [profile.banked]
	return ""
