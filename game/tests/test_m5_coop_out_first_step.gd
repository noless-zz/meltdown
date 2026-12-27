extends RefCounted

## The m5 suite's out first step (#3000, COOP-4, RUN-3): the headset hosts
## `m5_out_first.replay`, in which its own ship leaves the mine before the two
## bot players'. The step is flown here through the runner in the main scene, so
## CI sees the coop_out_first check pass everywhere but the screenshots, which
## only the device run gives.

const OutFirstCheck := preload("res://acceptance/checks/coop_out_first_check.gd")
const STEP: String = "coop_out_first"
const FRAME_LIMIT: int = 1500


static func _shipped() -> AcceptanceStep:
	var found: Array[AcceptanceSuite] = AcceptanceSuite.load_named("m5")
	if found.size() != 1 or found[0].error != "":
		return null
	for step: AcceptanceStep in found[0].steps:
		if step.id == STEP:
			return step
	return null


func test_the_screenshots_catch_two_ships_in_and_then_one() -> String:
	var step: AcceptanceStep = _shipped()
	if step == null or not step.coop_host or not step.has_check(STEP):
		return "m5 lacks a hosted coop_out_first step"
	var replay: Replay = Replay.load_file(step.replay_path)
	var sim: Sim = AcceptanceCoopHost.header_of(replay).run()
	var left: Array[int] = []
	for frame: Array in replay.frames:
		var inputs: Array[ShipInput] = []
		inputs.assign(frame)
		sim.step(inputs)
		if step.screenshot_ticks.has(sim.tick):
			if not sim.ships[0].escaped:
				return "ship 0 is still in the mine in the screenshot at %d" % sim.tick
			left.append(sim.ships.filter(func(ship: ShipState) -> bool: return not ship.escaped).size())
	if sim.outcome() != ExitRule.Outcome.RUNNING:
		return "the level is over at the end of the replay"
	return "" if left == [2, 1] else "the screenshots catch %s ships in the mine, expected 2 and then 1" % [left]


func test_the_check_fails_a_pilot_who_is_told_nothing_or_told_to_escape() -> String:
	var sim: Sim = Sim.new(3000, 3)
	sim.ships[0].escaped = true
	sim.ships[1].escaped = true
	var sign: EscapedSign = EscapedSign.new()
	var cue: MeltdownCue = MeltdownCue.new()
	cue.tells_way_out = false
	var silent: Array = OutFirstCheck.judge(sim, "", sign, cue, {})
	sign.show_left(1, Transform3D.IDENTITY)
	var told: Array = OutFirstCheck.judge(sim, "", sign, cue, {})
	cue.tells_way_out = true
	var sent: Array = OutFirstCheck.judge(sim, "", sign, cue, {})
	sign.free()
	cue.free()
	if silent[0] != AcceptanceReport.RESULT_FAIL or told[0] != AcceptanceReport.RESULT_PASS:
		return "no sign gave %s, the right one %s" % [silent, told]
	return "" if sent[0] == AcceptanceReport.RESULT_FAIL \
		and str(sent[1]).contains("\"Escape through the entrance\" and the arrow") else "told to escape gave %s" % [sent]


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
