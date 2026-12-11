class_name ShipState
extends ShipStateFields

## Deterministic state of one ship, advanced on the fixed simulation tick.
##
## No nodes, no input devices, no wall-clock time: the same sequence of
## inputs always produces the same state (ARC-1, ARC-2). Presentation and
## comfort code read this state and never write it (ARC-3).
##
## Constants and fields live in `ShipStateFields` (#2120); this file is the
## behaviour that advances, damages and hashes them.


## Advances one tick.
## `thrust` is in ship space, each axis in -1..1 (x strafe, y lift, z forward
## is negative, matching Godot's camera convention).
## `turn` is pitch, yaw and roll rate in radians per second.
## `afterburner` is whether the afterburner is held this tick.
## A destroyed ship (`is_destroyed`) ignores all three and stays where it is,
## at rest, with its pools frozen (RUN-7, #601).
func step(thrust: Vector3, turn: Vector3, afterburner: bool = false) -> void:
	if is_destroyed():
		# Stopped rather than left to drift down by damping: a wreck that slid
		# on would read as a ship still flying, and damping never quite reaches
		# zero, so the pilot could not tell it had stopped (#601).
		velocity = Vector3.ZERO
		afterburner_active = false
		return
	if turn != Vector3.ZERO:
		orientation = orientation.rotated(orientation.x.normalized(), turn.x * TICK_DT)
		orientation = orientation.rotated(orientation.y.normalized(), turn.y * TICK_DT)
		orientation = orientation.rotated(orientation.z.normalized(), turn.z * TICK_DT)
		orientation = orientation.orthonormalized()
	# Energy order within a tick: the afterburner drains (or the pool
	# recharges) first, then the shield buys what it can from what is left.
	# Boosting therefore never fails because the shield took the energy.
	var boosting: bool = _update_energy(afterburner)
	afterburner_active = boosting
	_recharge_shield()
	var speed_before: float = velocity.length()
	var wish: Vector3 = orientation * thrust.limit_length(1.0)
	velocity += wish * (afterburner_acceleration if boosting else acceleration) * TICK_DT
	velocity -= velocity * minf(damping * TICK_DT, 1.0)
	# After a boost the ship may be above the normal cap. Clamping straight to
	# it would stop the ship hard in one tick; instead the speed may not grow
	# and damping brings it back down over the next second or so.
	var cap: float = afterburner_max_speed if boosting else maxf(max_speed, speed_before)
	velocity = velocity.limit_length(cap)
	position += velocity * TICK_DT


## Drains or recharges the pool for this tick and returns whether the
## afterburner is active on it.
func _update_energy(held: bool) -> bool:
	if afterburner_locked and energy >= afterburner_restart_energy:
		afterburner_locked = false
	var boosting: bool = held and not afterburner_locked and energy > 0.0
	if boosting:
		energy = maxf(energy - afterburner_drain * TICK_DT, 0.0)
		if energy <= 0.0:
			afterburner_locked = true
	else:
		energy = minf(energy + energy_recharge * TICK_DT, max_energy)
	return boosting


## Refills the shield for this tick from the energy pool, as far as the
## pool allows. Hull is never refilled here: its damage is permanent (CMB-2).
func _recharge_shield() -> void:
	if shield >= max_shield or energy <= 0.0:
		return
	var points: float = minf(shield_recharge * TICK_DT, max_shield - shield)
	var cost: float = points * shield_energy_cost
	if cost > energy:
		points = energy / shield_energy_cost
		cost = energy
	shield = minf(shield + points, max_shield)
	energy = maxf(energy - cost, 0.0)


## The one way any damage reaches a ship: the shield absorbs what it can and
## the rest comes off the hull. Neither drops below zero; at zero hull the
## ship is destroyed (`is_destroyed`). Negative amounts are ignored, so damage
## can never repair.
func apply_damage(amount: float) -> void:
	if amount <= 0.0:
		return
	var absorbed: float = minf(amount, shield)
	shield -= absorbed
	hull = maxf(hull - (amount - absorbed), 0.0)


## Fires the primary slots for this tick from this ship's energy pool
## (`ShipWeapons.fire_primary`) and returns the slots that fired, in order.
## Call once per tick, after `step`, so shots spend what is left after the
## afterburner and the shield. A destroyed ship never fires, and its cooldowns
## stay where they were.
func fire_primary(held: bool) -> Array[int]:
	if is_destroyed():
		return [] as Array[int]
	return weapons.fire_primary(held, self)


## The primary weapon bots aim with (`ShipWeapons.aim_primary`), or null.
func aim_primary() -> WeaponDef:
	return weapons.aim_primary()


## How far a shot from `weapon` flies, metres, over its lifetime.
static func range_of(weapon: WeaponDef) -> float:
	return ShipWeapons.range_of(weapon)


## Hull at zero: the ship is lost (RUN-7): no input, fire, pickup or slotting,
## and no robot engages it. An escaped ship is not destroyed.
func is_destroyed() -> bool:
	return hull <= 0.0


func hold_has_room() -> bool:
	return hold.size() < hold_capacity


## Restitution actually used by a bounce: `wall_restitution` kept in
## MIN_WALL_RESTITUTION..1.
func bounce_factor() -> float:
	return clampf(wall_restitution, MIN_WALL_RESTITUTION, 1.0)


## Applies the damage of one wall hit at `impact_speed` metres per second
## into the wall, through `apply_damage`.
func take_wall_hit(impact_speed: float) -> void:
	if impact_speed < wall_damage_min_speed:
		return
	apply_damage(impact_speed * wall_damage_per_speed)


## Hash of the full state, used by replay tests and network desync checks.
## Hull and shield each join the hash only once they differ from their
## maximum, so replays recorded before they existed, which never touch a
## wall, keep their hashes. Each carries a tag: untagged, a damaged hull with
## a full shield and a full hull with an equally damaged shield appended the
## same number and hashed alike, which would hide a desync (MP-2).
func state_hash() -> int:
	var parts: Array = [position, velocity, orientation, energy, afterburner_locked]
	if hull != max_hull:
		parts.append(["hull", hull])
	if shield != max_shield:
		parts.append(["shield", shield])
	# Weapons join only once a slot is filled or a cooldown runs (`ShipWeapons`).
	var armed: Array = weapons.hash_parts()
	if not armed.is_empty():
		parts.append(armed)
	if secondary.is_hashed():
		parts.append(secondary.hash_parts())
	# Joins only off the nose, so runs that never aimed keep their hashes.
	if gun_direction != LookAim.NOSE:
		parts.append(["gun", gun_direction])
	if not headlight_on:
		parts.append(["headlight", false])
	# Joins only once a module is fitted, so empty utility slots keep every
	# replay's hash (#929).
	var modules: Array[String] = utility_slots.filter(func(id: String) -> bool: return id != "")
	if not modules.is_empty():
		parts.append(["utility", utility_slots.duplicate()])
	# Joins only once something is held, so earlier replays keep their hashes.
	if not hold.is_empty():
		parts.append(["hold", hold.duplicate()])
	var rolls: Array = weapons.roll_parts()  # Only while a roll is carried (#1918).
	if not rolls.is_empty():
		parts.append(rolls)
	return hash(parts)
