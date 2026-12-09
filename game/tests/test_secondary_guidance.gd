extends RefCounted

## Guided secondaries and the blast (#1553, part 2 of #1543; CMB-1, ARC-2,
## ARC-4): a guided shot turns only towards a robot in its cone that it can
## see, and a blast hurts robots near the hit and not through walls. Split
## from `test_secondary_weapons.gd` (#2027), whose helpers it uses.

const Weapons := preload("res://tests/test_secondary_weapons.gd")


## A guided shot fired along -z bends towards a robot inside its cone.
func test_a_guided_shot_turns_towards_a_robot_in_its_cone() -> String:
	var sim: Sim = Weapons._armed(Weapons._weapon(Weapons.SEEKER))
	sim.spawn_robot(Weapons._drone(), Vector3(6.0, 0.0, -30.0), Basis.IDENTITY)
	Weapons._step(sim, true)
	var shot: Projectile = sim.projectiles[0]
	var start: Vector3 = shot.velocity
	for tick: int in 10:
		Weapons._step(sim, false)
		if sim.projectiles.is_empty():
			return "the shot ended early"
	var now: Vector3 = sim.projectiles[0].velocity
	if now.x <= 0.0 or absf(now.length() - start.length()) > 0.001:
		return "velocity went from %s to %s" % [start, now]
	var turned: float = rad_to_deg(start.angle_to(now))
	if turned > Weapons._weapon(Weapons.SEEKER).seek_turn_rate * 11.0 / 60.0 + 0.01:
		return "turned %.2f degrees, faster than its rate" % turned
	return ""


func test_a_guided_shot_ignores_a_robot_outside_its_cone() -> String:
	var sim: Sim = Weapons._armed(Weapons._weapon(Weapons.SEEKER))
	# 60 degrees off the nose, the cone is 40.
	sim.spawn_robot(Weapons._drone(), Vector3(17.3, 0.0, -10.0), Basis.IDENTITY)
	Weapons._step(sim, true)
	for tick: int in 10:
		Weapons._step(sim, false)
	var velocity: Vector3 = sim.projectiles[0].velocity
	if absf(velocity.x) > 0.0001 or absf(velocity.y) > 0.0001:
		return "the shot turned to %s" % velocity
	return ""


## The robot sits in a side room the shot can only see through a wall: the
## shot keeps straight and the wall still stops it.
func test_a_guided_shot_never_seeks_through_a_wall() -> String:
	var corridor: BoxBounds = BoxBounds.new(Vector3(-2.0, -2.0, -40.0), Vector3(2.0, 2.0, 2.0))
	var side: BoxBounds = BoxBounds.new(Vector3(4.0, -2.0, -40.0), Vector3(20.0, 2.0, -20.0))
	var boxes: Array[BoxBounds] = [corridor, side]
	var sim: Sim = Sim.new(3, 1, null)
	sim.set_walls(BoxUnion.new(boxes))
	sim.ships[0].secondary_slots[0] = Weapons._weapon(Weapons.SEEKER)
	sim.ships[0].secondary.fill(sim.ships[0].secondary_slots)
	sim.spawn_robot(Weapons._drone(), Vector3(8.0, 0.0, -25.0), Basis.IDENTITY)
	if SecondaryShots.target_of(sim, Vector3.ZERO, Vector3.FORWARD, 40.0) != null:
		return "a robot behind a wall was taken as the target"
	Weapons._step(sim, true)
	for tick: int in 40:
		Weapons._step(sim, false)
		for projectile: Projectile in sim.projectiles:
			if absf(projectile.velocity.x) > 0.0001:
				return "the shot turned towards the walled-off robot"
			if absf(projectile.position.x) > 2.0:
				return "the shot left the corridor at %s" % projectile.position
	if sim.robots[0].hull < sim.robots[0].def.hull:
		return "the walled-off robot was hit"
	return ""


func test_a_blast_hurts_robots_near_the_hit_and_not_through_walls() -> String:
	var sim: Sim = Weapons._armed(Weapons._weapon(Weapons.BREAKER))
	sim.spawn_robot(Weapons._drone(), Vector3(0.0, 0.0, -10.0), Basis.IDENTITY)
	sim.spawn_robot(Weapons._drone(), Vector3(2.0, 0.0, -10.0), Basis.IDENTITY)
	sim.spawn_robot(Weapons._drone(), Vector3(9.0, 0.0, -10.0), Basis.IDENTITY)
	Weapons._step(sim, true)
	var hits: int = 0
	for tick: int in 20:
		Weapons._step(sim, false)
		for event: SimEvent in sim.last_events:
			if event.kind == SimEvent.Kind.ROBOT_HIT:
				hits += 1
	if hits != 2 or sim.robots.size() != 1 or sim.robots[0].position.x != 9.0:
		return "%d hits, robots left %s" % [hits, sim.robots.map(func(r: RobotState) -> Vector3: return r.position)]
	return ""
