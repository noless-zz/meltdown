class_name SecondaryShots
extends RefCounted

## What a secondary shot does in flight besides flying straight (#1553, CMB-1):
## a guided shot turns towards a robot, and a blast shot damages the robots
## around where it bursts. `ProjectileHits.advance` calls both; a shot with
## neither set never reaches them, so every other shot flies as before.

## A blast starts this far back along the shot's path from where it burst, so
## a shot stopped exactly on a wall still sees the open side of it.
const BLAST_BACKOFF_M: float = 0.05


## Turns `projectile`'s velocity towards its target by at most its turn rate
## for one tick, keeping its speed. The target is the nearest live robot
## (lowest index on a tie) within its seek cone with a clear line from the
## shot through open space (`LineOfSight`), so a robot behind a wall is never
## sought. With no such robot it flies straight on.
static func steer(sim: Sim, projectile: Projectile) -> void:
	var speed: float = projectile.velocity.length()
	if speed == 0.0:
		return
	var heading: Vector3 = projectile.velocity / speed
	var target: RobotState = target_of(sim, projectile.position, heading, projectile.seek_cone_degrees)
	if target == null:
		return
	var wanted: Vector3 = (target.position - projectile.position).normalized()
	var angle: float = heading.angle_to(wanted)
	var step: float = deg_to_rad(projectile.seek_turn_rate) * ShipState.TICK_DT
	if angle <= step:
		projectile.velocity = wanted * speed
		return
	var axis: Vector3 = heading.cross(wanted).normalized()
	projectile.velocity = heading.rotated(axis, step) * speed


## The robot a shot at `from` heading along unit `heading` seeks within
## `cone_degrees` of it, or null; see `steer`.
static func target_of(sim: Sim, from: Vector3, heading: Vector3, cone_degrees: float) -> RobotState:
	var cone: float = deg_to_rad(cone_degrees)
	var best: RobotState = null
	var best_distance: float = INF
	for robot: RobotState in sim.robots:
		if not robot.is_alive():
			continue
		var offset: Vector3 = robot.position - from
		var distance: float = offset.length_squared()
		if distance == 0.0 or distance >= best_distance:
			continue
		if heading.angle_to(offset) > cone:
			continue
		if not LineOfSight.clear(sim.walls, from, robot.position):
			continue
		best = robot
		best_distance = distance
	return best


## Deals `projectile`'s damage to every live robot other than the target `skip`
## it hit (as `ProjectileHits` numbers targets) whose sphere comes within its blast radius of
## `point`, where it burst, with a clear line from there to the robot's centre:
## the blast does not reach through walls. Robots in index order; their hits
## and kills go to `hit_events` and `killers` as a direct hit's do. The
## reactor takes nothing from a blast. Ships do only with friendly fire on, by
## the same rule and after the robots, in index order; never the ship that fired.
static func blast(sim: Sim, projectile: Projectile, point: Vector3, skip: int,
		hit_events: Array[SimEvent], killers: Dictionary) -> void:
	var back: Vector3 = projectile.velocity.normalized() * BLAST_BACKOFF_M
	var centre: Vector3 = point - back
	for r: int in sim.robots.size():
		var robot: RobotState = sim.robots[r]
		if r == skip or not robot.is_alive():
			continue
		if centre.distance_to(robot.position) - robot.def.radius > projectile.blast_radius:
			continue
		if not LineOfSight.clear(sim.walls, centre, robot.position):
			continue
		robot.apply_damage(projectile.damage)
		var direction: Vector3 = robot.position - centre
		hit_events.append(SimEvent.new(SimEvent.Kind.ROBOT_HIT, projectile.owner_index,
			projectile.damage, direction.normalized() if direction != Vector3.ZERO else Vector3.ZERO))
		if not robot.is_alive():
			hit_events.append(SimEvent.new(SimEvent.Kind.ROBOT_DESTROYED, projectile.owner_index))
			killers[r] = projectile.owner_index
	var rule: FriendlyFire = sim.rules.friendly_fire
	if rule == null:
		return
	for i: int in sim.ships.size():
		if skip == ProjectileHits.ship_target(i) or not FriendlyFire.can_hit(sim, projectile.owner_index, i):
			continue
		var ship: ShipState = sim.ships[i]
		if centre.distance_to(ship.position) - ship.radius > projectile.blast_radius:
			continue
		if not LineOfSight.clear(sim.walls, centre, ship.position):
			continue
		rule.hurt(sim, projectile, i, (ship.position - centre).normalized(), hit_events)
