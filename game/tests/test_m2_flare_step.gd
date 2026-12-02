extends RefCounted

## The m2 step for flares (#1603, CMB-5, LGT-1, ARC-2, DEV-6): in a session
## built like the main scene's test tunnel, flown with the test ship file that
## carries a flare (the default ship's secondaries stay empty, so no other
## replay moves), one scripted launch down the tunnel, then flight on until the
## flare has stuck to the far wall and burnt for a moment. `flare_lights`
## passes when that flare is lit and in view.
##
## Re-recording after an intended change (from the repository root; then paste
## the printed hash into `expected_hash` of the step in `acceptance/suites/m2.json`):
##
##     MELTDOWN_RECORD_M2=flare_lights godot --headless --path game -s res://tests/run_tests.gd

const SUITE_PATH: String = "res://acceptance/suites/m2.json"
const SHIP_PATH: String = "res://acceptance/ships/flare_test_ship.json"
const STEP_ID: String = "flare_lights"
const REPLAY_PATH: String = "res://acceptance/replays/flare_lights.replay"
const RECORD_SWITCH: String = "MELTDOWN_RECORD_M2"
const RecordSwitch := preload("res://tests/record_switch.gd")
const Check := preload("res://acceptance/checks/flare_lights_check.gd")
const Main := preload("res://main.gd")
## Ticks the flare may fly before it must have stuck.
const TICK_LIMIT: int = 600
## Ticks flown on after it stuck, so the budget has faded its light in.
const AFTER_STICK_TICKS: int = 45
const HEADER: String = """# One scripted flare launch down the test tunnel; the flare sticks to the far wall and burns (#1603).
# Re-record from the repository root, then copy the printed hash into m2.json:
#     MELTDOWN_RECORD_M2=flare_lights godot --headless --path game -s res://tests/run_tests.gd
"""


## The secondary trigger held on the first tick only; the ship drifts still.
class LaunchOnceSource extends ShipInputSource:
	func next_input(tick: int) -> ShipInput:
		var input: ShipInput = ShipInput.new()
		input.fire_secondary = tick == 0
		return input


static func record() -> LocalSession:
	var session: LocalSession = LocalSession.new(0, LaunchOnceSource.new(),
		TestTunnel.interior_box(Main.TUNNEL_OFFSET), LocalSession.load_tuning(SHIP_PATH),
		LocalSession.load_spawns(Main.ROBOT_SPAWNS_PATH), null, LocalSession.load_parts()) \
		.use_salvage_rules(SpawnLoader.load_salvage_rules())
	var stuck_at: int = -1
	while session.sim.tick < TICK_LIMIT and session.sim.ships[0].hull > 0.0:
		session.advance(ShipState.TICK_DT)
		if stuck_at < 0 and not session.sim.flares.is_empty():
			stuck_at = session.sim.tick
		if stuck_at >= 0 and session.sim.tick >= stuck_at + AFTER_STICK_TICKS:
			break
	return session


static func step() -> AcceptanceStep:
	for found: AcceptanceStep in AcceptanceSuite.load_file(SUITE_PATH).steps:
		if found.id == STEP_ID:
			return found
	return null


## Off unless RECORD_SWITCH is `1` or lists the step; see the top of this file.
func test_record_when_asked() -> String:
	if not RecordSwitch.asks_for(RECORD_SWITCH, STEP_ID):
		return ""
	var session: LocalSession = record()
	session.replay.expected_hash = session.sim.state_hash()
	var file: FileAccess = FileAccess.open(ProjectSettings.globalize_path(REPLAY_PATH), FileAccess.WRITE)
	if file == null:
		return "could not write %s: %s" % [REPLAY_PATH, error_string(FileAccess.get_open_error())]
	file.store_string(HEADER + session.replay.to_text())
	file.close()
	print("Meltdown: recorded %s: %d ticks, hash %d; put the hash in %s" % [REPLAY_PATH, session.sim.tick,
		session.replay.expected_hash, SUITE_PATH])
	return ""


func test_m2_suite_has_the_flare_step() -> String:
	var found: AcceptanceStep = step()
	if found == null:
		return "m2 has no step %s" % STEP_ID
	var wanted: Array[String] = [AcceptanceStep.CHECK_FINAL_HASH, STEP_ID]
	if found.checks != wanted or found.replay_path != REPLAY_PATH or found.level != "":
		return "%s checks %s flying %s on level '%s'" % [STEP_ID, found.checks, found.replay_path, found.level]
	if found.expected_hash == Replay.NO_HASH:
		return "%s pins no hash" % STEP_ID
	return ""


## Run twice from the file, the replay ends on the suite's hash and passes its check.
func test_the_replay_flies_to_its_hash_and_passes() -> String:
	var found: AcceptanceStep = step()
	if found == null:
		return "m2 has no step %s" % STEP_ID
	for attempt: int in 2:
		var replay: Replay = Replay.load_file(found.replay_path)
		if replay.error != "":
			return replay.error
		var sim: Sim = replay.run()
		if sim == null:
			return replay.run_error
		if sim.state_hash() != found.expected_hash or sim.state_hash() != replay.expected_hash:
			return "run %d flew to %d; suite expects %d, replay %d (re-record: see the top of this file)" \
				% [attempt + 1, sim.state_hash(), found.expected_hash, replay.expected_hash]
		var result: Array = Check.judge(replay, {})
		if result[0] != AcceptanceReport.RESULT_PASS:
			return "run %d: %s" % [attempt + 1, result[1]]
	return ""


## The replay pins one flight; this checks the launch and the rule as they are now still pass.
func test_a_fresh_flight_still_passes() -> String:
	var result: Array = Check.judge(Replay.from_text(record().replay.to_text()), {})
	return "" if result[0] == AcceptanceReport.RESULT_PASS else result[1]


## The check fails a flight with no flare, so it cannot pass by accident.
func test_the_check_fails_without_a_launch() -> String:
	var replay: Replay = Replay.from_text(record().replay.to_text())
	for frame: Array in replay.frames:
		for input: ShipInput in frame:
			input.fire_secondary = false
	var result: Array = Check.judge(replay, {})
	return "" if result[0] == AcceptanceReport.RESULT_FAIL else "a flight without a launch passed: %s" % result[1]


func test_only_the_flare_test_ship_carries_a_flare() -> String:
	var plain: ShipTuning = LocalSession.load_tuning(Main.SHIP_TUNING_PATH)
	if plain.error != "" or str(plain.loadout.secondary_ids) != str(["", ""]):
		return "the default ship's secondaries are %s (%s)" % [plain.loadout.secondary_ids, plain.error]
	var ship: ShipTuning = LocalSession.load_tuning(SHIP_PATH)
	if ship.error != "":
		return ship.error
	var flare: WeaponDef = ship.loadout.secondary_weapons[0]
	if flare == null or not flare.is_flare():
		return "the flare test ship's first secondary is not a flare"
	return ""
