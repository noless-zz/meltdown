class_name ShipWeapons
extends RefCounted

## A ship's weapon slots and their fire intervals (CMB-1), kept apart from
## `ShipState` so that file stays under its size limit (#1817). `ShipState`
## holds one of these as `weapons` and still answers to `primary_slots`,
## `secondary_slots`, `primary_ids` and `fire_cooldowns`, so callers did not
## change. The rounds of the secondary slots stay in `SecondaryBay`.
##
## Deterministic, like the ship: no nodes and no wall-clock time (ARC-1, ARC-2).

## Weapon slots, two primary and two secondary. Every slot starts empty; in a
## run only salvage fills them.
var primary_slots: Array[WeaponDef] = [null, null]
var secondary_slots: Array[WeaponDef] = [null, null]
## Part id of the weapon in each primary slot, "" when empty or unknown. A
## weapon replaced by slotting is dropped under this id, so it can be picked up
## again (`PartSlotting`). Not hashed: the id is fixed by the replay's weapon
## lines and hold, and the weapon's values are already in the hash.
var primary_ids: Array[String] = ["", ""]
## Ticks until each primary slot may fire again, by slot; 0 means ready.
## Every filled slot fires on the primary trigger, each on its own interval
## (decision record 0011, #1261), so each counts down on its own.
var fire_cooldowns: Array[int] = [0, 0]


## A new holder of the same slot arrays as `source`. The arrays are shared, not
## duplicated: that is what a `ShipState` snapshot held when these were its own
## fields (`SessionSnapshots.copy_fields`), so the view sees the same values.
static func sharing(source: ShipWeapons) -> ShipWeapons:
	var copy: ShipWeapons = ShipWeapons.new()
	copy.primary_slots = source.primary_slots
	copy.secondary_slots = source.secondary_slots
	copy.primary_ids = source.primary_ids
	copy.fire_cooldowns = source.fire_cooldowns
	return copy


## Counts every primary slot's fire interval down and, if `held`, fires each
## filled slot that is ready and whose energy cost `ship`'s pool still holds,
## slot 1 first, spending it from that pool (decision record 0011, #1261). A
## slot that is not ready or short of energy does not stop the other. Returns
## the slots that fired, in order. `ShipState.fire_primary` keeps a destroyed
## ship from getting here.
func fire_primary(held: bool, ship: ShipState) -> Array[int]:
	var fired: Array[int] = []
	for slot: int in primary_slots.size():
		if slot >= fire_cooldowns.size():
			fire_cooldowns.append(0)
		if fire_cooldowns[slot] > 0:
			fire_cooldowns[slot] -= 1
		if not held or fire_cooldowns[slot] > 0:
			continue
		var weapon: WeaponDef = primary_slots[slot]
		if weapon == null or ship.energy < weapon.energy_cost:
			continue
		ship.energy -= weapon.energy_cost
		fire_cooldowns[slot] = weapon.fire_interval_ticks
		fired.append(slot)
	return fired


## The filled primary weapon whose shots fly furthest, or null with both slots
## empty; on equal range the lower slot. Bots aim with it (#1261).
func aim_primary() -> WeaponDef:
	var best: WeaponDef = null
	for weapon: WeaponDef in primary_slots:
		if weapon != null and (best == null or range_of(weapon) > range_of(best)):
			best = weapon
	return best


## How far a shot from `weapon` flies, metres, over its lifetime.
static func range_of(weapon: WeaponDef) -> float:
	return weapon.projectile_speed * float(weapon.lifetime_ticks()) * ShipState.TICK_DT


## What the ship's hash takes from the slots, or an empty array while no slot
## is filled and no interval runs, so ships that never carried a weapon keep
## their hashes. The 0 stands where the selected slot was hashed; it was always
## 0, so recorded runs keep their hashes. Slot 2's interval joins only once it
## runs, which it never did before both slots fired (#1261).
func hash_parts() -> Array:
	var weapons: Array = ["weapons", 0, fire_cooldowns[0]]
	var armed: bool = fire_cooldowns.any(func(ticks: int) -> bool: return ticks != 0)
	for slot: WeaponDef in primary_slots + secondary_slots:
		weapons.append(slot.values_hash() if slot != null else 0)
		armed = armed or slot != null
	for slot: int in range(1, fire_cooldowns.size()):
		if fire_cooldowns[slot] != 0:
			weapons.append(["cooldown", slot, fire_cooldowns[slot]])
	return weapons if armed else []
