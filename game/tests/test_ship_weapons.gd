extends RefCounted

## `ShipWeapons`, split out of `ShipState` with no change in behaviour (#1817,
## CMB-1, ARC-1, ARC-2, MP-2).

const PULSE_CANNON: String = "res://data/weapons/pulse_cannon.json"


static func _cannon() -> WeaponDef:
	return WeaponDef.parse_json(FileAccess.get_file_as_string(PULSE_CANNON))


## The hash part exactly as `ShipState.state_hash` built it before the split.
static func _old_hash_part(ship: ShipState) -> Array:
	var weapons: Array = ["weapons", 0, ship.fire_cooldowns[0]]
	var armed: bool = ship.fire_cooldowns.any(func(ticks: int) -> bool: return ticks != 0)
	for slot: WeaponDef in ship.primary_slots + ship.secondary_slots:
		weapons.append(slot.values_hash() if slot != null else 0)
		armed = armed or slot != null
	for slot: int in range(1, ship.fire_cooldowns.size()):
		if ship.fire_cooldowns[slot] != 0:
			weapons.append(["cooldown", slot, ship.fire_cooldowns[slot]])
	return weapons if armed else []


func test_old_names_reach_the_holder() -> String:
	var ship: ShipState = ShipState.new()
	var cannon: WeaponDef = _cannon()
	ship.primary_slots[1] = cannon
	ship.primary_ids = ["", "pulse_cannon"] as Array[String]
	ship.secondary_slots[0] = cannon
	ship.fire_cooldowns[0] = 3
	var held: ShipWeapons = ship.weapons
	if held.primary_slots[1] != cannon or held.secondary_slots[0] != cannon:
		return "slots set by their old names are not in the holder"
	if held.primary_ids[1] != "pulse_cannon" or held.fire_cooldowns[0] != 3:
		return "ids or cooldowns set by their old names are not in the holder"
	return ""


func test_hash_part_is_built_as_before() -> String:
	var ship: ShipState = ShipState.new()
	if not ship.weapons.hash_parts().is_empty():
		return "an unarmed ship's weapons joined the hash"
	ship.primary_slots[0] = _cannon()
	ship.secondary_slots[1] = _cannon()
	ship.fire_cooldowns[1] = 4
	if hash(ship.weapons.hash_parts()) != hash(_old_hash_part(ship)):
		return "armed hash part differs: %s against %s" % [ship.weapons.hash_parts(), _old_hash_part(ship)]
	return ""


func test_fire_spends_the_ship_pool_and_a_wreck_never_fires() -> String:
	var ship: ShipState = ShipState.new()
	ship.primary_slots[0] = _cannon()
	var before: float = ship.energy
	var fired: Array[int] = ship.fire_primary(true)
	if fired != ([0] as Array[int]) or ship.energy != before - ship.primary_slots[0].energy_cost:
		return "fired %s and spent %s" % [fired, before - ship.energy]
	if ship.fire_cooldowns[0] != ship.primary_slots[0].fire_interval_ticks:
		return "the slot's interval did not start"
	ship.hull = 0.0
	ship.fire_cooldowns[0] = 5
	if not ship.fire_primary(true).is_empty() or ship.fire_cooldowns[0] != 5:
		return "a destroyed ship fired or counted down"
	return ""


func test_aim_and_range_go_through_the_holder() -> String:
	var ship: ShipState = ShipState.new()
	if ship.aim_primary() != null:
		return "an empty ship aims with a weapon"
	var cannon: WeaponDef = _cannon()
	ship.primary_slots[1] = cannon
	if ship.aim_primary() != cannon:
		return "the only weapon is not the one aimed with"
	var expected: float = cannon.projectile_speed * float(cannon.lifetime_ticks()) * ShipState.TICK_DT
	if ShipState.range_of(cannon) != expected or ShipWeapons.range_of(cannon) != expected:
		return "range %s, expected %s" % [ShipState.range_of(cannon), expected]
	return ""


## A snapshot keeps the arrays it shared before the split, but writing a new
## array to it must not reach the simulation's ship (MP-2).
func test_snapshot_has_its_own_holder() -> String:
	var sim: Sim = Sim.new(7, 1)
	var source: ShipState = sim.ships[0]
	var copy: ShipState = SessionSnapshots.ship(source)
	if copy.weapons == source.weapons:
		return "the snapshot shares the simulation's holder"
	if copy.primary_slots != source.primary_slots or copy.fire_cooldowns != source.fire_cooldowns:
		return "the snapshot's slots differ from the ship's"
	copy.primary_slots = [_cannon(), null] as Array[WeaponDef]
	if source.primary_slots[0] != null:
		return "writing the snapshot's slots armed the simulation's ship"
	return ""
