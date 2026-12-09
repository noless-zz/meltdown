extends RefCounted

## `SimTick` (#1995): the tick's order moved out of `Sim` unchanged. The pinned
## hashes and replays prove the order; these check what the move could break on
## its own: the size limit it exists for, the stepping guard that now brackets
## another class, and the per-ship loop's skip of escaped ships.

const SIM_FILE: String = "res://core/sim.gd"
const SIM_MAX_LINES: int = 249


## Spawns a robot from inside the tick, where `Sim.spawn_robot` must refuse.
class SpawnInTick:
	extends SimPhaseMarks
	var sim: Sim = null
	var spawned: Array[int] = []

	func begin(phase: SimPhaseMarks.Phase) -> void:
		if phase == SimPhaseMarks.Phase.ROBOTS:
			spawned.append(sim.spawn_robot(RobotDef.new(), Vector3.ZERO, Basis.IDENTITY))

	func end(_phase: SimPhaseMarks.Phase) -> void:
		pass


func _forward() -> ShipInput:
	return ShipInput.new(Vector3i(0, 0, -1000), Vector3i.ZERO)


func test_sim_gd_stays_under_250_lines() -> String:
	var text: String = FileAccess.get_file_as_string(SIM_FILE)
	if text == "":
		return "could not read %s" % SIM_FILE
	var lines: int = text.split("\n").size()
	if text.ends_with("\n"):
		lines -= 1
	if lines > SIM_MAX_LINES:
		return "%s is %d lines, over %d" % [SIM_FILE, lines, SIM_MAX_LINES]
	return ""


func test_a_spawn_inside_the_tick_is_refused_and_one_after_it_lands() -> String:
	var sim: Sim = Sim.new(3, 1)
	var marks: SpawnInTick = SpawnInTick.new()
	marks.sim = sim
	sim.phase_marks = marks
	if not sim.step([_forward()]):
		return "step refused a valid input"
	if marks.spawned.size() != 1 or marks.spawned[0] != -1:
		return "a spawn inside the tick returned %s, not [-1]" % str(marks.spawned)
	if not sim.robots.is_empty():
		return "a robot appeared part-way through the tick"
	sim.phase_marks = null
	if sim.spawn_robot(RobotDef.new(), Vector3.ZERO, Basis.IDENTITY) != 0:
		return "a spawn between ticks was refused: the stepping flag stayed on"
	return ""


func test_an_escaped_ship_is_not_flown_and_the_others_are() -> String:
	var sim: Sim = Sim.new(3, 2)
	sim.ships[0].escaped = true
	for i: int in 30:
		sim.step([_forward(), _forward()])
	if sim.ships[0].position != Vector3.ZERO:
		return "the escaped ship moved to %s" % sim.ships[0].position
	if sim.ships[1].position.z >= 0.0:
		return "the ship still in the level did not move"
	return ""


func test_the_same_seed_and_inputs_give_the_same_hash_through_the_tick() -> String:
	var a: Sim = Sim.new(11, 2)
	var b: Sim = Sim.new(11, 2)
	var turning: ShipInput = ShipInput.new(Vector3i(200, 0, -900), Vector3i(0, 300, 0), true)
	for i: int in 90:
		a.step([_forward(), turning])
		b.step([_forward(), turning])
	if a.state_hash() != b.state_hash():
		return "two identical runs hashed %d and %d" % [a.state_hash(), b.state_hash()]
	if a.last_events.size() != b.last_events.size():
		return "two identical runs reported different events"
	return ""
