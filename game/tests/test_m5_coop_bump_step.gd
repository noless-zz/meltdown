extends RefCounted

## The m5 suite's bump step (#2743, FLT-3, MP-1, G5): the headset hosts
## `m5_bump.replay`, in which its ship and a bot player's fly head-on into each
## other. The step is flown here through the runner in the main scene, so CI
## sees the coop_bump check pass everywhere but the screenshots, which only the
## device run gives.

const CoopBumpCheck := preload("res://acceptance/checks/coop_bump_check.gd")
const STEP: String = "coop_bump"
const FRAME_LIMIT: int = 1500


static func _shipped() -> AcceptanceStep:
	var found: Array[AcceptanceSuite] = AcceptanceSuite.load_named("m5")
	if found.size() != 1 or found[0].error != "":
		return null
	for step: AcceptanceStep in found[0].steps:
		if step.id == STEP:
			return step
	return null


## The step's sim before its first tick, and in `frames` the replay's inputs.
static func _start(frames: Array[Array]) -> Sim:
	var replay: Replay = Replay.load_file(_shipped().replay_path)
	frames.assign(replay.frames)
	return AcceptanceCoopHost.header_of(replay).run()


static func _fly(sim: Sim, frames: Array[Array]) -> Array[int]:
	var hit_ticks: Array[int] = []
	for frame: Array in frames:
		var inputs: Array[ShipInput] = []
		inputs.assign(frame)
		sim.step(inputs)
		for event: SimEvent in sim.last_events:
			if event.kind == SimEvent.Kind.WALL_IMPACT:
				hit_ticks.append(sim.tick)
	return hit_ticks


func test_the_replay_has_one_bump_between_its_screenshots() -> String:
	var step: AcceptanceStep = _shipped()
	if step == null or not step.coop_host or not step.has_check(STEP):
		return "m5 lacks a hosted coop_bump step"
	var frames: Array[Array] = []
	var sim: Sim = _start(frames)
	var hit_ticks: Array[int] = _fly(sim, frames)
	if hit_ticks.size() != 2 or hit_ticks[0] != hit_ticks[1]:
		return "wall impacts at ticks %s, expected both ships once on one tick" % [hit_ticks]
	if step.screenshot_ticks.size() != 2 or step.screenshot_ticks[0] >= hit_ticks[0] \
			or step.screenshot_ticks[1] <= hit_ticks[0]:
		return "the screenshots at %s are not on both sides of the bump at %d" % [step.screenshot_ticks, hit_ticks[0]]
	return CoopBumpCheck.judge(sim, {}, "host")


func test_the_check_fails_ships_that_were_not_hit_or_changed_sides() -> String:
	var frames: Array[Array] = []
	var sim: Sim = _start(frames)
	if not CoopBumpCheck.judge(sim, {}, "host").contains("not hit"):
		return "ships that never met passed"
	_fly(sim, frames)
	var place: Vector3 = sim.ships[0].position
	sim.ships[0].position = sim.ships[1].position
	sim.ships[1].position = place
	if not CoopBumpCheck.judge(sim, {}, "host").contains("passed through"):
		return "ships that changed sides passed"
	return ""


func test_the_step_passes_in_the_main_scene() -> String:
	var suite: AcceptanceSuite = AcceptanceSuite.new()
	suite.name = "m5"
	suite.steps.append(_shipped())
	var runner: AcceptanceRunner = AcceptanceRunner.new()
	runner.quit_callback = func(_code: int) -> void: pass
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	main.get_node("XRRig").call("build")
	main.call("_ready")
	runner.setup(main, [suite] as Array[AcceptanceSuite], null)
	var frames: int = 0
	while not runner.finished and frames < FRAME_LIMIT:
		runner.process_frame()
		frames += 1
	var text: String = "\n".join(runner.messages)
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	var code: int = runner.exit_code if runner.finished else -1
	if runner.main != null:
		runner.main.free()
	runner.free()
	return "" if code == AcceptanceRunner.EXIT_PASS else "the step did not pass (exit %d): %s" % [code, text]
