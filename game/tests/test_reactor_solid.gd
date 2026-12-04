extends RefCounted

## An intact reactor is solid to ships (#1802, FLT-3, RUN-2, ARC-1, ARC-2): a
## ship flown into it bounces off as off solid debris, takes the wall damage and
## reports a WALL_IMPACT; a destroyed reactor lets ships through, so its wreck
## never blocks the escape route; and the same seed and inputs give the same run.

## A reactor 10 m ahead of a ship at the origin, along -Z.
const AHEAD: String = '{"position": [0, 0, -10], "radius": 2.5, "hull": 40, "meltdown_seconds": 90}'
const TICKS: int = 120
## Full forward thrust, ship space -Z.
const FORWARD: Vector3i = Vector3i(0, 0, -ShipInput.SCALE)


func _sim() -> Sim:
	var sim: Sim = Sim.new(1802, 1)
	sim.ships[0].shield_recharge = 0.0
	sim.set_reactor(ReactorState.parse_json(AHEAD))
	return sim


func _reach(sim: Sim) -> float:
	return sim.reactor.radius() + sim.ships[0].radius


func _gap(sim: Sim) -> float:
	return sim.ships[0].position.distance_to(sim.reactor.position()) - _reach(sim)


## Thrusts at the reactor for `TICKS`. Returns the WALL_IMPACT events seen, and
## appends to `inside` each tick the ship ended overlapping the reactor.
func _fly(sim: Sim, inside: Array[int]) -> Array[SimEvent]:
	var impacts: Array[SimEvent] = []
	for i: int in TICKS:
		sim.step([ShipInput.new(FORWARD)] as Array[ShipInput])
		if _gap(sim) < -0.0001:
			inside.append(i)
		for event: SimEvent in sim.last_events:
			if event.kind == SimEvent.Kind.WALL_IMPACT:
				impacts.append(event)
	return impacts


func test_a_ship_flown_at_an_intact_reactor_bounces_off() -> String:
	var sim: Sim = _sim()
	var inside: Array[int] = []
	var impacts: Array[SimEvent] = _fly(sim, inside)
	if not inside.is_empty():
		return "the ship ended %d ticks inside the reactor, first on tick %d" % [inside.size(), inside[0]]
	if impacts.is_empty():
		return "no WALL_IMPACT event; ship at %s" % sim.ships[0].position
	if not impacts[0].vector.is_equal_approx(Vector3.BACK):
		return "first impact normal %s, expected the reactor's face %s" % [impacts[0].vector, Vector3.BACK]
	if sim.ships[0].position.z < -10.0:
		return "the ship got past the reactor to %s" % sim.ships[0].position
	return ""


## Bounces back, not stopped dead, and hurt as by a wall at that speed.
func test_the_bounce_reverses_the_ship_and_deals_wall_damage() -> String:
	var sim: Sim = _sim()
	var ship: ShipState = sim.ships[0]
	ship.position = Vector3(0, 0, -6.0)
	ship.velocity = Vector3(0, 0, -20.0)
	var hit: bool = false
	for i: int in 10:
		sim.step([ShipInput.new()] as Array[ShipInput])
		for event: SimEvent in sim.last_events:
			hit = hit or event.kind == SimEvent.Kind.WALL_IMPACT
		if hit:
			break
	if not hit:
		return "no WALL_IMPACT at 20 m/s"
	if ship.velocity.z <= 0.0:
		return "not bounced back: velocity %s" % ship.velocity
	if ship.shield >= ship.max_shield and ship.hull >= ship.max_hull:
		return "a 20 m/s hit dealt no damage"
	if sim.reactor.hull != 40.0:
		return "ramming hurt the reactor: hull %s" % sim.reactor.hull
	return ""


## A glancing pass slides off the surface, still moving forward: never stopped dead.
func test_a_glancing_hit_keeps_the_forward_speed() -> String:
	var sim: Sim = _sim()
	var ship: ShipState = sim.ships[0]
	ship.position = Vector3(2.5, 0, -6.0)
	ship.velocity = Vector3(0, 0, -10.0)
	for i: int in 60:
		sim.step([ShipInput.new()] as Array[ShipInput])
		if _gap(sim) < -0.0001:
			return "ended inside the reactor on tick %d" % i
		for event: SimEvent in sim.last_events:
			if event.kind == SimEvent.Kind.WALL_IMPACT:
				if ship.velocity.z >= 0.0 or ship.velocity.length() < 3.0:
					return "a glancing hit nearly stopped the ship: velocity %s" % ship.velocity
				if ship.velocity.x <= 0.0:
					return "a glancing hit on the right side sent the ship %s" % ship.velocity
				return ""
	return "no glancing hit; ship at %s" % ship.position


func test_a_destroyed_reactor_lets_ships_through() -> String:
	var sim: Sim = _sim()
	# The first tick fixes the start, and so the exit sphere, at the origin.
	sim.step([ShipInput.new()] as Array[ShipInput])
	sim.reactor.apply_damage(40.0)
	if not sim.reactor.destroyed:
		return "the reactor did not die"
	# Clear of the exit sphere, so the ship has not escaped (an escaped ship is
	# parked), and coasting through the wreck.
	var ship: ShipState = sim.ships[0]
	ship.position = Vector3(0, 0, -5.0)
	ship.velocity = Vector3(0, 0, -20.0)
	for i: int in 30:
		sim.step([ShipInput.new()] as Array[ShipInput])
		for event: SimEvent in sim.last_events:
			if event.kind == SimEvent.Kind.WALL_IMPACT:
				return "a WALL_IMPACT off a destroyed reactor on tick %d" % i
	# Past the centre: an intact reactor holds it out at radius plus ship radius.
	if ship.position.z > -10.0:
		return "the ship did not pass the wreck: %s" % sim.ships[0].position
	return ""


func test_no_reactor_and_a_ship_clear_of_it_are_untouched() -> String:
	var sim: Sim = _sim()
	var ship: ShipState = sim.ships[0]
	ship.position = Vector3(0, 0, -6.0)
	ship.velocity = Vector3(0, 1, 0)
	var impact: Vector3 = ShipContact.reactor_impact(sim.reactor, ship)
	if impact != Vector3.ZERO or ship.position != Vector3(0, 0, -6.0):
		return "a ship clear of the reactor was moved to %s" % ship.position
	return ""


func test_same_seed_and_inputs_give_the_same_run() -> String:
	var first: Sim = _sim()
	var second: Sim = _sim()
	var inside: Array[int] = []
	_fly(first, inside)
	_fly(second, inside)
	if first.state_hash() != second.state_hash():
		return "hashes differ: %d vs %d" % [first.state_hash(), second.state_hash()]
	if first.ships[0].position != second.ships[0].position:
		return "positions differ: %s vs %s" % [first.ships[0].position, second.ships[0].position]
	return ""
