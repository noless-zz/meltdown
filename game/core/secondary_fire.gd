class_name SecondaryFire
extends RefCounted

## The secondary trigger (#1553, CMB-1). While `ShipInput.fire_secondary` is
## held, every filled secondary slot fires on its own interval, slot 1 first,
## as both primaries do (decision record 0011). A weapon with ammunition
## (`WeaponDef.uses_ammo`) spends one round a shot and stops at zero; pressing
## the trigger with it empty raises one SECONDARY_EMPTY per empty slot, so the
## view can later play a dry click. Energy is spent as for a primary.
##
## Shots leave the ship's centre along the nose, not the look-aim gun
## direction: look-aim turns the primary guns only (CMB-6). Aim assist bends
## primary shots only; a guided shot steers itself (`SecondaryShots.steer`).
## Called by `Sim.step` once per ship per tick, after the primaries fired.


## Counts ship `index`'s secondary intervals down and fires what `held` asks
## for, appending dry presses to `events`. A destroyed ship fires nothing.
static func fire(sim: Sim, index: int, held: bool, events: Array[SimEvent]) -> void:
	var ship: ShipState = sim.ships[index]
	var bay: SecondaryBay = ship.secondary
	var pressed: bool = held and not bay.was_held
	bay.was_held = held
	if ship.is_destroyed():
		return
	for slot: int in ship.secondary_slots.size():
		if bay.cooldowns[slot] > 0:
			bay.cooldowns[slot] -= 1
		var weapon: WeaponDef = ship.secondary_slots[slot]
		if not held or weapon == null:
			continue
		if weapon.uses_ammo() and bay.ammo[slot] <= 0:
			if pressed:
				events.append(SimEvent.new(SimEvent.Kind.SECONDARY_EMPTY, index, float(slot)))
			continue
		if bay.cooldowns[slot] > 0 or ship.energy < weapon.energy_cost:
			continue
		ship.energy -= weapon.energy_cost
		bay.cooldowns[slot] = weapon.fire_interval_ticks
		if weapon.uses_ammo():
			bay.ammo[slot] -= 1
		sim.projectiles.append(shot(ship, index, slot, weapon))


## The projectile slot `slot` of ship `index` fires with `weapon`.
static func shot(ship: ShipState, index: int, slot: int, weapon: WeaponDef) -> Projectile:
	var forward: Vector3 = -ship.orientation.z.normalized()
	var projectile: Projectile = Projectile.new(ship.position, forward * weapon.projectile_speed,
		index, weapon.lifetime_ticks(), weapon.damage)
	projectile.secondary_slot = slot
	projectile.seek_turn_rate = weapon.seek_turn_rate
	projectile.seek_cone_degrees = weapon.seek_cone_degrees
	projectile.blast_radius = weapon.blast_radius
	projectile.light_ticks = weapon.light_ticks()
	return projectile
