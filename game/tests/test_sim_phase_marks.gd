extends RefCounted

## `SimPhaseMarks` (#1855): the profiler's marks in `Sim.step` change nothing
## the simulation decides (ARC-2) and come in the order a profiler needs.

const TICKS: int = 120


class Recorder:
	extends SimPhaseMarks
	var log: PackedStringArray = PackedStringArray()

	func begin(phase: SimPhaseMarks.Phase) -> void:
		log.append("begin %d" % phase)

	func end(phase: SimPhaseMarks.Phase) -> void:
		log.append("end %d" % phase)


func _stress_replay() -> Replay:
	var scene: StressScene = StressScene.load_file()
	return scene.replay(TICKS) if scene.error == "" else null


## The replay flown with `marks`: set up by `Replay.run` with no ticks, as
## `AcceptanceBoostCheck` does, then stepped here.
static func fly(replay: Replay, marks: SimPhaseMarks) -> Sim:
	var frames: Array[Array] = replay.frames
	replay.frames = []
	var sim: Sim = replay.run()
	replay.frames = frames
	if sim == null:
		return null
	sim.phase_marks = marks
	for frame: Array in frames:
		var inputs: Array[ShipInput] = []
		inputs.assign(frame)
		sim.step(inputs)
	return sim


func _fly(replay: Replay, marks: SimPhaseMarks) -> Sim:
	return fly(replay, marks)


func test_the_stress_scene_hashes_the_same_with_and_without_marks() -> String:
	var replay: Replay = _stress_replay()
	if replay == null:
		return "the stress scene could not be built"
	var plain: Sim = replay.run()
	var marked: Sim = _fly(replay, Recorder.new())
	if plain == null or marked == null:
		return "the stress replay did not run: %s" % replay.run_error
	if marked.robots.is_empty():
		return "no robots: the robots' mark was never reached"
	if plain.state_hash() != marked.state_hash():
		return "hash %d with marks, %d without" % [marked.state_hash(), plain.state_hash()]
	return ""


func test_each_tick_marks_the_robots_inside_the_tick() -> String:
	var replay: Replay = _stress_replay()
	if replay == null:
		return "the stress scene could not be built"
	var recorder: Recorder = Recorder.new()
	_fly(replay, recorder)
	var tick: int = SimPhaseMarks.Phase.TICK
	var robots: int = SimPhaseMarks.Phase.ROBOTS
	var one: PackedStringArray = ["begin %d" % tick, "begin %d" % robots, "end %d" % robots, "end %d" % tick]
	if recorder.log.size() != one.size() * TICKS:
		return "%d marks for %d ticks, expected %d" % [recorder.log.size(), TICKS, one.size() * TICKS]
	for index: int in recorder.log.size():
		if recorder.log[index] != one[index % one.size()]:
			return "mark %d is \"%s\", expected \"%s\"" % [index, recorder.log[index], one[index % one.size()]]
	return ""


func test_a_refused_step_marks_nothing() -> String:
	var sim: Sim = Sim.new(1, 2)
	var recorder: Recorder = Recorder.new()
	sim.phase_marks = recorder
	var inputs: Array[ShipInput] = [ShipInput.new()]
	if sim.step(inputs):
		return "a step with one input for two ships was taken"
	if not recorder.log.is_empty():
		return "a refused step marked %s" % ", ".join(recorder.log)
	return ""


func test_the_base_marks_do_nothing() -> String:
	var sim: Sim = Sim.new(1, 1)
	sim.phase_marks = SimPhaseMarks.new()
	var bare: Sim = Sim.new(1, 1)
	var inputs: Array[ShipInput] = [ShipInput.new()]
	if not sim.step(inputs) or not bare.step(inputs):
		return "a step was refused"
	if sim.state_hash() != bare.state_hash():
		return "the base marks changed the tick"
	return ""
