extends RefCounted

## The m2 step `hull_patch` (#1601, CMB-2, SLV-1, ARC-2, DEV-6): a scripted
## flight in a closed box. The ship backs into the rear wall hard enough to
## dent its hull, shoots an unarmed robot whose drop table holds only the
## shipped hull patch at a certain chance, and flies through the patch; the
## hull rises by the patch's repair. The shipped kind files and pickup rules
## give the patch and its repair, read as a run level reads them.
##
## The ship flies with no shield and a harder wall than the shipped ship, both
## recorded in the replay's tuning line, so one crash is enough to show a full
## repair below the cap.
##
## Re-recording after an intended change (from the repository root; then paste
## the printed hash into `expected_hash` of the step in `acceptance/suites/m2.json`):
##
##     MELTDOWN_RECORD_M2=hull_patch godot --headless --path game -s res://tests/run_tests.gd

const SUITE_PATH: String = "res://acceptance/suites/m2.json"
const STEP_ID: String = "hull_patch"
const REPLAY_PATH: String = "res://acceptance/replays/hull_patch.replay"
const RECORD_SWITCH: String = "MELTDOWN_RECORD_M2"
const SHIP_FILE: String = "res://data/ships/default_ship.json"
const ROBOT_FILE: String = "res://data/robots/drone.json"
const PATCH: String = "hull_patch"
const RecordSwitch := preload("res://tests/record_switch.gd")
const Check := preload("res://acceptance/checks/hull_patch_check.gd")
## The box in millimetres: 8 m across, the ship 6 m from the rear wall and the
## robot 12 m ahead, with room past it to stop.
const BOX_MIN_MM: Vector3i = Vector3i(-4000, -4000, -40000)
const BOX_MAX_MM: Vector3i = Vector3i(4000, 4000, 6000)
const ROBOT_MM: Vector3i = Vector3i(0, 0, -12000)
const TICK_LIMIT: int = 1200
const REPLAY_HEADER: String = """# A dented ship taking a hull patch a robot dropped (#1601).
# Re-record from the repository root, then copy the printed hash into m2.json:
#     MELTDOWN_RECORD_M2=hull_patch godot --headless --path game -s res://tests/run_tests.gd
"""


## Backs into the rear wall, waits, shoots ahead until the robot is gone, then
## flies forward through the heap and coasts to a stop.
class PatchSource extends ShipInputSource:
	var sim: Sim = null
	var phase: int = 0
	var wait: int = 0

	func next_input(_tick: int) -> ShipInput:
		var ship: ShipState = sim.ships[0]
		match phase:
			0:
				if ship.hull < ship.max_hull:
					phase = 1
				return ShipInput.from_floats(Vector3(0.0, 0.0, 1.0), Vector3.ZERO)
			1:
				wait += 1
				if wait >= 60:
					phase = 2
				return ShipInput.new()
			2:
				if sim.robots.is_empty():
					phase = 3
				var shoot: ShipInput = ShipInput.new()
				shoot.fire_primary = true
				return shoot
			3:
				if sim.components.is_empty():
					phase = 4
				return ShipInput.from_floats(Vector3(0.0, 0.0, -0.6), Vector3.ZERO)
		return ShipInput.new()

	func done() -> bool:
		return phase == 4 and sim.ships[0].velocity.length() < 0.5


## The robot: the shipped drone, unarmed and still, dropping only a patch.
static func robot() -> RobotDef:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ROBOT_FILE))
	data["max_speed"] = 0.0
	data["acceleration"] = 0.0
	data["components"] = [{"id": PATCH, "chance": 1.0, "count": [1, 1]}]
	return RobotDef.parse_json(JSON.stringify(data))


static func record() -> LocalSession:
	var tuning: ShipTuning = LocalSession.load_tuning(SHIP_FILE)
	tuning.max_shield = 0.0
	tuning.wall_damage_per_speed = 2.0
	var spawns: Array[RobotSpawn] = [RobotSpawn.new(robot(), ROBOT_MM, Vector3i(0, 0, 1000))]
	var source: PatchSource = PatchSource.new()
	var session: LocalSession = LocalSession.new(0, source,
		BoxBounds.new(Vector3(BOX_MIN_MM) / 1000.0, Vector3(BOX_MAX_MM) / 1000.0), tuning, spawns)
	var rules: ComponentPickup = RunLevelRules.read_components(ComponentList.COMPONENTS_DIR)
	if session.sim.set_component_rules(rules) == "":
		session.replay.component_rules = rules
	source.sim = session.sim
	while not source.done() and session.sim.tick < TICK_LIMIT:
		session.advance(ShipState.TICK_DT)
	return session


static func step() -> AcceptanceStep:
	for found: AcceptanceStep in AcceptanceSuite.load_file(SUITE_PATH).steps:
		if found.id == STEP_ID:
			return found
	return null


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
	print("Meltdown: recorded %s: %d ticks, hull %.2f, hash %d; put the hash in %s" % [REPLAY_PATH,
		session.sim.tick, session.sim.ships[0].hull, session.replay.expected_hash, SUITE_PATH])
	return ""


func test_m2_suite_has_the_hull_patch_step() -> String:
	var found: AcceptanceStep = step()
	if found == null:
		return "m2 has no step %s" % STEP_ID
	var wanted: Array[String] = [AcceptanceStep.CHECK_FINAL_HASH, Check.CHECK]
	if found.checks != wanted or found.replay_path != REPLAY_PATH or found.level != "":
		return "%s checks %s flying %s on level '%s'" % [STEP_ID, found.checks, found.replay_path, found.level]
	return ""


## Run twice from the file, the replay ends on the suite's hash with the patch
## in play (ARC-2), and the check passes: the hull rose by the full repair.
func test_replay_replays_to_its_hash_and_passes() -> String:
	var found: AcceptanceStep = step()
	if found == null:
		return "m2 has no step %s" % STEP_ID
	for attempt: int in 2:
		var replay: Replay = Replay.load_file(REPLAY_PATH)
		if replay.error != "":
			return replay.error
		if replay.parse_version != ReplayRulesLine.REPAIRS_VERSION:
			return "the replay is format version %d, not %d" % [replay.parse_version, ReplayRulesLine.REPAIRS_VERSION]
		var sim: Sim = replay.run()
		if sim == null:
			return replay.run_error
		if sim.state_hash() != found.expected_hash or sim.state_hash() != replay.expected_hash:
			return "run %d flew to %d; suite expects %d, replay %d (re-record: see the top of this file)" \
				% [attempt + 1, sim.state_hash(), found.expected_hash, replay.expected_hash]
		var measured: Dictionary = {}
		var result: Array = Check.judge(replay, measured)
		if result[0] != AcceptanceReport.RESULT_PASS:
			return "run %d: %s" % [attempt + 1, result[1]]
		if measured["hull_after"] - measured["hull_before"] != measured["repair"]:
			return "run %d: the patch was capped (%s), so the step shows no full repair" % [attempt + 1, measured]
	return ""


## The replay pins one flight; this checks the script as it is now still dents
## the hull and mends it with the shipped patch.
func test_the_script_still_takes_a_patch() -> String:
	var session: LocalSession = record()
	var result: Array = Check.judge(session.replay, {})
	if result[0] != AcceptanceReport.RESULT_PASS:
		return "after %d ticks, hull %.1f: %s" % [session.sim.tick, session.sim.ships[0].hull, result[1]]
	return ""


## With the repairs taken out of the replay's rules the patch is banked like a
## component, the hull stays dented and the check fails.
func test_the_check_fails_without_the_repair() -> String:
	var replay: Replay = Replay.load_file(REPLAY_PATH)
	if replay.error != "":
		return replay.error
	replay.component_rules.repairs = {}
	if Check.judge(replay, {})[0] != AcceptanceReport.RESULT_FAIL:
		return "the check passed a replay whose patch repairs nothing"
	return ""
