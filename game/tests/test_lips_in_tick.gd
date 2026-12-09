extends RefCounted

## The solid lips in the simulation's tick (#1894, FLT-3, MP-2, ARC-1, ARC-2):
## `SimRules.set_walls` builds them from the walls, `ShipContact` keeps ships
## out of them and `ProjectileHits` stops ship and robot shots on them.


## A 10 m room with a 4 m square tunnel joining its x = 0 wall, overlapping it
## by 3 m: the hole is y 2..6, z 3..7, so the lips are x -0.6..0 and 0.3 m
## into the hole (as in `test_level_lips.gd`).
func _room_and_tunnel() -> BoxUnion:
	var boxes: Array[BoxBounds] = [BoxBounds.new(Vector3.ZERO, Vector3(10, 8, 10)),
		BoxBounds.new(Vector3(-6, 2, 3), Vector3(3, 6, 7))]
	return BoxUnion.new(boxes)


func _sim() -> Sim:
	var sim: Sim = Sim.new(1894, 1)
	sim.set_walls(_room_and_tunnel())
	sim.ships[0].position = Vector3(8, 6, 8)
	return sim


func _idle() -> Array[ShipInput]:
	return [ShipInput.new()]


## How far the ship's surface is from the nearest lip; negative when it overlaps.
func _clearance(lips: LevelLips, ship: ShipState) -> float:
	var nearest: float = INF
	for index: int in lips.size():
		var local: Vector3 = ship.position - lips.centre(index)
		var half: Vector3 = lips.half_size(index)
		nearest = minf(nearest, (local - local.clamp(-half, half)).length() - ship.radius)
	return nearest


func test_the_sim_builds_the_lips_from_its_walls() -> String:
	var sim: Sim = _sim()
	if sim.lips.size() != 4:
		return "the sim has %d lips" % sim.lips.size()
	var open: Sim = Sim.new(1, 1)
	if open.lips.size() != 0:
		return "open space has lips"
	return ""


## A ship shot at the lip stops on its face; one through the middle of the
## opening flies on into the tunnel (AC 1).
func test_a_ship_shot_at_the_lip_is_stopped_and_one_through_the_opening_is_not() -> String:
	for aim: Vector3 in [Vector3(5, 2.15, 5), Vector3(5, 4, 3.1), Vector3(5, 4, 5)]:
		var sim: Sim = _sim()
		sim.projectiles.append(Projectile.new(aim, Vector3(-120, 0, 0), 0, 60, 8.0))
		var deepest: float = INF
		for i: int in 8:
			sim.step(_idle())
			for projectile: Projectile in sim.projectiles:
				deepest = minf(deepest, projectile.position.x)
		var through: bool = aim.y == 4.0 and aim.z == 5.0
		if through and deepest > -2.0:
			return "a shot through the middle of the opening got only to x %s" % deepest
		if not through and (deepest < 0.0 or not sim.projectiles.is_empty()):
			return "a shot at the lip from %s got to x %s" % [aim, deepest]
	return ""


func test_robot_shots_stop_on_the_lip_too() -> String:
	var sim: Sim = _sim()
	sim.projectiles.append(Projectile.new(Vector3(-4, 4, 3.1), Vector3(120, 0, 0),
		Projectile.robot_owner(0), 60, 8.0))
	var furthest: float = -INF
	for i: int in 8:
		sim.step(_idle())
		for projectile: Projectile in sim.projectiles:
			furthest = maxf(furthest, projectile.position.x)
	if furthest > -0.6 or not sim.projectiles.is_empty():
		return "a robot shot at the lip got to x %s" % furthest
	return ""


## A ship that fits the bare tunnel but not past the lip strikes the lip's
## edge: a wall impact, wall damage, knocked back and aside, never inside (AC
## 1). One through the middle flies on unhurt.
func test_a_ship_flown_into_the_lip_strikes_it_and_one_through_the_middle_does_not() -> String:
	var sim: Sim = _sim()
	var ship: ShipState = sim.ships[0]
	ship.position = Vector3(3, 4, 4.1)
	ship.velocity = Vector3(-20, 0, 0)
	var hit: bool = false
	var after_hit: Vector3 = Vector3.ZERO
	for i: int in 30:
		sim.step(_idle())
		if _clearance(sim.lips, ship) < -0.0001:
			return "inside a lip on tick %d at %s" % [i, ship.position]
		for event: SimEvent in sim.last_events:
			if event.kind == SimEvent.Kind.WALL_IMPACT and not hit:
				hit = true
				after_hit = ship.velocity
	if not hit or after_hit.x < -12.0 or after_hit.z <= 0.0:
		return "the lip's edge did not knock the ship back and aside: %s, impact %s" % [after_hit, hit]
	if ship.shield >= ship.max_shield:
		return "a 20 m/s hit on the lip dealt no damage"
	var clear: Sim = _sim()
	clear.ships[0].position = Vector3(3, 4, 5)
	clear.ships[0].velocity = Vector3(-20, 0, 0)
	for i: int in 20:
		clear.step(_idle())
	if clear.ships[0].position.x > -0.6 or clear.ships[0].shield < clear.ships[0].max_shield:
		return "a ship through the middle stopped at %s" % clear.ships[0].position
	return ""


## Same walls and inputs, same hash (ARC-2): the lips add nothing random.
func test_two_runs_into_the_lip_hash_alike() -> String:
	var hashes: Array[int] = []
	for run: int in 2:
		var sim: Sim = _sim()
		sim.ships[0].position = Vector3(3, 4, 4.1)
		sim.ships[0].velocity = Vector3(-20, 0.3, 0)
		sim.projectiles.append(Projectile.new(Vector3(5, 2.15, 5), Vector3(-120, 0, 0), 0, 60, 8.0))
		for i: int in 20:
			sim.step(_idle())
		hashes.append(sim.state_hash())
	if hashes[0] != hashes[1]:
		return "hashes %s" % hashes
	return ""
