extends RefCounted

## The seed sweep's debris route check (#440, #513, RUN-4), the base script of
## `seed_sweep.gd`. It lives apart so `seed_sweep.gd` stays under the 300-line
## limit (issue #2129); callers keep reaching every name through `SeedSweep`.

## The `by_check` key for levels whose debris closed the way out (#440, RUN-4).
const DEBRIS_ROUTE: String = "debris_route"


## RUN-4's promise on one level (#440): the meltdown with a ship of `radius`
## at the reactor and every box explored, each tick an entry falls due run
## through `DebrisRouteGuard` in fall order. After every such tick the start
## must still be reachable from the reactor; the first time it is not, the
## message, under `DEBRIS_ROUTE`, is returned. `held` gets the number of
## entries the guard held back. With `guarded` false the entries fall without
## the guard, so a test can show the check catches debris that closes the way out.
##
## With the guard this gives what `debris_route_flown` gives, without flying
## the meltdown (#513): it was half of the 1,000-seed sweep's time. The guard
## keeps the one ship's route whenever it has one, so the way out only closes
## when the start was never reachable from the reactor, on the first tick an
## entry falls, with nothing held; otherwise the guard holds what
## `DebrisEscape.held_by_guard` holds. `test_seed_sweep_debris.gd` compares the
## two over seeds 0..199. With the guard, `held_flags` gets whether each entry
## was held, for the counts by kind (#887); it stays empty when nothing was.
static func debris_route(level: LevelDef, radius: float, held: Array[int],
		guarded: bool = true, held_flags: Array[bool] = []) -> String:
	if not guarded:
		return debris_route_flown(level, radius, held, false)
	var debris: MeltdownDebris = level.debris
	var graph: OpeningGraph = OpeningGraph.new(level, radius)
	var open: Array[bool] = []
	open.resize(graph.opening_count())
	open.fill(false)
	if debris.size() > 0 and not graph.connected(open):
		held.append(0)
		var first: int = debris.after_ticks[0]
		for ticks: int in debris.after_ticks:
			first = mini(first, ticks)
		return _closed(first)
	var count: int = 0
	var flags: Array[bool] = DebrisEscape.held_by_guard(level, debris, radius)
	for flag: bool in flags:
		if flag:
			count += 1
	held.append(count)
	held_flags.append_array(flags)
	return ""


## `debris_route` by flying the meltdown: each tick an entry falls due on is
## run through `DebrisRouteGuard` (or, with `guarded` false, only
## `MeltdownDebris.advance`), jumping the clock between them, as
## `test_generated_debris.gd` does, and the route is looked for after each.
static func debris_route_flown(level: LevelDef, radius: float, held: Array[int],
		guarded: bool = true) -> String:
	var sim: Sim = Sim.new(0, 1)
	sim.set_walls(level.union)
	sim.set_start_pose(0, level.start_position(), RobotSpawn.facing_basis(level.start_facing_mm))
	sim.ships[0].radius = radius
	sim.ships[0].position = level.reactor.position()
	var reactor: ReactorState = level.reactor.fresh_copy()
	reactor.destroyed = true
	sim.set_reactor(reactor)
	sim.set_debris(level.debris.fresh_copy())
	var due: Array[int] = []
	for ticks: int in sim.debris.after_ticks:
		if not due.has(ticks):
			due.append(ticks)
	due.sort()
	var all: Array[int] = []
	for box: int in level.union.boxes.size():
		all.append(box)
	var events: Array[SimEvent] = []
	var closed: String = ""
	for ticks: int in due:
		sim.debris.elapsed_ticks = ticks - 1
		if guarded:
			DebrisRouteGuard.advance(sim, events)
		else:
			sim.debris.advance(sim.reactor)
		var route: KnownRoute = KnownRoute.find(level.union, all, level.reactor.position(),
				ExitIrisPoint.of_level(level), sim.debris, radius, sim.lips)
		if route.length_mm == EscapePath.UNREACHABLE:
			closed = _closed(ticks)
			break
	var count: int = 0
	for index: int in sim.debris.size():
		if sim.debris.is_skipped(index):
			count += 1
	held.append(count)
	return closed


static func _closed(ticks: int) -> String:
	return "%s: debris falling %d ticks into the meltdown closed every route from the reactor to the start" \
			% [DEBRIS_ROUTE, ticks]
