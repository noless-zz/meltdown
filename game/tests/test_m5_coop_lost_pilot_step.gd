extends RefCounted

## The m5 suite's lost pilot step (#2998, COOP-3, COOP-4): the headset hosts
## `m5_lost_pilot.replay`, in which its own ship is lost twice while a bot player
## flies on. The step is flown here through the runner in the main scene, so CI
## sees the coop_lost_pilot check pass everywhere but the screenshots, which only
## the device run gives.

const LostPilotCheck := preload("res://acceptance/checks/coop_lost_pilot_check.gd")
const STEP: String = "coop_lost_pilot"
const FRAME_LIMIT: int = 1500


static func _shipped() -> AcceptanceStep:
	var found: Array[AcceptanceSuite] = AcceptanceSuite.load_named("m5")
	if found.size() != 1 or found[0].error != "":
		return null
	for step: AcceptanceStep in found[0].steps:
		if step.id == STEP:
			return step
	return null


func test_the_replay_loses_the_ship_twice_with_a_screenshot_after_each() -> String:
	var step: AcceptanceStep = _shipped()
	if step == null or not step.coop_host or not step.has_check(STEP):
		return "m5 lacks a hosted coop_lost_pilot step"
	var replay: Replay = Replay.load_file(step.replay_path)
	var sim: Sim = AcceptanceCoopHost.header_of(replay).run()
	var pods: Array[int] = []
	for frame: Array in replay.frames:
		var inputs: Array[ShipInput] = []
		inputs.assign(frame)
		sim.step(inputs)
		if step.screenshot_ticks.has(sim.tick):
			if not sim.ships[0].is_destroyed():
				return "ship 0 flies in the screenshot at %d" % sim.tick
			pods.append(sim.pods.pods.size())
	return "" if pods == [1, 0] else "the screenshots catch %s pods, expected one and then none" % [pods]


func test_the_check_fails_a_pilot_offered_the_way_out() -> String:
	var sim: Sim = Sim.new(2998, 2)
	EscapePods.install(sim, EscapePodRules.parse_json(FileAccess.get_file_as_string("res://data/coop/pod.json")))
	sim.pods.ejected[0] = true
	sim.ships[0].hull = 0.0
	var wiring: DestroyedWiring = DestroyedWiring.new()
	wiring.screen = DestroyedScreen.new()
	wiring.sequence.update(0.0, 0.0, false)
	wiring.sequence.update(0.0, 4.0, false)
	wiring.screen.show_state(true, true, false)
	var verdict: Array = LostPilotCheck.judge(sim, "", wiring, {})
	wiring.screen.free()
	return "" if verdict[0] == AcceptanceReport.RESULT_FAIL and str(verdict[1]).contains("reads \"Press") \
		else "a restart prompt gave %s" % [verdict]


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
