extends RefCounted

## The ship escapes at the exit iris, not short of it (#1957, part 2 of #1946,
## RUN-3, RUN-4, ARC-1, ARC-2, MP-2). The exit is a sphere of the level's exit
## radius around the iris point set into the wall behind the start
## (`ExitIrisPoint`), small enough that a ship at the start does not escape and
## a ship at the ring does.

const LEVEL_DEFAULTS: String = "res://data/level_defaults.json"
const EXIT_IRIS: String = "res://data/gen/exit_iris.json"
## A room whose back wall is 3 m behind the start, as a generated level's is.
const ROOM_MIN: Vector3 = Vector3(-10, -10, -100)
const ROOM_MAX: Vector3 = Vector3(10, 10, 3)
## Where the iris sits for a ship at the origin facing -Z in that room.
const IRIS: Vector3 = Vector3(0, 0, 3)
const REACTOR_JSON: String = '{"position": [0, 0, -60], "radius": 2, "hull": 8,' \
	+ ' "meltdown_seconds": 5, "exit_radius": 2}'


func _sim(reactor_dead: bool) -> Sim:
	var sim: Sim = Sim.new(1957, 1, BoxBounds.new(ROOM_MIN, ROOM_MAX))
	sim.set_reactor(ReactorState.parse_json(REACTOR_JSON))
	if reactor_dead:
		sim.reactor.apply_damage(8.0)
	return sim


## Puts ship 0 at rest at `at` and steps one tick with no input.
func _one_tick_at(sim: Sim, at: Vector3) -> void:
	sim.ships[0].position = at
	sim.ships[0].velocity = Vector3.ZERO
	var input: Array[ShipInput] = [ShipInput.new()]
	sim.step(input)


func test_the_exit_is_the_iris_behind_the_start() -> String:
	var sim: Sim = _sim(false)
	if sim.exit_point(0) != IRIS:
		return "exit at %s, iris at %s" % [sim.exit_point(0), IRIS]
	var found: Vector3 = ExitIrisPoint.find(sim.walls, sim.start_positions[0], -sim.start_orientations[0].z)
	if sim.exit_point(0) != found:
		return "exit %s, ExitIrisPoint %s" % [sim.exit_point(0), found]
	return ""


func test_a_moved_start_moves_the_exit() -> String:
	var sim: Sim = _sim(false)
	var _first: Vector3 = sim.exit_point(0)
	sim.set_start_pose(0, Vector3(4, 0, -20), Basis(Vector3.UP, PI / 2.0))
	# Facing -X after a quarter turn about +Y, so the wall behind is at x = 10.
	if sim.exit_point(0) != Vector3(10, 0, -20):
		return "exit at %s after the start moved" % sim.exit_point(0)
	return ""


func test_in_open_space_the_exit_is_the_start() -> String:
	var sim: Sim = Sim.new(1957, 1)
	sim.set_start_pose(0, Vector3(1.2345, 2, 3), Basis.IDENTITY)
	if sim.exit_point(0) != Vector3(1.2345, 2, 3):
		return "exit at %s" % sim.exit_point(0)
	return ""


func test_a_ship_at_the_iris_before_the_reactor_dies_does_not_escape() -> String:
	var sim: Sim = _sim(false)
	_one_tick_at(sim, IRIS + Vector3(0, 0, -1.5))
	if sim.ships[0].escaped or sim.outcome() != ExitRule.Outcome.RUNNING:
		return "escaped with the reactor alive"
	return ""


func test_a_ship_at_the_ring_after_the_reactor_dies_escapes() -> String:
	var sim: Sim = _sim(true)
	_one_tick_at(sim, IRIS + Vector3(0.5, 0, -1.5))
	if not sim.ships[0].escaped or sim.outcome() != ExitRule.Outcome.ESCAPED:
		return "not escaped at %s" % sim.ships[0].position
	return ""


func test_a_ship_3_m_short_of_the_iris_after_the_reactor_dies_does_not_escape() -> String:
	var sim: Sim = _sim(true)
	_one_tick_at(sim, IRIS + Vector3(0, 0, -3))
	if sim.ships[0].escaped:
		return "escaped 3 m short of the iris, at the start"
	_one_tick_at(sim, IRIS + Vector3(2.5, 0, -0.5))
	if sim.ships[0].escaped:
		return "escaped 2.5 m to the side of the iris"
	return ""


func test_the_escape_path_ends_at_the_iris() -> String:
	var sim: Sim = _sim(false)
	sim.ships[0].position = Vector3(0, 0, -50)
	var length: int = EscapePath.longest_for_ships(sim)
	if length != 53000:
		return "escape path %d mm, want 53000 to the iris" % length
	return ""


## The shipped default radius holds the ship at the ring yet leaves the start,
## which the generator puts `start_distance_m` in front of the iris, outside.
func test_the_default_exit_radius_fits_between_the_ship_and_the_start() -> String:
	var defaults: LevelDefaults = LevelDefaults.parse_json(FileAccess.get_file_as_string(LEVEL_DEFAULTS))
	if defaults.error != "":
		return defaults.error
	var iris: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(EXIT_IRIS))
	var start_distance: float = float(iris["start_distance_m"])
	var radius: float = defaults.exit_radius_mm / float(RobotSpawn.SCALE)
	var ship_radius: float = ShipState.new().radius
	if radius <= ship_radius:
		return "exit radius %s m: a ship of %s m against the wall never reaches it" % [radius, ship_radius]
	if radius >= start_distance:
		return "exit radius %s m: a ship at the start, %s m out, would escape" % [radius, start_distance]
	return ""


func test_the_same_level_gives_the_same_exit() -> String:
	var a: Sim = _sim(true)
	var b: Sim = _sim(true)
	for sim: Sim in [a, b]:
		for i: int in 200:
			var input: Array[ShipInput] = [ShipInput.new(Vector3i(0, 0, 1000))]
			sim.step(input)
	if a.state_hash() != b.state_hash() or a.ships[0].escaped != b.ships[0].escaped:
		return "two runs differ"
	if not a.ships[0].escaped:
		return "flying back into the wall never escaped: at %s" % a.ships[0].position
	return ""
