extends RefCounted

## Rolled primary drops in the simulation (#1918, SLV-1, CMB-1, ARC-2, MP-2): a
## primary a robot drops carries its roll, secondaries and the starting
## loadout never roll, a slotted rolled weapon fires with its rolled numbers,
## slotting it out and back keeps the roll, the roll joins the hash only while
## set, and a replay carries the table.

const DRONE: String = "res://data/robots/drone.json"
const WEAPONS: String = "res://data/weapons/%s.json"
const DRONE_AT: Vector3 = Vector3(0.0, 0.0, -30.0)
const NONE: int = ShipInput.SLOT_CHOICE_NONE


func _weapon(id: String) -> WeaponDef:
	return WeaponDef.parse_json(FileAccess.get_file_as_string(WEAPONS % id))


## A table whose every drop rolls exactly one modifier, damage times 1.5.
func _heavy_table(counts: Array = [0, 1, 0, 0]) -> PrimaryRolls:
	return PrimaryRolls.parse_json(JSON.stringify({"modifier_counts": counts, "modifiers": [
		{"key": "damage", "tag": "Heavy", "low": 1.5, "high": 1.5, "weight": 1}]}))


func _roll(keys: Array, amounts: Array) -> WeaponRoll:
	var roll: WeaponRoll = WeaponRoll.new()
	roll.keys.assign(keys)
	roll.amounts.assign(amounts)
	roll.tag = "Test"
	return roll


## A drone of the data file's type that drops `salvage` instead of its own part.
func _drone(salvage: String = "pulse_cannon") -> RobotDef:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DRONE))
	data["salvage"] = salvage
	return RobotDef.parse_json(JSON.stringify(data))


## One ship with the pulse cannon in slot 1, the catalogue of the weapons it
## meets, `table` installed and a drone dropping `salvage` straight ahead.
func _sim(table: PrimaryRolls, salvage: String = "pulse_cannon") -> Sim:
	var sim: Sim = Sim.new(9, 1)
	var loadout: ShipLoadout = ShipLoadout.new()
	loadout.set_slot("primary", 0, "pulse_cannon", _weapon("pulse_cannon"))
	sim.equip(loadout)
	var parts: Dictionary = {}
	for id: String in ["pulse_cannon", "needle_gun", "arc_lance", "wisp_seeker"]:
		parts[id] = _weapon(id)
	sim.set_parts(parts)
	if table != null:
		sim.set_primary_rolls(table)
	sim.spawn_robot(_drone(salvage), DRONE_AT, Basis.IDENTITY)
	return sim


func _step(sim: Sim, fire: bool = false, slot: bool = false, choice: int = NONE) -> void:
	var input: ShipInput = ShipInput.new(Vector3i.ZERO, Vector3i.ZERO, false, false, fire, slot)
	input.slot_choice = choice
	var inputs: Array[ShipInput] = [input]
	sim.step(inputs)


func _kill(sim: Sim) -> void:
	for i: int in 300:
		_step(sim, true)
		if sim.robots.is_empty():
			return


## Puts part `id` with `roll` in ship 0's hold as a pickup does.
func _hold(sim: Sim, id: String, roll: WeaponRoll) -> void:
	sim.ships[0].weapons.push_hold_roll(roll, sim.ships[0].hold.size())
	sim.ships[0].hold.append(id)


func test_a_dropped_primary_carries_its_roll_and_the_loadout_none() -> String:
	var sim: Sim = _sim(_heavy_table())
	if sim.ships[0].weapons.primary_rolls != [null, null]:
		return "the starting loadout rolled: %s" % [sim.ships[0].weapons.primary_rolls]
	_kill(sim)
	if sim.salvage.size() != 1 or sim.salvage[0].roll == null:
		return "the drone left %d parts, the first rolled: %s" % [sim.salvage.size(),
			not sim.salvage.is_empty() and sim.salvage[0].roll != null]
	var roll: WeaponRoll = sim.salvage[0].roll
	if roll.keys != ["damage"] or roll.amounts != [1.5] or roll.tag != "Heavy":
		return "rolled %s %s '%s'" % [roll.keys, roll.amounts, roll.tag]
	return ""


func test_a_dropped_secondary_never_rolls() -> String:
	var sim: Sim = _sim(_heavy_table(), "wisp_seeker")
	_kill(sim)
	if sim.salvage.size() != 1 or sim.salvage[0].roll != null:
		return "the secondary drop rolled, or %d parts dropped" % sim.salvage.size()
	return ""


## Criterion 4: a table that rolls nothing, and no table, give one hash.
func test_an_unrolled_run_hashes_as_before() -> String:
	var plain: Sim = _sim(null)
	var unrolled: Sim = _sim(_heavy_table([1, 0, 0, 0]))
	var rolled: Sim = _sim(_heavy_table())
	_kill(plain)
	_kill(unrolled)
	_kill(rolled)
	if plain.salvage.is_empty() or plain.state_hash() != unrolled.state_hash():
		return "an unrolled drop moved the hash"
	if rolled.tick != plain.tick or rolled.state_hash() == plain.state_hash():
		return "a rolled drop left the hash as an unrolled one"
	return ""


func test_a_slotted_rolled_weapon_fires_with_its_rolled_numbers() -> String:
	var sim: Sim = _sim(null)
	sim.robots.clear()
	var roll: WeaponRoll = _roll(["fire_interval_ticks", "shot_radius", "damage"], [0.5, 0.3, 2.0])
	var base: WeaponDef = _weapon("arc_lance")
	_hold(sim, "arc_lance", roll)
	_step(sim, false, true)
	var ship: ShipState = sim.ships[0]
	var slotted: WeaponDef = ship.primary_slots[1]
	if ship.primary_ids[1] != "arc_lance" or ship.weapons.primary_rolls[1] != roll:
		return "slot 2 holds %s rolled %s" % [ship.primary_ids[1], ship.weapons.primary_rolls[1]]
	if slotted.fire_interval_ticks != roundi(base.fire_interval_ticks * 0.5) \
			or not is_equal_approx(slotted.damage, base.damage * 2.0) or not is_equal_approx(slotted.shot_radius, 0.3):
		return "slotted with interval %d, damage %s, shot %s" % [slotted.fire_interval_ticks, slotted.damage,
			slotted.shot_radius]
	_step(sim, true)
	var shots: Array[Projectile] = sim.projectiles.filter(func(shot: Projectile) -> bool: return shot.slot == 1)
	if shots.size() != 1 or shots[0].damage != slotted.damage or shots[0].shot_radius != slotted.shot_radius:
		return "slot 2 fired %d shots" % shots.size()
	if ship.fire_cooldowns[1] != slotted.fire_interval_ticks:
		return "slot 2 waits %d ticks, the roll gives %d" % [ship.fire_cooldowns[1], slotted.fire_interval_ticks]
	return ""


func test_slotting_out_and_back_keeps_the_roll() -> String:
	var sim: Sim = _sim(null)
	sim.robots.clear()
	var ship: ShipState = sim.ships[0]
	var roll: WeaponRoll = _roll(["damage"], [1.25])
	_hold(sim, "arc_lance", roll)
	_step(sim, false, true)  # Into the empty slot 2.
	_hold(sim, "needle_gun", null)
	_step(sim, false, false, ShipInput.SLOT_CHOICE_SLOT_2)  # Replaces it; it drops with its roll.
	var dropped: Array[SalvageItem] = sim.salvage.filter(func(item: SalvageItem) -> bool:
		return item.part_id == "arc_lance")
	if dropped.size() != 1 or dropped[0].roll != roll or ship.weapons.primary_rolls[1] != null:
		return "the replaced arc lance floats %d times, slot 2 rolled %s" % [dropped.size(),
			ship.weapons.primary_rolls[1]]
	var floating_hash: int = sim.state_hash()
	dropped[0].roll = null
	if sim.state_hash() == floating_hash:
		return "a floating part's roll is not in the hash"
	dropped[0].roll = roll
	dropped[0].ignored_ship = -1
	dropped[0].position = ship.position
	_step(sim)
	if ship.hold != ["arc_lance"] or ship.weapons.held_roll() != roll:
		return "picked up, the hold is %s rolled %s" % [ship.hold, ship.weapons.held_roll()]
	_step(sim, false, false, ShipInput.SLOT_CHOICE_SLOT_1)
	if ship.primary_ids[0] != "arc_lance" or ship.weapons.primary_rolls[0] != roll \
			or not is_equal_approx(ship.primary_slots[0].damage, _weapon("arc_lance").damage * 1.25):
		return "slotted back, slot 1 is %s rolled %s" % [ship.primary_ids[0], ship.weapons.primary_rolls[0]]
	var pulse: Array[SalvageItem] = sim.salvage.filter(func(item: SalvageItem) -> bool:
		return item.part_id == "pulse_cannon")
	if pulse.size() != 1 or pulse[0].roll != null:
		return "the unrolled pulse cannon dropped %d times or with a roll" % pulse.size()
	return ""


func test_dumping_a_rolled_part_keeps_its_roll() -> String:
	var sim: Sim = _sim(null)
	sim.robots.clear()
	var roll: WeaponRoll = _roll(["projectile_speed"], [1.2])
	_hold(sim, "needle_gun", null)
	_step(sim, false, true)
	_hold(sim, "arc_lance", roll)
	_step(sim, false, false, ShipInput.SLOT_CHOICE_DUMP)
	if sim.salvage.size() != 1 or sim.salvage[0].roll != roll or not sim.ships[0].weapons.hold_rolls.is_empty():
		return "dumped: %d floating, hold rolls %s" % [sim.salvage.size(), sim.ships[0].weapons.hold_rolls]
	return ""


func test_a_bigger_shot_hits_what_a_point_shot_misses() -> String:
	var hits: Array[int] = []
	for size: float in [0.0, 0.8]:
		var sim: Sim = _sim(null)
		sim.robots[0].position = Vector3(1.5, 0.0, -20.0)
		var shot: Projectile = Projectile.new(Vector3(0.0, 0.0, -18.0), Vector3(0.0, 0.0, -120.0), 0, 60, 5.0)
		shot.shot_radius = size
		sim.projectiles.append(shot)
		_step(sim)
		hits.append(sim.last_events.filter(func(event: SimEvent) -> bool:
			return event.kind == SimEvent.Kind.ROBOT_HIT).size())
	if hits != [0, 1]:
		return "hits by a point shot and a 0.8 m shot passing 1.5 m from a 0.8 m drone: %s" % [hits]
	return ""


func test_a_replay_carries_the_table_and_rolls_alike() -> String:
	var replay: Replay = Replay.new(9, 1)
	replay.primary_rolls = _heavy_table()
	var text: String = replay.to_text()
	if not text.begins_with("meltdown-replay %d" % ReplayRollsLine.VERSION) or text.find("\nrolls {") < 0:
		return "written as:\n%s" % text
	var read: Replay = Replay.from_text(text)
	if read.error != "" or read.primary_rolls == null \
			or read.primary_rolls.to_json() != replay.primary_rolls.to_json():
		return "read back: '%s'" % read.error
	var sim: Sim = read.run()
	if sim == null or sim.rules.primary_rolls == null:
		return "the replay's sim has no rolls table"
	var older: Replay = Replay.from_text(text.replace("meltdown-replay 28", "meltdown-replay 27"))
	if older.error.find("version 28") < 0:
		return "a version 27 rolls line read as '%s'" % older.error
	return ""
