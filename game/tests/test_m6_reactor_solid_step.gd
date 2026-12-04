extends RefCounted

## The m6 `reactor_solid` step (#1802, FLT-3, RUN-2, DEV-6, decision record
## 0005): in the test tunnel the ship thrusts straight at an intact reactor for
## THRUST_TICKS, then lets go for COAST_TICKS. It bounces off, never ends a tick
## inside it, and the step's screenshot is taken on the tick of the bounce.
##
## Re-recording this step only, from the repository root (see `record_switch.gd`):
##
##     MELTDOWN_RECORD_M6=reactor_solid godot --headless --path game -s res://tests/run_tests.gd
##
## It overwrites the replay and prints the new hash and the bounce tick; paste
## them into `expected_hash` and `screenshot_at_ticks` of the step in
## `acceptance/suites/m6/ship.json`.

const SUITE_PATH: String = "res://acceptance/suites/m6.json"
## The suite part the step lives in.
const PART_PATH: String = "res://acceptance/suites/m6/ship.json"
const STEP_ID: String = "reactor_solid"
const REPLAY_PATH: String = "res://acceptance/replays/reactor_solid.replay"
const RECORD_SWITCH: String = "MELTDOWN_RECORD_M6"
const RecordSwitch := preload("res://tests/record_switch.gd")
const Main := preload("res://main.gd")
const CheckFile := preload("res://acceptance/checks/reactor_solid_check.gd")
## A reactor in the middle of the test tunnel, straight ahead of the start, small
## enough to fit between its walls.
const REACTOR: String = '{"position": [0, 0.5, -14], "radius": 1.4, "hull": 400, "meltdown_seconds": 90}'
const THRUST_TICKS: int = 90
const COAST_TICKS: int = 60
const FRAME_LIMIT: int = 20000

var _quit_codes: Array[int] = []


## Full forward thrust for THRUST_TICKS, then nothing.
class ThrustSource extends ShipInputSource:
	func next_input(tick: int) -> ShipInput:
		if tick < THRUST_TICKS:
			return ShipInput.new(Vector3i(0, 0, -ShipInput.SCALE))
		return ShipInput.new()


## Flies the scripted thrust in the test tunnel with the reactor. Returns the
## session and, per tick, whether the ship ended inside the reactor and whether
## it hit something: [session, inside_ticks, impact_ticks].
static func record() -> Array:
	var session: LocalSession = LocalSession.new(0, ThrustSource.new(),
		TestTunnel.interior_box(Main.TUNNEL_OFFSET), LocalSession.load_tuning(Main.SHIP_TUNING_PATH))
	session.sim.set_reactor(ReactorState.parse_json(REACTOR))
	session.replay.reactor = ReactorState.parse_json(REACTOR)
	var inside: Array[int] = []
	var impacts: Array[int] = []
	while session.sim.tick < THRUST_TICKS + COAST_TICKS:
		session.advance(ShipState.TICK_DT)
		var ship: ShipState = session.sim.ships[0]
		var reactor: ReactorState = session.sim.reactor
		if ship.position.distance_to(reactor.position()) < reactor.radius() + ship.radius - 0.0001:
			inside.append(session.sim.tick)
		for event: SimEvent in session.sim.last_events:
			if event.kind == SimEvent.Kind.WALL_IMPACT:
				impacts.append(session.sim.tick)
	return [session, inside, impacts]


func _step() -> AcceptanceStep:
	var suite: AcceptanceSuite = AcceptanceSuite.load_file(SUITE_PATH)
	for step: AcceptanceStep in suite.steps:
		if step.id == STEP_ID:
			return step
	return null


## Off unless RECORD_SWITCH is `1` or lists STEP_ID; see the top of this file.
func test_record_when_asked() -> String:
	if not RecordSwitch.asks_for(RECORD_SWITCH, STEP_ID):
		return ""
	var flown: Array = record()
	var session: LocalSession = flown[0]
	var impacts: Array[int] = flown[2]
	if impacts.is_empty():
		return "the ship never hit the reactor; nothing recorded"
	session.replay.expected_hash = session.sim.state_hash()
	var error: Error = session.replay.save(ProjectSettings.globalize_path(REPLAY_PATH))
	if error != OK:
		return "could not write %s: %s" % [REPLAY_PATH, error_string(error)]
	print("Meltdown: recorded %s: %d ticks, hash %d, bounce on tick %d; put them in %s" % [
		REPLAY_PATH, session.sim.tick, session.replay.expected_hash, impacts[0], PART_PATH])
	return ""


func test_the_step_checks_the_reactor_and_shoots_the_bounce() -> String:
	var step: AcceptanceStep = _step()
	if step == null:
		return "m6 has no step %s" % STEP_ID
	var wanted: Array[String] = [AcceptanceStep.CHECK_FINAL_HASH, AcceptanceStep.CHECK_SHIP_ALIVE,
		CheckFile.CHECK, AcceptanceStep.CHECK_NO_SCRIPT_ERRORS]
	if step.checks != wanted:
		return "%s checks %s" % [STEP_ID, step.checks]
	if step.replay_path != REPLAY_PATH:
		return "%s flies %s" % [STEP_ID, step.replay_path]
	var impacts: Array[int] = record()[2]
	if impacts.is_empty() or step.screenshot_ticks != [impacts[0]]:
		return "screenshots at %s, the bounce is on tick %s" % [step.screenshot_ticks, impacts]
	return ""


## The scripted flight bounces off and never ends a tick inside; the stored
## replay flies to the suite's hash and passes the check.
func test_the_flight_bounces_and_replays_to_its_hash() -> String:
	var flown: Array = record()
	var inside: Array[int] = flown[1]
	if not inside.is_empty():
		return "the ship ended ticks %s inside the reactor" % [inside]
	var step: AcceptanceStep = _step()
	if step == null:
		return "m6 has no step %s" % STEP_ID
	var replay: Replay = Replay.load_file(REPLAY_PATH)
	if replay.error != "":
		return replay.error
	var sim: Sim = replay.run()
	if sim == null:
		return replay.run_error
	var recorded: LocalSession = flown[0]
	if sim.state_hash() != step.expected_hash or sim.state_hash() != recorded.sim.state_hash():
		return "flew to %d; suite expects %d, script %d (re-record: see the top of this file)" % [
			sim.state_hash(), step.expected_hash, recorded.sim.state_hash()]
	var result: Array = CheckFile.judge(sim, {})
	if result[0] != AcceptanceReport.RESULT_PASS:
		return str(result[1])
	return ""


## The check fails a ship that ends inside or past the reactor, and a reactor
## that was destroyed.
func test_the_check_fails_what_it_should() -> String:
	var failures: Array[String] = []
	for case: String in ["inside", "past", "destroyed"]:
		var sim: Sim = Sim.new(0, 1)
		sim.set_reactor(ReactorState.parse_json(REACTOR))
		var ship: ShipState = sim.ships[0]
		ship.position = Vector3(0, 0.5, -11.0)
		if case == "inside":
			ship.position = Vector3(0, 0.5, -13.0)
		elif case == "past":
			ship.position = Vector3(0, 0.5, -20.0)
		else:
			sim.reactor.apply_damage(400.0)
		if CheckFile.judge(sim, {})[0] == AcceptanceReport.RESULT_PASS:
			failures.append("a ship %s passed" % case)
	return "\n".join(failures)


func test_the_step_passes_in_the_scene() -> String:
	var runner: AcceptanceRunner = _run()
	var problem: String = ""
	if runner.reports.is_empty() or not runner.reports[0].passed():
		problem = "exit %d: %s" % [runner.exit_code, "\n".join(runner.messages)]
	elif runner.reports[0].steps.size() != 1:
		problem = "the suite has %d reactor_solid steps" % runner.reports[0].steps.size()
	_done(runner)
	return problem


func _on_quit(code: int) -> void:
	_quit_codes.append(code)


func _run() -> AcceptanceRunner:
	_quit_codes.clear()
	var suite: AcceptanceSuite = AcceptanceSuite.load_file(SUITE_PATH)
	var kept: Array[AcceptanceStep] = []
	for found: AcceptanceStep in suite.steps:
		if found.id == STEP_ID:
			kept.append(found)
	suite.steps = kept
	var suites: Array[AcceptanceSuite] = [suite]
	var runner: AcceptanceRunner = AcceptanceRunner.new()
	runner.quit_callback = _on_quit
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	main.get_node("XRRig").call("build")
	main.call("_ready")
	runner.setup(main, suites, null)
	var frames: int = 0
	while not runner.finished and frames < FRAME_LIMIT:
		runner.process_frame()
		frames += 1
	return runner


func _done(runner: AcceptanceRunner) -> void:
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	if runner.main != null:
		runner.main.free()
	runner.free()
