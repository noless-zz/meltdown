class_name SecondaryBay
extends RefCounted

## What a ship's two secondary slots hold besides their weapons (#1553,
## CMB-1): the rounds left in each, each slot's interval and whether the
## secondary trigger was held on the last tick. Kept apart from `ShipState`,
## which is at its size limit; `SecondaryFire` fires from it.
##
## The rounds and intervals are hashed with the ship (ARC-2, MP-2), and only
## once one of them is not zero, so every ship that never carried a secondary
## keeps its hash.

## Rounds left in each secondary slot, by slot. Unused by a weapon without
## ammunition (`WeaponDef.uses_ammo`).
var ammo: Array[int] = [0, 0]
## Ticks until each secondary slot may fire again, by slot; 0 means ready.
var cooldowns: Array[int] = [0, 0]
## Whether `fire_secondary` was held on the last tick the ship was stepped, so
## an empty weapon reports one dry press rather than one per tick. Not hashed:
## it is the last tick's input, which a replay already holds.
var was_held: bool = false


## Fills each slot with its weapon's starting rounds and makes it ready, as a
## run starts. `weapons` is the ship's `secondary_slots`.
func fill(weapons: Array[WeaponDef]) -> void:
	for slot: int in ammo.size():
		var weapon: WeaponDef = weapons[slot] if slot < weapons.size() else null
		ammo[slot] = weapon.ammo_start if weapon != null and weapon.uses_ammo() else 0
		cooldowns[slot] = 0
	was_held = false


## Whether anything here would change the ship's hash.
func is_hashed() -> bool:
	for slot: int in ammo.size():
		if ammo[slot] != 0 or cooldowns[slot] != 0:
			return true
	return false


## What the ship's hash takes from the bay; see `is_hashed`.
func hash_parts() -> Array:
	return ["secondary", ammo.duplicate(), cooldowns.duplicate()]
