class_name ShotWeapon
extends RefCounted

## The weapon id of a ship's shot, read from the slot that fired it (#1683,
## CMB-1, GFX-2, AUD-1). A shot from a secondary slot (`secondary_slot` 0 or 1)
## is that slot's secondary; any other ship shot is its primary slot's weapon.
## The bolt look and the shot sound both ask here, so a secondary is never
## drawn or heard as whatever primary sits in slot 1. View only: it reads the
## ships it is given and writes nothing (MP-2).

## The id for a shot whose weapon cannot be told.
const UNKNOWN: String = ""


## The weapon id that fired ship shot `projectile`, from `ships`; `UNKNOWN`
## for a robot's shot, a ship missing from `ships` or a slot out of range.
static func of(projectile: Projectile, ships: Array[ShipState]) -> String:
	if projectile.is_robot_owned():
		return UNKNOWN
	var owner: int = projectile.owner_index
	if owner >= ships.size() or ships[owner] == null:
		return UNKNOWN
	var ids: Array[String] = ships[owner].primary_ids
	var slot: int = projectile.slot
	if projectile.secondary_slot >= 0:
		ids = ships[owner].secondary.ids
		slot = projectile.secondary_slot
	return ids[slot] if slot < ids.size() else UNKNOWN
