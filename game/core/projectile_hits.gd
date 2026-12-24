class_name ProjectileHits
extends RefCounted

## Moving projectiles and finding what they hit (CMB-1, CMB-2). Kept out of
## `Sim` so the tick there stays short; `Sim.step` calls `advance` once per
## tick, before the ships move, and `fire` for each ship after it moves.

## What `_hit_target` returns for a shot that hit nothing, and for one that hit
## the reactor; for a robot it returns its index, for a ship `ship_target`.
const MISSED: int = -2
const REACTOR: int = -1
## `ship_target` of ship 0; further ships count down from it.
const FIRST_SHIP: int = -3


## Moves every projectile in `sim.projectiles` one tick and removes those that
## hit a robot, the reactor or, with friendly fire on, another ship (ship shots),
## or a ship or the reactor (robot shots, which do it no harm), that meet solid
## debris, a lip or a wall, or whose lifetime is over. A shot ends where its segment first meets solid debris or
## leaves open space (`LineOfSight`: from one box into another only through
## the volume they share, #615), and the hit test runs only on the part before
## that point, so nothing behind a wall is hit; a shot on its last tick still
## hits what it passed on the way. Hit events go to `hit_events`;
## each robot destroyed is recorded in `killers` as robot index to the ship
## whose shot destroyed it.
static func advance(sim: Sim, hit_events: Array[SimEvent], killers: Dictionary) -> void:
	var kept: Array[Projectile] = []
	for projectile: Projectile in sim.projectiles:
		var from: Vector3 = projectile.position
		if projectile.seek_turn_rate > 0.0 and not projectile.is_robot_owned():
			SecondaryShots.steer(sim, projectile)
		var alive: bool = projectile.advance()
		# Solid debris (RUN-4) ends the segment where the shot meets it, so only
		# what lies before it can be hit; then the shot is gone.
		var stopped: float = -1.0 if sim.debris == null \
			else sim.debris.segment_entry(from, projectile.position)
		# A lip around an opening is solid too (#1859): the shot stops on it.
		var lip: float = sim.lips.segment_entry(from, projectile.position)
		if lip >= 0.0 and (stopped < 0.0 or lip < stopped):
			stopped = lip
		# A wall ends the segment the same way (#615): the part past it is
		# behind the wall, where nothing may be hit.
		var exit: float = LineOfSight.exit_fraction(sim.walls, from, projectile.position)
		if exit >= 0.0 and (stopped < 0.0 or exit < stopped):
			stopped = exit
		if stopped >= 0.0:
			projectile.position = from.lerp(projectile.position, stopped)
		# A flare hits nothing; it sticks where it stopped and burns (#1603).
		if projectile.light_ticks > 0 and not projectile.is_robot_owned():
			if stopped >= 0.0:
				sim.flares.append(Flare.stuck(projectile))
			elif alive:
				kept.append(projectile)
			continue
		var hit: bool = false
		if projectile.is_robot_owned():
			hit = _hit_ship(sim, projectile, from, hit_events)
		else:
			var struck: int = _hit_target(sim, projectile, from, hit_events, killers)
			hit = struck != MISSED
			# A blast shot bursts where it hit or stopped (#1553); one that
			# simply runs out of lifetime fizzles.
			if projectile.blast_radius > 0.0 and (hit or stopped >= 0.0):
				SecondaryShots.blast(sim, projectile, projectile.position, struck, hit_events, killers)
		if hit or stopped >= 0.0:
			continue
		if not alive:
			continue
		kept.append(projectile)
	sim.projectiles = kept


## Fires every primary slot of ship `index` that is held and ready, slot 1
## first (#1261). Each shot leaves along the ship's gun direction (the nose
## unless look-aim turned it, CMB-6), bent by `Sim.aim_assist` when the ship has
## the aim assist module fitted (CMB-7, #1096), at its weapon's speed, without
## the ship's own velocity, so a weapon's range is exactly what its data file
## says. The simulation has no gun points: every shot leaves the ship's centre,
## and the view draws it from its slot's gun.
static func fire(sim: Sim, index: int, held: bool) -> void:
	var ship: ShipState = sim.ships[index]
	var fired: Array[int] = ship.fire_primary(held)
	if fired.is_empty():
		return
	# On the nose, exactly the direction shots took before look-aim, so
	# recorded runs keep their hashes (CMB-6).
	var gun: Vector3 = -ship.orientation.z.normalized()
	if ship.gun_direction != LookAim.NOSE:
		gun = (ship.orientation * ship.gun_direction).normalized()
	for slot: int in fired:
		var weapon: WeaponDef = ship.primary_slots[slot]
		var forward: Vector3 = gun
		# Only with the module, so a ship without it fires exactly as before (#1096).
		if ship.utility_slots.has(ShipLoadout.AIM_ASSIST_MODULE):
			forward = sim.aim_assist.bend(ship.position, gun, sim.robots, weapon.projectile_speed)
		var shot: Projectile = Projectile.new(ship.position, forward * weapon.projectile_speed,
			index, weapon.lifetime_ticks(), weapon.damage)
		shot.slot = slot
		shot.shot_radius = weapon.shot_radius
		sim.projectiles.append(shot)


## The number `_hit_target` gives ship `index`, below every other target's.
static func ship_target(index: int) -> int:
	return FIRST_SHIP - index


## Applies a ship's shot's damage to the first live robot, intact reactor or,
## with friendly fire on (#2932), other live ship its segment from `from` to its
## current position passes within reach of, and records the events. Returns the
## robot's index, `REACTOR`, a `ship_target` or `MISSED`, so the caller removes
## a shot that hit: one shot never hits two targets. A blast shot (#1553) that
## hit is moved to where it struck, for its blast. Robots are tested in index
## order, then the reactor, then ships in index order, and only a strictly nearer
## entry replaces the best, so an exact tie goes to the one tested first.
static func _hit_target(sim: Sim, projectile: Projectile, from: Vector3,
		hit_events: Array[SimEvent], killers: Dictionary) -> int:
	var best: int = -1
	var best_t: float = INF
	for r: int in sim.robots.size():
		if not sim.robots[r].is_alive():
			continue
		var t: float = sim.robots[r].segment_entry(from, projectile.position, projectile.shot_radius)
		if t >= 0.0 and t < best_t:
			best = r
			best_t = t
	var reactor_t: float = -1.0 if sim.reactor == null \
		else sim.reactor.segment_entry(from, projectile.position, projectile.shot_radius)
	var reactor_first: bool = reactor_t >= 0.0 and reactor_t < best_t
	if reactor_first:
		best_t = reactor_t
	if sim.rules.friendly_fire != null:
		var ship: int = _hit_teammate(sim, projectile, from, best_t, hit_events)
		if ship >= 0:
			return ship_target(ship)
	if reactor_first:
		if sim.reactor.apply_damage(projectile.damage):
			if sim.reactor.scales_with_path:
				sim.reactor.meltdown_ticks_left = sim.reactor.meltdown_ticks_for_path(
					EscapePath.longest_for_ships(sim))
			hit_events.append(SimEvent.new(SimEvent.Kind.REACTOR_DESTROYED,
				projectile.owner_index, 0.0, sim.reactor.position()))
			ReactorGrant.give(sim, projectile.owner_index, hit_events)
		_move_to_hit(projectile, from, reactor_t)
		return REACTOR
	if best < 0:
		return MISSED
	_move_to_hit(projectile, from, best_t)
	var robot: RobotState = sim.robots[best]
	robot.apply_damage(projectile.damage)
	var direction: Vector3 = projectile.velocity.normalized()
	hit_events.append(SimEvent.new(SimEvent.Kind.ROBOT_HIT, projectile.owner_index,
		projectile.damage, direction))
	if not robot.is_alive():
		hit_events.append(SimEvent.new(SimEvent.Kind.ROBOT_DESTROYED, projectile.owner_index))
		killers[best] = projectile.owner_index
	return best


## Hits the nearest other ship that `projectile` meets before fraction `before`
## of its segment from `from`, by the friendly fire rule. Returns its index, or
## -1 when there is none.
static func _hit_teammate(sim: Sim, projectile: Projectile, from: Vector3, before: float,
		hit_events: Array[SimEvent]) -> int:
	var best: int = -1
	var best_t: float = before
	for i: int in sim.ships.size():
		if not FriendlyFire.can_hit(sim, projectile.owner_index, i):
			continue
		var ship: ShipState = sim.ships[i]
		var t: float = Projectile.segment_entry(from, projectile.position, ship.position,
			ship.radius + projectile.shot_radius)
		if t >= 0.0 and t < best_t:
			best = i
			best_t = t
	if best >= 0:
		_move_to_hit(projectile, from, best_t)
		sim.rules.friendly_fire.hurt(sim, projectile, best, projectile.velocity.normalized(), hit_events)
	return best


## Moves a blast shot to fraction `t` of its segment from `from`, where it
## struck. Other shots are left alone: the shot is removed either way, and
## nothing else reads where a removed shot ended.
static func _move_to_hit(projectile: Projectile, from: Vector3, t: float) -> void:
	if projectile.blast_radius > 0.0:
		projectile.position = from.lerp(projectile.position, t)


## As `_hit_target`, for a robot's shot against the live ships (hull above
## zero, not escaped: an escaped ship has left the level), within each ship's
## `radius`: the damage goes through `ShipState.apply_damage`, shield first,
## and a SHIP_HIT event names the ship. An intact reactor nearer than every
## ship absorbs the shot instead; a destroyed one stops nothing.
static func _hit_ship(sim: Sim, projectile: Projectile, from: Vector3,
		hit_events: Array[SimEvent]) -> bool:
	var best: int = -1
	var best_t: float = INF
	for i: int in sim.ships.size():
		var ship: ShipState = sim.ships[i]
		if ship.hull <= 0.0 or ship.escaped:
			continue
		var t: float = Projectile.segment_entry(from, projectile.position, ship.position, ship.radius)
		if t >= 0.0 and t < best_t:
			best = i
			best_t = t
	# An intact reactor is solid to both sides (#345): a robot shot that meets it
	# first stops there, unharmed and unreported, since robots never damage
	# their own reactor. Strictly nearer only, so a ship wins an exact tie.
	if sim.reactor != null:
		var reactor_t: float = sim.reactor.segment_entry(from, projectile.position)
		if reactor_t >= 0.0 and reactor_t < best_t:
			return true
	if best < 0:
		return false
	sim.ships[best].apply_damage(projectile.damage)
	hit_events.append(SimEvent.new(SimEvent.Kind.SHIP_HIT, best, projectile.damage,
		projectile.velocity.normalized()))
	return true
