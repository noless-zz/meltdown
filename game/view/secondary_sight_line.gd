class_name SecondarySightLine
extends RefCounted

## Where a secondary fired now would strike (#3157, CMB-1, CMB-6): the first
## thing on the line of the ship's nose that `ProjectileHits` stops a shot on,
## asked of the same core queries, so the sight and the shot cannot disagree.
## With friendly fire on that is also a teammate's ship (#3212, decision record
## 0023). A flare is stopped only by what it can stick to (#3339). Reads the
## simulation and writes nothing (MP-2).

## The lips are asked in pieces this long: they are found through a grid of
## cubes this wide, and one long slanted line would look through every cube in
## the box around it.
const LIP_STEP_M: float = LevelLips.CELL_M


## How far the longest-reaching secondary of `ship` with a round left flies,
## metres; 0 when no slot has one to fire.
static func reach_of(ship: ShipState) -> float:
	var reach: float = 0.0
	for slot: int in ship.secondary_slots.size():
		if _can_fire(ship, slot):
			var weapon: WeaponDef = ship.secondary_slots[slot]
			reach = maxf(reach, weapon.projectile_speed * weapon.lifetime_ticks() * ShipState.TICK_DT)
	return reach


## Whether every secondary of `ship` with a round left is a flare (a Lumen Dart):
## `ProjectileHits` lets one fly through robots, the reactor and ships (#3339).
## False when there is none to fire.
static func only_flares(ship: ShipState) -> bool:
	var found: bool = false
	for slot: int in ship.secondary_slots.size():
		if _can_fire(ship, slot):
			if not ship.secondary_slots[slot].is_flare():
				return false
			found = true
	return found


static func _can_fire(ship: ShipState, slot: int) -> bool:
	var weapon: WeaponDef = ship.secondary_slots[slot]
	return weapon != null and (not weapon.uses_ammo() or ship.secondary.ammo[slot] > 0)


## The teammates' ships a shot can strike now, each as its centre and, in `w`,
## its radius: none with friendly fire off, else those of `current` still in the
## level (`FriendlyFire.can_hit`, asked of the copies the view has). Each is where
## it is drawn (decision record 0021): `fraction` of the way from its entry in
## `previous`, the same ships in the same order.
static func teammates_in_play(sim: Sim, previous: Array[ShipState], current: Array[ShipState],
		fraction: float) -> Array[Vector4]:
	var found: Array[Vector4] = []
	if sim.rules.friendly_fire == null:
		return found
	for index: int in current.size():
		var ship: ShipState = current[index]
		if ship.escaped or ship.is_destroyed():
			continue
		var before: ShipState = previous[index] if index < previous.size() else ship
		var at: Vector3 = before.position.lerp(ship.position, fraction)
		found.append(Vector4(at.x, at.y, at.z, ship.radius))
	return found


## Metres from `from` along unit `along` to the first wall, lip, solid debris,
## intact reactor, live robot of `robots` (the drawn copies) or ship of
## `teammates` (`teammates_in_play`) within `reach`, or -1 when there is none. A
## robot, the reactor or a ship is met at its surface. For a `flare` only walls,
## lips and solid debris count: it flies through the rest and sticks there.
static func strike_distance(sim: Sim, robots: Array[RobotState], from: Vector3, along: Vector3,
		reach: float, teammates: Array[Vector4] = [], flare: bool = false) -> float:
	var to: Vector3 = from + along * reach
	var exit: float = LineOfSight.exit_fraction(sim.walls, from, to)
	var nearest: float = exit if exit >= 0.0 else INF
	if sim.debris != null:
		nearest = _nearer(nearest, sim.debris.segment_entry(from, to))
	if not flare:
		nearest = _nearer(nearest, _target_entry(sim, robots, teammates, from, to))
	var before: float = minf(nearest, 1.0) * reach
	var lip: float = _lip_distance(sim.lips, from, along, before)
	if lip >= 0.0:
		return lip
	return before if nearest <= 1.0 else -1.0


## Where the line from `from` to `to` first meets something a shot harms or is
## stopped by and a flare is not, as a fraction of it, or -1.
static func _target_entry(sim: Sim, robots: Array[RobotState], teammates: Array[Vector4], from: Vector3,
		to: Vector3) -> float:
	var nearest: float = INF
	if sim.reactor != null:
		nearest = _nearer(nearest, sim.reactor.segment_entry(from, to))
	for robot: RobotState in robots:
		if robot.is_alive():
			nearest = _nearer(nearest, robot.segment_entry(from, to))
	for ship: Vector4 in teammates:
		nearest = _nearer(nearest, Projectile.segment_entry(from, to, Vector3(ship.x, ship.y, ship.z), ship.w))
	return nearest if nearest < INF else -1.0


static func _nearer(nearest: float, entry: float) -> float:
	return entry if entry >= 0.0 and entry < nearest else nearest


static func _lip_distance(lips: LevelLips, from: Vector3, along: Vector3, before: float) -> float:
	var walked: float = 0.0
	while walked < before:
		var step: float = minf(LIP_STEP_M, before - walked)
		var start: Vector3 = from + along * walked
		var entry: float = lips.segment_entry(start, start + along * step)
		if entry >= 0.0:
			return walked + entry * step
		walked += LIP_STEP_M
	return -1.0
