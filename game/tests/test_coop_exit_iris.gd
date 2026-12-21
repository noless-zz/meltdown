extends RefCounted

## Every ship escapes through the level's one iris (#2741, RUN-3, MP-1,
## ARC-2). Co-op starts the other ships beside ship 0 (`CoopStart`), and each
## used to escape behind its own start, so a joiner's exit sat 2.5 m off the
## middle of the iris it could see. The room matches `test_exit_at_iris.gd`:
## the iris is 3 m behind a start at the origin facing -Z.

const ROOM_MIN: Vector3 = Vector3(-10, -10, -100)
const ROOM_MAX: Vector3 = Vector3(10, 10, 3)
const IRIS: Vector3 = Vector3(0, 0, 3)
const REACTOR_JSON: String = '{"position": [0, 0, -60], "radius": 2, "hull": 8,' \
	+ ' "meltdown_seconds": 5, "exit_radius": 2}'


## Two ships started as co-op starts them: ship 1 `CoopStart.SPACING` to the
## right of ship 0, facing the same way. The reactor is dead when `dead`.
static func _sim(dead: bool) -> Sim:
	var sim: Sim = Sim.new(2741, 2, BoxBounds.new(ROOM_MIN, ROOM_MAX))
	sim.set_start_pose(0, Vector3.ZERO, Basis.IDENTITY)
	sim.set_start_pose(1, Vector3(CoopStart.offset(1), 0.0, 0.0), Basis.IDENTITY)
	sim.set_reactor(ReactorState.parse_json(REACTOR_JSON))
	if dead:
		sim.reactor.apply_damage(8.0)
	return sim


## Puts both ships at rest, ship 1 at `at` and ship 0 far from any exit, and
## steps one tick with no input. The first tick takes the ships' poses then as
## their starts, so one idle tick runs first: moved before it, ship 1's start
## would be `at` and its old exit right behind it.
static func _tick_with_ship_1_at(sim: Sim, at: Vector3) -> void:
	var idle: Array[ShipInput] = [ShipInput.new(), ShipInput.new()]
	if sim.tick == 0:
		sim.step(idle)
	sim.ships[0].position = Vector3(0, 0, -30)
	sim.ships[1].position = at
	for ship: ShipState in sim.ships:
		ship.velocity = Vector3.ZERO
	var inputs: Array[ShipInput] = [ShipInput.new(), ShipInput.new()]
	sim.step(inputs)


func test_every_ship_exits_at_the_one_iris() -> String:
	var sim: Sim = _sim(false)
	if sim.exit_point(0) != IRIS:
		return "ship 0 exits at %s, the iris is at %s" % [sim.exit_point(0), IRIS]
	if sim.exit_point(1) != IRIS:
		return "ship 1 exits at %s, the iris is at %s" % [sim.exit_point(1), IRIS]
	return ""


func test_a_joiner_at_the_middle_of_the_iris_escapes() -> String:
	var sim: Sim = _sim(true)
	_tick_with_ship_1_at(sim, IRIS + Vector3(0, 0, -1.0))
	if not sim.ships[1].escaped:
		return "ship 1 at the middle of the iris did not escape"
	if sim.ships[0].escaped:
		return "ship 0 escaped from 30 m inside the level"
	return ""


func test_a_joiner_behind_its_own_start_no_longer_escapes() -> String:
	var sim: Sim = _sim(true)
	# 1 m in front of where its exit used to be, behind its own start.
	var old_exit_front: Vector3 = Vector3(CoopStart.offset(1), 0, 2.0)
	_tick_with_ship_1_at(sim, old_exit_front)
	if sim.ships[1].escaped:
		return "ship 1 escaped %.1f m from the middle of the iris" % old_exit_front.distance_to(IRIS)
	return ""


func test_the_exit_follows_ship_zero_when_its_start_moves() -> String:
	var sim: Sim = _sim(false)
	var _first: Vector3 = sim.exit_point(1)
	sim.set_start_pose(0, Vector3(5, 0, 0), Basis.IDENTITY)
	if sim.exit_point(1) != Vector3(5, 0, 3):
		return "ship 1 exits at %s after ship 0's start moved" % sim.exit_point(1)
	return ""
