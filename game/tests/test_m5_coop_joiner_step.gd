extends RefCounted

## The m5 suite's joiner step (#3024, MP-8, MP-10, decision record 0005): the scene
## joins a game hosted beside it and flies ship 1. The step is flown here through the
## runner in the main scene, so CI sees the coop_joiner check pass everywhere but the
## screenshots, which only the device run gives.

const JoinerCheck := preload("res://acceptance/checks/coop_joiner_check.gd")
const STEP: String = "coop_joiner"
## The host's two seconds of silence are the wall's, and a frame takes a few
## milliseconds here, so frames are bounded by time and not by count.
const TIME_LIMIT_MSEC: int = 100000
const STEP_JSON: String = "{\"id\": \"x\", %s \"checks\": [\"coop_joiner\"]}"
const REPLAY: String = "\"replay\": \"res://acceptance/replays/m5_joiner.replay\","


static func _shipped() -> AcceptanceStep:
	var found: Array[AcceptanceSuite] = AcceptanceSuite.load_named("m5")
	if found.size() != 1 or found[0].error != "":
		return null
	for step: AcceptanceStep in found[0].steps:
		if step.id == STEP:
			return step
	return null


func test_a_bad_join_field_is_named() -> String:
	var bad: Array[String] = [
		REPLAY + "\"coop_join\": 1,",
		REPLAY + "\"coop_join\": true, \"coop_host\": true,",
		REPLAY + "\"coop_join\": true, \"seed\": 4,",
		REPLAY + "\"coop_join\": true, \"level\": \"g2\",",
		"\"coop_join\": true,",
	]
	for fields: String in bad:
		var problem: String = AcceptanceStepParser.parse(JSON.parse_string(STEP_JSON % fields), "steps[0]",
			AcceptanceStep.new())
		if not problem.begins_with("steps[0].coop_join:"):
			return "%s gave \"%s\"" % [fields, problem]
	var step: AcceptanceStep = AcceptanceStep.new()
	var refused: String = AcceptanceStepParser.parse(JSON.parse_string(STEP_JSON % (REPLAY + "\"coop_join\": true,")),
		"steps[0]", step)
	if refused != "" or not step.coop_join or step.coop_host:
		return "a joining step gave \"%s\"" % refused
	return "" if AcceptanceScreenshotKeys.takes_screenshots(step) else "the step gets no mirror for its pictures"


func test_a_replay_of_one_ship_cannot_be_joined() -> String:
	var game: CoopJoinedGame = CoopJoinedGame.new()
	var problem: String = game.begin(Replay.new(3024, 1), ShipInputSource.new(), false)
	game.stop()
	return "" if problem != "" else "a game of one ship was joined"


func test_the_check_fails_a_sign_that_is_missing_early_late_or_stays() -> String:
	var game: CoopJoinedGame = CoopJoinedGame.new()
	if JoinerCheck.sign_problems(game).size() != 2:
		return "a host that was never silent gave %s" % [JoinerCheck.sign_problems(game)]
	var due: int = game.sign_msec
	game.silent_msec = CoopJoinedGame.SILENT_MSEC
	game.sign_after_msec = due
	if not JoinerCheck.sign_problems(game).is_empty():
		return "a sign on time gave %s" % [JoinerCheck.sign_problems(game)]
	game.sign_after_msec = due - 1
	if JoinerCheck.sign_problems(game).size() != 1:
		return "a sign too soon passed"
	game.sign_after_msec = due
	game.frames_late = JoinerCheck.SLACK_FRAMES + 1
	if JoinerCheck.sign_problems(game).size() != 1:
		return "a sign that came late passed"
	game.frames_late = 0
	game.frames_stale = JoinerCheck.SLACK_FRAMES + 1
	return "" if JoinerCheck.sign_problems(game).size() == 1 else "a sign that stayed passed"


func test_the_check_fails_a_lead_that_stays_after_the_silence() -> String:
	var game: CoopJoinedGame = CoopJoinedGame.new()
	game.lead.round_trip = 2
	game.lead_now = 2 + JoinerCheck.LEAD_OVER
	if JoinerCheck.lead_problem(game) != "":
		return "a lead of a round trip and %d ticks failed" % JoinerCheck.LEAD_OVER
	game.lead_now += 1
	return "" if JoinerCheck.lead_problem(game) != "" else "a lead of %d ticks passed" % game.lead_now


func test_the_step_passes_in_the_main_scene() -> String:
	var step: AcceptanceStep = _shipped()
	if step == null or not step.coop_join:
		return "m5 lacks a joining coop_joiner step"
	var suite: AcceptanceSuite = AcceptanceSuite.new()
	suite.name = "m5"
	suite.steps.append(step)
	var runner: AcceptanceRunner = AcceptanceRunner.new()
	runner.quit_callback = func(_code: int) -> void: pass
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	main.get_node("XRRig").call("build")
	main.call("_ready")
	runner.setup(main, [suite] as Array[AcceptanceSuite], null)
	var until: int = Time.get_ticks_msec() + TIME_LIMIT_MSEC
	while not runner.finished and Time.get_ticks_msec() < until:
		runner.process_frame()
	var problem: String = _problem_after(runner, main, step)
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	main.free()
	runner.free()
	return problem


## "" when the step passed, its pictures were asked for, the host's game is the replay's
## and the scene has left the game.
static func _problem_after(runner: AcceptanceRunner, main: Node, step: AcceptanceStep) -> String:
	if not runner.finished or runner.exit_code != AcceptanceRunner.EXIT_PASS:
		return "the step did not pass (exit %d): %s\n%s" % [runner.exit_code, "\n".join(runner.messages),
			runner.reports[0].steps if not runner.reports.is_empty() else []]
	var shots: Array = runner.reports[0].steps[0].get("screenshots", []).map(
		func(shot: Dictionary) -> String: return shot["name"])
	if shots != [CoopJoinedGame.SHOT_SILENT, CoopJoinedGame.SHOT_BACK]:
		return "the step asked for the pictures %s" % [shots]
	if (main.get("level_start") as LevelStart).coop_flown != null:
		return "the scene still has the joined level after the step"
	var game: CoopJoinedGame = (main.get("session") as LocalSession).hosted as CoopJoinedGame
	return _differs_from_replay(game.hosting.host.sim, Replay.load_file(step.replay_path))


## Each ship of `hosted` flew the replay's inputs for that ship, none lost to the silence.
static func _differs_from_replay(hosted: Sim, replay: Replay) -> String:
	var alone: Sim = AcceptanceCoopHost.header_of(replay).run()
	for tick: int in hosted.tick:
		var inputs: Array[ShipInput] = []
		inputs.assign(replay.frames[tick])
		alone.step(inputs)
	return "" if alone.state_hash() == hosted.state_hash() else \
		"the hosted game at tick %d is not the replay's" % hosted.tick
