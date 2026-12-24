extends RefCounted

## The level has the last word over a bump (#2743, FLT-3, GEN-5, ARC-2): of four
## ships thrown at each other in a small room with a tunnel off it, each one
## bumped ends the tick inside the walls and out of the lips, the reactor and
## the debris, and the same inputs give the same hashes. Seeds 5 and 7 are ones
## where a single pass (`ShipBump.SETTLE_PASSES`) would leave a ship inside.

const TICKS: int = 1500
const SEEDS: Array[int] = [1, 5, 7]
const SHIPS: int = 4
const SLACK: float = 0.001
const REACTOR: String = '{"position": [7, 3, 7], "radius": 1.5, "hull": 40, "meltdown_seconds": 300}'
const DEBRIS: String = '[{"position": [7, 2, 3], "radius": 1.2, "after_seconds": 0.02},' \
	+ ' {"position": [3, 6.5, 7], "size": [2, 1, 2], "after_seconds": 0.02}]'


## A room of 10 x 8 x 10 m with a 4 m tunnel off it, whose opening has lips.
static func _sim(run_seed: int, meltdown: bool) -> Sim:
	var boxes: Array[BoxBounds] = [BoxBounds.new(Vector3.ZERO, Vector3(10, 8, 10)),
		BoxBounds.new(Vector3(-20, 2, 3), Vector3(1, 6, 7))]
	var sim: Sim = Sim.new(run_seed, SHIPS)
	sim.set_walls(BoxUnion.new(boxes))
	sim.set_reactor(ReactorState.parse_json(REACTOR))
	sim.set_debris(MeltdownDebris.parse_json(DEBRIS))
	for i: int in SHIPS:
		sim.set_start_pose(i, Vector3(2.0 + 2.5 * (i % 2), 4.0, 2.0 + 2.5 * (i / 2)), Basis.IDENTITY)
		sim.ships[i].max_hull = 1.0e9
		sim.ships[i].hull = 1.0e9
	if meltdown:
		sim.reactor.apply_damage(1000.0)
	return sim


## Every ship thrusts at the next one, with a seeded wobble, so the four stay
## in a heap that rolls about the room and into its corners.
static func _inputs(sim: Sim, rng: RandomNumberGenerator) -> Array[ShipInput]:
	var inputs: Array[ShipInput] = []
	for i: int in SHIPS:
		var way: Vector3 = sim.ships[(i + 1) % SHIPS].position - sim.ships[i].position
		var wobble: Vector3 = Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1))
		inputs.append(ShipInput.from_floats((way.normalized() + wobble).limit_length(1.0), Vector3.ZERO, true))
	return inputs


## What `ship` ended the tick inside of, or "".
static func _inside(sim: Sim, ship: ShipState) -> String:
	if not sim.walls.holds(ship.position, ship.radius - SLACK):
		return "the walls"
	if not sim.reactor.destroyed and ship.position.distance_to(sim.reactor.position()) \
			< sim.reactor.radius() + ship.radius - SLACK:
		return "the reactor"
	for index: int in sim.lips.size():
		if _box_gap(ship, sim.lips.centre(index), sim.lips.half_size(index)) < -SLACK:
			return "a lip"
	for index: int in sim.debris.size():
		if not sim.debris.is_solid(index):
			continue
		var gap: float = _box_gap(ship, sim.debris.position(index), sim.debris.box_size(index) * 0.5) \
			if sim.debris.is_box(index) \
			else ship.position.distance_to(sim.debris.position(index)) - sim.debris.radius(index) - ship.radius
		if gap < -SLACK:
			return "debris %d" % index
	return ""


static func _box_gap(ship: ShipState, centre: Vector3, half: Vector3) -> float:
	var local: Vector3 = ship.position - centre
	return (local - local.clamp(-half, half)).length() - ship.radius


## The ships that bumped another on the last tick: a pair's two impacts follow
## each other, at one speed and in opposite directions.
static func _bumped(sim: Sim) -> Dictionary[int, bool]:
	var found: Dictionary[int, bool] = {}
	for i: int in range(1, sim.last_events.size()):
		var first: SimEvent = sim.last_events[i - 1]
		var second: SimEvent = sim.last_events[i]
		if first.kind == SimEvent.Kind.WALL_IMPACT and second.kind == SimEvent.Kind.WALL_IMPACT \
				and first.ship != second.ship and first.vector == -second.vector \
				and first.magnitude == second.magnitude:
			found[first.ship] = true
			found[second.ship] = true
	return found


## The rock and the reactor stand closer to the floor than a ship is wide, so a
## ship can fly itself into the wedge under them and end a tick a little inside,
## as in a solo run; only what a bump leaves behind is judged here.
func test_a_bumped_ship_ends_the_tick_inside_the_level_and_out_of_what_is_solid() -> String:
	var bumps: int = 0
	for meltdown: bool in [false, true]:
		for run_seed: int in SEEDS:
			var sim: Sim = _sim(run_seed, meltdown)
			var twin: Sim = _sim(run_seed, meltdown)
			var rng: RandomNumberGenerator = RandomNumberGenerator.new()
			rng.seed = run_seed
			for tick: int in TICKS:
				var inputs: Array[ShipInput] = _inputs(sim, rng)
				sim.step(inputs)
				twin.step(inputs)
				for i: int in _bumped(sim):
					bumps += 1
					var where: String = _inside(sim, sim.ships[i])
					if where != "":
						return "seed %d, meltdown %s, tick %d: a bump left ship %d inside %s at %s" % [
							run_seed, meltdown, tick, i, where, sim.ships[i].position]
			if sim.state_hash() != twin.state_hash():
				return "the same inputs gave two hashes with seed %d" % run_seed
	return "" if bumps > 500 else "only %d bumps, so this proves little" % bumps
