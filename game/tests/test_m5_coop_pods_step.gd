extends RefCounted

## The m5 suite's escape pod step (#2392 AC3, COOP-3, G5): the headset hosts
## `m5_pods.replay` with a bot player in ship 1, whose ship is lost and whose
## pod the player tows home, and the screenshots catch the pod ahead and then
## the repair ring. The step is flown here through the runner in the main
## scene, so CI sees the coop_pods check pass everywhere but the screenshots,
## which only the device run gives.

const STEP: String = "coop_pods"
const FRAME_LIMIT: int = 1500
## A screenshot's subject is this nearly straight ahead of ship 0 (cosine).
const AHEAD: float = 0.9


static func _shipped() -> AcceptanceStep:
	var found: Array[AcceptanceSuite] = AcceptanceSuite.load_named("m5")
	if found.size() != 1 or found[0].error != "":
		return null
	for step: AcceptanceStep in found[0].steps:
		if step.id == STEP:
			return step
	return null


func test_the_step_hosts_the_pod_flight_and_takes_two_screenshots() -> String:
	var step: AcceptanceStep = _shipped()
	if step == null:
		return "m5 lacks the coop_pods step"
	if not step.coop_host or not step.has_check("coop_pods"):
		return "the pods step does not host or does not judge the pods"
	var replay: Replay = Replay.load_file(step.replay_path)
	if replay.error != "" or replay.ship_count != 2 or replay.pod_rules == null:
		return "the pods replay is not a two-ship co-op flight with pods: %s" % replay.error
	return "" if step.screenshot_ticks.size() == 2 else "the step takes %d screenshots" % step.screenshot_ticks.size()


func test_the_replay_tows_the_pod_home_with_each_screenshot_facing_its_subject() -> String:
	var step: AcceptanceStep = _shipped()
	var replay: Replay = Replay.load_file(step.replay_path)
	var sim: Sim = Replay.from_text(AcceptanceCoopHost.header_of(replay).to_text()).run()
	var seen: Array[String] = []
	var facing: Array[float] = []
	for tick: int in replay.frames.size():
		var inputs: Array[ShipInput] = []
		inputs.assign(replay.frames[tick])
		sim.step(inputs)
		for event: SimEvent in sim.last_events:
			if event.kind in [SimEvent.Kind.POD_EJECTED, SimEvent.Kind.POD_TOWED, SimEvent.Kind.SHIP_RESTORED]:
				seen.append(SimEvent.Kind.keys()[event.kind])
		if step.screenshot_ticks.has(sim.tick):
			var subject: Vector3 = sim.pods.repair_point if sim.pods.pods.is_empty() \
				or sim.pods.pods[0].towed_by >= 0 else sim.pods.pods[0].position
			var ship: ShipState = sim.ships[0]
			facing.append((-ship.orientation.z.normalized()).dot((subject - ship.position).normalized()))
	if seen != ["POD_EJECTED", "POD_TOWED", "SHIP_RESTORED"]:
		return "the flight gave %s" % [seen]
	if facing.size() != 2 or facing.min() < AHEAD:
		return "the screenshots face their subjects at %s, below %s" % [facing, AHEAD]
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
	var restored: bool = false
	if not runner.reports.is_empty():
		for record: Dictionary in runner.reports[0].steps:
			restored = restored or bool(record.get("measurements", {}).get("ship_restored", false))
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	var code: int = runner.exit_code if runner.finished else -1
	if runner.main != null:
		runner.main.free()
	runner.free()
	if code != AcceptanceRunner.EXIT_PASS:
		return "the step did not pass (exit %d): %s" % [code, text]
	return "" if restored else "the step passed without the lost ship restored: %s" % text
