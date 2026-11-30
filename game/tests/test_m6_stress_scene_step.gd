extends RefCounted

## The m6 `stress_scene` step (#1288, #1354, PRF-1 to PRF-3, PRF-8, G6):
## lane-a's perf part flies the stress level's four ships, ship 0 as the local
## view and ships 1 to 3 drawn beside it, and judges the scene with the
## stress_scene check. Since #1584 the frame times are measured by a second
## step, `stress_scene_frames`, that loops the same replay (the frame_budget
## check is skipped off the headset), so the first keeps its final hash. Both
## are flown here through the runner in the main scene, so CI sees them pass
## everywhere but the headset's frame times.

const PART_PATH: String = "res://acceptance/suites/m6/perf.json"
const STEP_ID: String = "stress_scene"
const FRAMES_ID: String = "stress_scene_frames"
## The replay is 5,600 ticks, flown once by each step off the headset; the
## runner flies one per frame.
const FRAME_LIMIT: int = 14000


static func _shipped_step(id: String = STEP_ID) -> AcceptanceStep:
	var found: Array[AcceptanceSuite] = AcceptanceSuite.load_named("m6")
	if found.size() != 1 or found[0].error != "":
		return null
	for step: AcceptanceStep in found[0].steps:
		if step.id == id:
			return step
	return null


func test_the_steps_judge_and_measure_the_stress_level_for_60_seconds() -> String:
	for id: String in [STEP_ID, FRAMES_ID]:
		if not FileAccess.get_file_as_string(PART_PATH).contains("\"%s\"" % id):
			return "%s does not hold the %s step" % [PART_PATH, id]
	var step: AcceptanceStep = _shipped_step()
	var frames: AcceptanceStep = _shipped_step(FRAMES_ID)
	if step == null or frames == null:
		return "m6 lacks %s or %s" % [STEP_ID, FRAMES_ID]
	if step.level != "stress" or frames.level != "stress" or frames.measure_seconds != 60.0:
		return "the steps fly \"%s\" and \"%s\", measuring %s s" % [step.level, frames.level, frames.measure_seconds]
	for check: String in ["stress_scene", "final_hash", "no_script_errors"]:
		if not step.checks.has(check):
			return "%s does not list %s" % [STEP_ID, check]
	for check: String in ["frame_budget", "stress_scene", "no_script_errors"]:
		if not frames.checks.has(check):
			return "%s does not list %s" % [FRAMES_ID, check]
	return ""


func test_the_shipped_steps_pass_in_the_main_scene() -> String:
	var step: AcceptanceStep = _shipped_step()
	var frames_step: AcceptanceStep = _shipped_step(FRAMES_ID)
	if step == null or frames_step == null:
		return "m6 lacks %s or %s" % [STEP_ID, FRAMES_ID]
	var suite: AcceptanceSuite = AcceptanceSuite.new()
	suite.name = "m6"
	# The frames step first, so the ships checked below are the hashed step's.
	suite.steps.append(frames_step)
	suite.steps.append(step)
	var suites: Array[AcceptanceSuite] = [suite]
	var runner: AcceptanceRunner = AcceptanceRunner.new()
	runner.quit_callback = func(_code: int) -> void: pass
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	main.get_node("XRRig").call("build")
	main.call("_ready")
	runner.setup(main, suites, null)
	var frames: int = 0
	while not runner.finished and frames < FRAME_LIMIT:
		runner.process_frame()
		frames += 1
	var text: String = "\n".join(runner.messages)
	var report: AcceptanceReport = runner.reports[0] if not runner.reports.is_empty() else null
	var followed: String = _drawn_ships_follow(main)
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	var code: int = runner.exit_code if runner.finished else -1
	if runner.main != null:
		runner.main.free()
	runner.free()
	if code != AcceptanceRunner.EXIT_PASS or report == null:
		return "the steps did not pass (exit %d): %s" % [code, text]
	if text.count("stress_scene: 20 robots") != 2 or text.count("frame_budget: not on the headset") != 1:
		return "the report lacks the scene twice or the skipped frame budget once: %s" % text
	if not text.contains("4 ships flown, 3 drawn beside the local one"):
		return "the step did not fly and draw the four ships: %s" % text
	return followed


## "" when each drawn ship sits where the simulation has ships 1 to 3 at the
## step's end, blended between the last two ticks by the session's fraction as
## the local ship and the robots are, from copies that match the simulation.
static func _drawn_ships_follow(main: Node) -> String:
	var session: LocalSession = main.get("session") as LocalSession
	var view: OtherShipsView = main.get_node_or_null(OtherShipsView.NODE_NAME) as OtherShipsView
	if session == null or view == null:
		return "no session or no ship view in the main scene"
	var models: Array[ShipModel] = view.models()
	var before: Array[ShipState] = session.previous_others()
	var after: Array[ShipState] = session.current_others()
	if session.sim.ships.size() != 4 or models.size() != 3 or after.size() != 3:
		return "%d ships simulated, %d drawn" % [session.sim.ships.size(), models.size()]
	for index: int in models.size():
		var ship: ShipState = session.sim.ships[index + 1]
		if not after[index].position.is_equal_approx(ship.position) \
				or not after[index].orientation.is_equal_approx(ship.orientation):
			return "the view's copy of ship %d is not the simulated ship" % (index + 1)
		var expected: Transform3D = OtherShipsView.pose_between(before[index], after[index],
			session.interpolation_fraction)
		var drawn: Transform3D = models[index].transform
		if not models[index].visible or not drawn.is_equal_approx(expected):
			return "ship %d is drawn at %s; blended it is at %s" % [index + 1, drawn.origin, expected.origin]
		# Never more than one tick behind the simulation.
		if drawn.origin.distance_to(ship.position) > before[index].velocity.length() * ShipState.TICK_DT + 0.01:
			return "ship %d is drawn %s m from where it is" % [index + 1, drawn.origin.distance_to(ship.position)]
	return ""
