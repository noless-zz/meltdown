extends RefCounted

## The m6 `secondary_sight` step (#3157, CMB-1, CMB-6, DEV-6, decision record
## 0005), run through the acceptance runner in the main scene as the suite runs
## it: the sight on the nose on all four presets, a picture of each and one with
## the guns to the side; and the check fails a sight that follows the guns.
##
## The replay hovers in the test tunnel with a Breaker Charge and a Wisp Seeker,
## unfired, and look-aim turns the guns to the right. Re-record from the
## repository root, then copy the printed hash into `suites/m6/look.json`:
##
##     MELTDOWN_RECORD_M6=secondary_sight godot --headless --path game -s res://tests/run_tests.gd

const STEP_ID: String = "secondary_sight"
const CHECK_SCRIPT: String = "res://acceptance/checks/secondary_sight_check.gd"
const FRAME_LIMIT: int = 2400
const REPLAY_PATH: String = "res://acceptance/replays/secondary_sight.replay"
const SHIP_PATH: String = "res://acceptance/ships/secondary_test_ship.json"
const RECORD_SWITCH: String = "MELTDOWN_RECORD_M6"
const RecordSwitch := preload("res://tests/record_switch.gd")
const Main := preload("res://main.gd")
const TICKS: int = 60
const AIM_FROM_TICK: int = 30
const AIM_DEGREES_RIGHT: float = 15.0
const REPLAY_HEADER: String = """# Hovering in the test tunnel, look-aim to the right, secondaries unfired (#3157).
# Re-record from the repository root, then copy the printed hash into m6/look.json:
#     MELTDOWN_RECORD_M6=secondary_sight godot --headless --path game -s res://tests/run_tests.gd
"""


class AimSource:
	extends ShipInputSource

	func next_input(tick: int) -> ShipInput:
		var input: ShipInput = ShipInput.new()
		if tick >= AIM_FROM_TICK:
			input.aim_q = ShipInput.aim_q_from(LookAim.NOSE.rotated(Vector3.UP, -deg_to_rad(AIM_DEGREES_RIGHT)))
		return input


## A sight that goes where the primaries point.
class FollowingSight:
	extends SecondarySight

	func show_sight(pose: Transform3D, ship: ShipState, sim: Sim, robots: Array[RobotState], shown: bool = true,
			teammates: Array[Vector4] = []) -> void:
		super(pose, ship, sim, robots, shown, teammates)
		transform = AimReticle.placed(pose, ship.gun_direction, shown_distance)


static func _step() -> AcceptanceStep:
	var suites: Array[AcceptanceSuite] = AcceptanceSuite.load_named("m6")
	if suites.size() != 1 or suites[0].error != "":
		return null
	for found: AcceptanceStep in suites[0].steps:
		if found.id == STEP_ID:
			return found
	return null


static func record() -> LocalSession:
	var robots: Array[RobotSpawn] = []
	var session: LocalSession = LocalSession.new(0, AimSource.new(), TestTunnel.interior_box(Main.TUNNEL_OFFSET),
		LocalSession.load_tuning(SHIP_PATH), robots)
	var aim: LookAim = LookAim.parse_json(FileAccess.get_file_as_string("res://data/aim/look_aim.json"))
	if session.sim.set_look_aim(aim) == "":
		session.replay.look_aim = aim
	while session.sim.tick < TICKS:
		session.advance(ShipState.TICK_DT)
	return session


## Off unless RECORD_SWITCH is `1` or lists STEP_ID; see the top of this file.
func test_record_when_asked() -> String:
	if not RecordSwitch.asks_for(RECORD_SWITCH, STEP_ID):
		return ""
	var session: LocalSession = record()
	session.replay.expected_hash = session.sim.state_hash()
	var file: FileAccess = FileAccess.open(ProjectSettings.globalize_path(REPLAY_PATH), FileAccess.WRITE)
	if file == null:
		return "could not write %s: %s" % [REPLAY_PATH, error_string(FileAccess.get_open_error())]
	file.store_string(REPLAY_HEADER + session.replay.to_text())
	file.close()
	print("Meltdown: recorded %s: hash %d" % [REPLAY_PATH, session.replay.expected_hash])
	return ""


func test_the_runner_passes_the_step_with_its_pictures() -> String:
	var found: AcceptanceStep = _step()
	if found == null:
		return "m6 has no %s step" % STEP_ID
	if found.checks != (["final_hash", STEP_ID, "no_script_errors"] as Array[String]):
		return "the step checks %s" % [found.checks]
	var suite: AcceptanceSuite = AcceptanceSuite.new()
	suite.name = "m6"
	suite.steps.append(found)
	var suites: Array[AcceptanceSuite] = [suite]
	var runner: AcceptanceRunner = AcceptanceRunner.new()
	runner.quit_callback = func(_code: int) -> void: pass
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	main.get_node("XRRig").call("build")
	main.call("_ready")
	runner.setup(main, suites, null)
	var words: PictureWordsStood = PictureWordsStood.new(runner)
	var frames: int = 0
	while not runner.finished and frames < FRAME_LIMIT:
		runner.process_frame()
		words.frame_ended()
		frames += 1
	var problem: String = words.problem(5)
	if not runner.finished or runner.exit_code != AcceptanceRunner.EXIT_PASS:
		problem = "exit %d: %s" % [runner.exit_code, "\n".join(runner.messages)]
	else:
		var shots: String = str((runner.reports[0].steps[0]["measurements"] as Dictionary).get("screenshots", ""))
		for file: String in ["preset1", "preset2", "preset3", "preset4", "look_aim_side"]:
			if problem == "" and not shots.contains("%s_%s.png" % [STEP_ID, file]):
				problem = "no %s among the screenshots %s" % [file, shots]
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	main.free()
	runner.free()
	return problem


func test_the_check_fails_no_sight_and_one_that_follows_the_guns() -> String:
	var check: GDScript = load(CHECK_SCRIPT)
	var session: LocalSession = LevelStart.tunnel_session(LatestInputSource.new())
	var ship: ShipState = session.sim.ships[0]
	var world: Node3D = Node3D.new()
	var sights: CombatSights = CombatSights.new()
	sights.attach(world)
	sights.secondary_sight.free()
	sights.secondary_sight = FollowingSight.new()
	world.add_child(sights.secondary_sight)
	var nothing: Callable = func(_value: Variant) -> String: return ""
	var none: Array = check.judge_presets(sights, session, {}, nothing, 1, nothing)
	ship.secondary_slots[0] = WeaponDef.parse_json(FileAccess.get_file_as_string("res://data/weapons/breaker_charge.json"))
	ship.secondary.fill(ship.secondary_slots)
	session.reset_ship_snapshots()
	session.current_ship().gun_direction = LookAim.NOSE.rotated(Vector3.UP, -deg_to_rad(AIM_DEGREES_RIGHT))
	sights.feed(session, Transform3D(ship.orientation, ship.position))
	var follows: Array = check.judge_presets(sights, session, {}, nothing, 1, nothing)
	world.free()
	if none[0] != AcceptanceReport.RESULT_FAIL or not str(none[1]).contains("never showed"):
		return "no sight gave %s" % [none]
	if follows[0] != AcceptanceReport.RESULT_FAIL or not str(follows[1]).contains("in flight: the sight is 15.0 degrees"):
		return "a sight on the guns gave %s" % [follows]
	return ""
