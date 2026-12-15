class_name CombatReadouts
extends RefCounted

## What the status panel, the console and the aim reticle read off a ship
## copy: the part in the hold, the weapon names (#1210) and the guns' reach
## (#1261). Split from `CombatWiring` (#2369) to keep that file under the line
## limit; `CombatWiring` still answers to the same names, so callers are
## unchanged. Read only: it never writes simulation state (MP-2).


## The part `ship`, a session copy, would slot next: its hold's first id, or "".
static func held_part(ship: ShipState) -> String:
	return ship.hold[0] if not ship.hold.is_empty() else ""


## The name of the weapon in each of `ship`'s primary slots, "" for an empty
## slot (#1210): the `name` from the weapon's data file, or its part id made
## readable ("needle_gun" as "Needle Gun") for a file that names none, never
## blank for a filled slot.
static func weapon_names(ship: ShipState) -> Array[String]:
	var names: Array[String] = []
	for slot: int in ship.primary_slots.size():
		var weapon: WeaponDef = ship.primary_slots[slot]
		var id: String = ship.primary_ids[slot] if slot < ship.primary_ids.size() else ""
		if weapon == null:
			names.append("")
		elif not weapon.name.is_empty():
			names.append(weapon.name)
		else:
			names.append(id.capitalize() if not id.is_empty() else "Weapon")
	return names


## How far, in metres, a shot from `ship`'s longest-reaching primary flies (0 with
## both slots empty): both fire together (#1261), so the reticle reaches the furthest.
static func weapon_range(ship: ShipState) -> float:
	var weapon: WeaponDef = ship.aim_primary()
	if weapon == null:
		return 0.0
	return weapon.projectile_speed * weapon.lifetime
