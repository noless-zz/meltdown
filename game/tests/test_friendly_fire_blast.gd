extends RefCounted

## Friendly fire's blasts (#2932, CMB-1): a blast weapon hurts the teammates in
## its radius by the same rule as a direct hit, once each, never the ship that
## fired it, not through walls, and not at all with the rule off. Homing shots
## and aim assist still seek robots only.

const DAMAGE: float = 5.0
const BLAST_M: float = 6.0
## Where the blast shot ends: the wall it bursts on.
const WALL_Z: float = -30.0


func _sim(ships: int, on: bool) -> Sim:
	var sim: Sim = Sim.new(1, ships, BoxBounds.new(Vector3(-50.0, -50.0, WALL_Z), Vector3(50.0, 50.0, 50.0)))
	for i: int in ships:
		sim.ships[i].position = Vector3(-40.0 + 10.0 * i, 0.0, 40.0)
	if on:
		FriendlyFire.install(sim, FriendlyFire.new())
	return sim


## Lets a blast shot of ship 0 fly into the end wall at x = 0 in one tick.
func _burst(sim: Sim, blast_radius: float = BLAST_M) -> Array[SimEvent]:
	var shot: Projectile = Projectile.new(Vector3(0.0, 0.0, WALL_Z + 10.0),
		Vector3(0.0, 0.0, -1200.0), 0, 60, DAMAGE)
	shot.blast_radius = blast_radius
	sim.projectiles.append(shot)
	var events: Array[SimEvent] = []
	ProjectileHits.advance(sim, events, {})
	return events


func _hit_ships(events: Array[SimEvent]) -> Array[int]:
	var ships: Array[int] = []
	for event: SimEvent in events:
		if event.kind == SimEvent.Kind.SHIP_HIT:
			ships.append(event.ship)
	return ships


func test_a_blast_hurts_teammates_in_reach_but_not_the_shooter() -> String:
	for on: bool in [true, false]:
		var sim: Sim = _sim(6, on)
		var beside: Vector3 = Vector3(0.0, 0.0, WALL_Z + 1.5)
		sim.ships[0].position = beside + Vector3(0.0, 4.0, 0.0)
		sim.ships[1].position = beside + Vector3(4.0, 0.0, 0.0)
		sim.ships[2].position = beside + Vector3(-4.0, 0.0, 0.0)
		sim.ships[3].position = beside + Vector3(0.0, -4.0, 0.0)
		sim.ships[3].escaped = true
		sim.ships[4].position = beside + Vector3(3.0, 3.0, 0.0)
		sim.ships[4].hull = 0.0
		sim.ships[5].position = beside + Vector3(BLAST_M + sim.ships[5].radius + 1.0, 0.0, 0.0)
		var events: Array[SimEvent] = _burst(sim)
		var expected: Array[int] = []
		if on:
			expected = [1, 2]
		if _hit_ships(events) != expected:
			return "friendly fire %s: the blast hit ships %s" % [on, _hit_ships(events)]
		if on and (events[0].magnitude != DAMAGE or events[0].vector.x <= 0.0 \
				or not is_equal_approx(sim.ships[1].shield, sim.ships[1].max_shield - DAMAGE)):
			return "ship 1's hit is %s, its shield %s" % [events[0], sim.ships[1].shield]
	return ""


func test_a_ship_hit_directly_is_not_hurt_again_by_the_blast() -> String:
	var sim: Sim = _sim(3, true)
	sim.ships[2].position = Vector3(0.0, 0.0, WALL_Z + 5.0)
	sim.ships[1].position = Vector3(4.0, 0.0, WALL_Z + 6.0)
	var ships: Array[int] = _hit_ships(_burst(sim))
	var expected: Array[int] = [2, 1]
	if ships != expected:
		return "expected the direct hit on 2, then the blast on 1, got %s" % [ships]
	return ""


func test_a_blast_does_not_reach_a_ship_behind_a_wall() -> String:
	var boxes: Array[BoxBounds] = [
		BoxBounds.new(Vector3(-5.0, -5.0, WALL_Z), Vector3(5.0, 5.0, 50.0)),
		BoxBounds.new(Vector3(-5.0, 5.0, 40.0), Vector3(5.0, 15.0, 50.0)),
		BoxBounds.new(Vector3(-5.0, 6.0, WALL_Z), Vector3(5.0, 15.0, 41.0))]
	var sim: Sim = Sim.new(1, 2)
	sim.set_walls(BoxUnion.new(boxes))
	FriendlyFire.install(sim, FriendlyFire.new())
	sim.ships[1].position = Vector3(0.0, 7.0, WALL_Z + 1.5)
	if not _hit_ships(_burst(sim, BLAST_M * 2.0)).is_empty():
		return "the blast went through the wall"
	return ""


func test_homing_and_aim_assist_do_not_seek_teammates() -> String:
	var sim: Sim = _sim(2, true)
	sim.ships[1].position = Vector3(2.0, 0.0, -20.0)
	var shot: Projectile = Projectile.new(Vector3.ZERO, Vector3(0.0, 0.0, -40.0), 0, 60, DAMAGE)
	shot.seek_turn_rate = 180.0
	shot.seek_cone_degrees = 45.0
	SecondaryShots.steer(sim, shot)
	if shot.velocity != Vector3(0.0, 0.0, -40.0):
		return "a homing shot turned to %s" % shot.velocity
	sim.ships[0].position = Vector3.ZERO
	sim.ships[0].utility_slots = [ShipLoadout.AIM_ASSIST_MODULE]
	sim.ships[0].primary_slots[0] = WeaponDef.parse_json(
		FileAccess.get_file_as_string("res://data/weapons/pulse_cannon.json"))
	ProjectileHits.fire(sim, 0, true)
	if sim.projectiles.size() != 1 or not is_zero_approx(sim.projectiles[0].velocity.x):
		return "aim assist bent the shot towards the teammate"
	return ""
