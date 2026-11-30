extends RefCounted

## Secondaries as salvage (#1646, part 4 of #1543; SLV-1, CMB-1, ARC-2,
## ARC-4): robots drop the two secondaries, a ship pulls one into its hold,
## and slotting puts it only into a secondary slot with its starting rounds,
## never into a primary one, and a primary never into a secondary slot.

const WEAPON_DIR: String = "res://data/weapons/"
const ROBOT_DIR: String = "res://data/robots/"
const BREAKER: String = "breaker_charge"
const SEEKER: String = "wisp_seeker"
const PULSE: String = "pulse_cannon"
const NEEDLE: String = "needle_gun"
const ARC: String = "arc_lance"
const ROBOT_AT: Vector3 = Vector3(0.0, 0.0, -30.0)


static func _weapon(id: String) -> WeaponDef:
	return WeaponDef.parse_json(FileAccess.get_file_as_string(WEAPON_DIR + id + ".json"))


static func _robot(id: String) -> RobotDef:
	return RobotDef.parse_json(FileAccess.get_file_as_string(ROBOT_DIR + id + ".json"))


## One ship with `primaries` and `secondaries` fitted ("" for empty), holding
## `held` ("" for nothing), with every weapon named here in the catalogue.
static func _sim(primaries: Array[String], secondaries: Array[String], held: String) -> Sim:
	var sim: Sim = Sim.new(5, 1)
	var loadout: ShipLoadout = ShipLoadout.new()
	for slot: int in 2:
		if primaries[slot] != "":
			loadout.set_slot("primary", slot, primaries[slot], _weapon(primaries[slot]))
		if secondaries[slot] != "":
			loadout.set_slot("secondary", slot, secondaries[slot], _weapon(secondaries[slot]))
	sim.equip(loadout)
	var parts: Dictionary = {}
	for id: String in [PULSE, NEEDLE, ARC, BREAKER, SEEKER]:
		parts[id] = _weapon(id)
	sim.set_parts(parts)
	if held != "":
		sim.ships[0].hold.append(held)
	return sim


static func _input(choice: int, click: bool = false, fire_secondary: bool = false) -> ShipInput:
	var input: ShipInput = ShipInput.new(Vector3i.ZERO, Vector3i.ZERO, false, false, false, click)
	input.slot_choice = choice
	input.fire_secondary = fire_secondary
	return input


static func _step(sim: Sim, input: ShipInput) -> void:
	var inputs: Array[ShipInput] = [input]
	sim.step(inputs)


static func _floating(sim: Sim) -> Array[String]:
	var ids: Array[String] = []
	for item: SalvageItem in sim.salvage:
		ids.append(item.part_id)
	return ids


static func _state(sim: Sim) -> String:
	var ship: ShipState = sim.ships[0]
	return "primaries %s, secondaries %s, hold %s, floating %s" % [ship.primary_ids,
		ship.secondary.ids, ship.hold, _floating(sim)]


func test_shipped_robots_drop_both_secondaries() -> String:
	var dropped: Dictionary = {}
	for file: String in DirAccess.get_files_at(ROBOT_DIR):
		if file.get_extension() == "json":
			dropped[_robot(file.get_basename()).salvage] = true
	if not dropped.has(BREAKER) or not dropped.has(SEEKER):
		return "the robots drop %s; both secondaries are wanted" % [dropped.keys()]
	return ""


func test_a_robot_with_a_secondary_in_its_drop_table_drops_it() -> String:
	var def: RobotDef = _robot("drone")
	def.salvage = SEEKER
	var sim: Sim = Sim.new(9, 1)
	sim.ships[0].primary_slots[0] = _weapon(PULSE)
	sim.spawn_robot(def, ROBOT_AT, Basis.IDENTITY)
	for tick: int in 300:
		_step(sim, ShipInput.new(Vector3i.ZERO, Vector3i.ZERO, false, false, true))
		if sim.robots.is_empty():
			break
	if not sim.robots.is_empty():
		return "the robot survived 300 ticks of fire"
	if _floating(sim) != [SEEKER]:
		return "floating after the kill: %s" % [_floating(sim)]
	return ""


func test_pulling_a_secondary_in_puts_it_in_the_hold() -> String:
	var sim: Sim = _sim([PULSE, ""], ["", ""], "")
	sim.salvage.append(SalvageItem.new(BREAKER, Vector3(0.0, 0.0, -0.5)))
	_step(sim, _input(ShipInput.SLOT_CHOICE_NONE))
	if sim.ships[0].hold != [BREAKER] or not sim.salvage.is_empty():
		return _state(sim)
	return ""


func test_a_click_slots_a_secondary_into_the_empty_secondary_slot() -> String:
	for fitted: Array in [["", ""], [SEEKER, ""], ["", SEEKER]]:
		var secondaries: Array[String] = []
		secondaries.assign(fitted)
		var sim: Sim = _sim([PULSE, NEEDLE], secondaries, BREAKER)
		_step(sim, _input(ShipInput.SLOT_CHOICE_NONE, true))
		var ship: ShipState = sim.ships[0]
		var slot: int = secondaries.find("")
		var wanted: Array[String] = []
		wanted.assign(secondaries)
		wanted[slot] = BREAKER
		if ship.secondary.ids != wanted or not ship.hold.is_empty():
			return "from %s: %s" % [secondaries, _state(sim)]
		if ship.primary_ids != [PULSE, NEEDLE] or ship.primary_slots[0] == null or ship.primary_slots[1] == null:
			return "the primaries changed: %s" % _state(sim)
		if ship.secondary_slots[slot] == null or not ship.secondary_slots[slot].is_secondary():
			return "secondary slot %d holds %s" % [slot + 1, ship.secondary_slots[slot]]
	return ""


func test_the_slotted_secondary_carries_its_files_starting_rounds() -> String:
	for id: String in [BREAKER, SEEKER]:
		var sim: Sim = _sim(["", ""], ["", ""], id)
		_step(sim, _input(ShipInput.SLOT_CHOICE_NONE, true))
		var rounds: int = sim.ships[0].secondary.ammo[0]
		if rounds != _weapon(id).ammo_start or rounds <= 0:
			return "%s slotted with %d rounds, the file says %d" % [id, rounds, _weapon(id).ammo_start]
	return ""


func test_the_slotted_secondary_fires_on_the_left_trigger() -> String:
	var sim: Sim = _sim(["", ""], ["", ""], SEEKER)
	_step(sim, _input(ShipInput.SLOT_CHOICE_NONE, true, true))
	var rounds: int = sim.ships[0].secondary.ammo[0]
	if rounds != _weapon(SEEKER).ammo_start - 1:
		return "after slotting and firing on one tick the slot has %d rounds" % rounds
	return ""


func test_the_slot_event_names_the_secondary_slot() -> String:
	var sim: Sim = _sim([PULSE, ""], [SEEKER, ""], BREAKER)
	_step(sim, _input(ShipInput.SLOT_CHOICE_NONE, true))
	for event: SimEvent in sim.last_events:
		if event.kind == SimEvent.Kind.PART_SLOTTED:
			if int(event.magnitude) != 1 + PartSlotting.SECONDARY_EVENT_OFFSET:
				return "PART_SLOTTED magnitude %s for secondary slot 2" % event.magnitude
			return ""
	return "no PART_SLOTTED event"


func test_both_secondaries_full_the_choice_replaces_or_dumps() -> String:
	var cases: Array = [
		[ShipInput.SLOT_CHOICE_SLOT_1, [BREAKER, SEEKER], [SEEKER]],
		[ShipInput.SLOT_CHOICE_SLOT_2, [SEEKER, BREAKER], [SEEKER]],
		[ShipInput.SLOT_CHOICE_DUMP, [SEEKER, SEEKER], [BREAKER]],
	]
	for case: Array in cases:
		var sim: Sim = _sim([PULSE, ""], [SEEKER, SEEKER], BREAKER)
		# The click alone does nothing with both slots full: the popup opens.
		_step(sim, _input(ShipInput.SLOT_CHOICE_NONE, true))
		if sim.ships[0].hold != [BREAKER]:
			return "the click acted with both secondaries full: %s" % _state(sim)
		_step(sim, _input(case[0]))
		var ship: ShipState = sim.ships[0]
		if ship.secondary.ids != (case[1] as Array) or not ship.hold.is_empty() \
				or _floating(sim) != (case[2] as Array) or ship.primary_ids != [PULSE, ""]:
			return "choice %d: %s" % [case[0], _state(sim)]
	return ""


func test_a_replaced_secondary_drops_like_a_replaced_primary() -> String:
	var sim: Sim = _sim(["", ""], [SEEKER, SEEKER], BREAKER)
	_step(sim, _input(ShipInput.SLOT_CHOICE_SLOT_1))
	if sim.salvage.size() != 1:
		return _state(sim)
	var item: SalvageItem = sim.salvage[0]
	if item.part_id != SEEKER or item.ignored_ship != 0:
		return "dropped %s, ignored by %d" % [item.part_id, item.ignored_ship]
	return ""


func test_a_secondary_never_lands_in_a_primary_slot() -> String:
	# Primaries empty, secondaries full: the click must not use a gun slot.
	var sim: Sim = _sim(["", ""], [SEEKER, SEEKER], BREAKER)
	_step(sim, _input(ShipInput.SLOT_CHOICE_NONE, true))
	if sim.ships[0].primary_ids != ["", ""] or sim.ships[0].primary_slots != [null, null]:
		return "a secondary took a primary slot: %s" % _state(sim)
	return ""


func test_a_primary_never_lands_in_a_secondary_slot() -> String:
	var sim: Sim = _sim([PULSE, NEEDLE], ["", ""], ARC)
	_step(sim, _input(ShipInput.SLOT_CHOICE_NONE, true))
	if sim.ships[0].secondary.ids != ["", ""] or sim.ships[0].secondary_slots != [null, null]:
		return "a primary took a secondary slot: %s" % _state(sim)
	# With both primaries full a choice replaces a primary, never a secondary.
	_step(sim, _input(ShipInput.SLOT_CHOICE_SLOT_1))
	if sim.ships[0].primary_ids != [ARC, NEEDLE] or sim.ships[0].secondary.ids != ["", ""]:
		return "the choice went astray: %s" % _state(sim)
	return ""


func test_a_loadout_names_its_secondary_ids() -> String:
	var sim: Sim = _sim([PULSE, ""], [BREAKER, ""], "")
	if sim.ships[0].secondary.ids != [BREAKER, ""]:
		return "secondary ids after equip: %s" % [sim.ships[0].secondary.ids]
	return ""


func test_the_same_inputs_give_the_same_hash() -> String:
	var hashes: Array[int] = []
	for attempt: int in 2:
		var sim: Sim = _sim([PULSE, ""], [SEEKER, SEEKER], BREAKER)
		_step(sim, _input(ShipInput.SLOT_CHOICE_SLOT_2))
		_step(sim, _input(ShipInput.SLOT_CHOICE_NONE, false, true))
		hashes.append(sim.state_hash())
	if hashes[0] != hashes[1]:
		return "two runs gave %s" % [hashes]
	return ""
