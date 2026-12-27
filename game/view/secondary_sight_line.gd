class_name SecondarySightLine
extends RefCounted

## Where a secondary fired now would strike (#3157, CMB-1, CMB-6): the first
## thing on the line of the ship's nose that `ProjectileHits` stops a shot on,
## asked of the same core queries, so the sight and the shot cannot disagree.
## Reads the simulation and writes nothing (MP-2).

## The lips are asked in pieces this long: they are found through a grid of
## cubes this wide, and one long slanted line would look through every cube in
## the box around it.
const LIP_STEP_M: float = LevelLips.CELL_M


## How far the longest-reaching secondary of `ship` with a round left flies,
## metres; 0 when no slot has one to fire.
static func reach_of(ship: ShipState) -> float:
	var reach: float = 0.0
	for slot: int in ship.secondary_slots.size():
		var weapon: WeaponDef = ship.secondary_slots[slot]
		if weapon == null or (weapon.uses_ammo() and ship.secondary.ammo[slot] <= 0):
			continue
		reach = maxf(reach, weapon.projectile_speed * weapon.lifetime_ticks() * ShipState.TICK_DT)
	return reach


## Metres from `from` along unit `along` to the first wall, lip, solid debris,
## intact reactor or live robot of `robots` (the drawn copies) within `reach`,
## or -1 when there is none. A robot or the reactor is met at its surface.
static func strike_distance(sim: Sim, robots: Array[RobotState], from: Vector3, along: Vector3,
		reach: float) -> float:
	var to: Vector3 = from + along * reach
	var exit: float = LineOfSight.exit_fraction(sim.walls, from, to)
	var nearest: float = exit if exit >= 0.0 else INF
	if sim.debris != null:
		nearest = _nearer(nearest, sim.debris.segment_entry(from, to))
	if sim.reactor != null:
		nearest = _nearer(nearest, sim.reactor.segment_entry(from, to))
	for robot: RobotState in robots:
		if robot.is_alive():
			nearest = _nearer(nearest, robot.segment_entry(from, to))
	var before: float = minf(nearest, 1.0) * reach
	var lip: float = _lip_distance(sim.lips, from, along, before)
	if lip >= 0.0:
		return lip
	return before if nearest <= 1.0 else -1.0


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
