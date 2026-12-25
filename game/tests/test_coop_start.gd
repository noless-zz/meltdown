extends RefCounted

## Every co-op ship starts clear of the walls and of the others (#3027, MP-1,
## GEN-3, FLT-3): with nobody touching a control nothing moves them. The fourth
## ship used to start with its middle on the wall of a 10 m wide start room and
## was thrown against the second.

const LAST_SEED: int = 200
const IDLE_TICKS: int = 60
## The least air between two hulls at the start, in metres.
const LEAST_GAP: float = 0.25
## Level seeds with a 10 m wide start room, where the fourth ship was pushed.
const NARROW_SEEDS: Array[int] = [8, 11, 21, 22, 25]


func test_four_idle_ships_stay_where_they_start_on_every_level() -> String:
	var pushed: Array[String] = []
	for level_seed: int in range(1, LAST_SEED + 1):
		var problem: String = _idle_flight(level_seed)
		if problem != "":
			pushed.append("seed %d: %s" % [level_seed, problem])
	return "" if pushed.is_empty() else "%d of %d levels: %s" % [pushed.size(), LAST_SEED, pushed.slice(0, 5)]


func test_two_three_and_four_ships_start_clear_and_facing_the_same_way() -> String:
	for level_seed: int in NARROW_SEEDS:
		var solo: Sim = _sim(level_seed, 1)
		for players: int in range(2, ServerOptions.MAX_PLAYERS + 1):
			var sim: Sim = _sim(level_seed, players)
			if solo == null or sim == null or sim.ships.size() != players:
				return "seed %d has no level for %d ships" % [level_seed, players]
			var problem: String = _placed_badly(sim)
			if problem == "" and sim.ships[0].position != solo.ships[0].position:
				problem = "ship 0 does not start where a solo ship does"
			for ship: ShipState in sim.ships:
				if ship.orientation != solo.ships[0].orientation:
					problem = "a ship does not face the level's start direction"
			if problem != "":
				return "seed %d with %d ships: %s" % [level_seed, players, problem]
	return ""


## Starts four ships on `level_seed`'s level and leaves the controls alone. A
## robot's shot is no fault here, so damage is not looked at: a wall or another
## ship hurts only with a WALL_IMPACT.
static func _idle_flight(level_seed: int) -> String:
	var sim: Sim = _sim(level_seed, ServerOptions.MAX_PLAYERS)
	if sim == null:
		return "no level"
	var problem: String = _placed_badly(sim)
	if problem != "":
		return problem
	var starts: Array[Vector3] = []
	var inputs: Array[ShipInput] = []
	for ship: ShipState in sim.ships:
		starts.append(ship.position)
		inputs.append(ShipInput.new())
	for tick: int in IDLE_TICKS:
		sim.step(inputs)
		for event: SimEvent in sim.last_events:
			if event.kind == SimEvent.Kind.WALL_IMPACT:
				return "ship %d hit something on tick %d" % [event.ship, tick]
		for ship: int in starts.size():
			if sim.ships[ship].position != starts[ship]:
				return "ship %d was moved %.2f m on tick %d" % [ship,
					sim.ships[ship].position.distance_to(starts[ship]), tick]
	return ""


## What is wrong with where the ships of `sim` start, or empty.
static func _placed_badly(sim: Sim) -> String:
	for a: int in sim.ships.size():
		var ship: ShipState = sim.ships[a]
		if not sim.walls.holds(ship.position, ship.radius):
			return "ship %d's hull starts in a wall" % a
		for b: int in a:
			var gap: float = ship.position.distance_to(sim.ships[b].position) - ship.radius - sim.ships[b].radius
			if gap < LEAST_GAP:
				return "ships %d and %d start %.2f m apart" % [b, a, gap]
	return ""


static func _sim(level_seed: int, players: int) -> Sim:
	var header: Replay = ServerMain.header_for(level_seed, players)
	return null if header == null else header.run()
