extends RefCounted

## The m2 step `flare_salvage` (#1729, CMB-5, LGT-1, SLV-1, ARC-2, DEV-6): in the
## test tunnel, under the first run seed whose salvage draw gives a flare, the bot
## destroys the robots, a destroyed robot drops a flare and the hold takes it.
## See `flare_salvage_recorder.gd` for the flight.
##
## Re-recording after an intended change (from the repository root; then paste
## the printed hash into `expected_hash` of the step in `acceptance/suites/m2.json`):
##
##     MELTDOWN_RECORD_M2=flare_salvage godot --headless --path game -s res://tests/run_tests.gd

const SUITE_PATH: String = "res://acceptance/suites/m2.json"
const STEP_ID: String = "flare_salvage"
const REPLAY_PATH: String = "res://acceptance/replays/flare_salvage.replay"
const RECORD_SWITCH: String = "MELTDOWN_RECORD_M2"
const RecordSwitch := preload("res://tests/record_switch.gd")
const Check := preload("res://acceptance/checks/flare_salvage_check.gd")
const Recorder := preload("res://tests/flare_salvage_recorder.gd")
const REPLAY_HEADER: String = """# The bot destroying a robot that drops a flare, and taking it into the hold (#1729).
# Re-record from the repository root, then copy the printed hash into m2.json:
#     MELTDOWN_RECORD_M2=flare_salvage godot --headless --path game -s res://tests/run_tests.gd
"""


static func step() -> AcceptanceStep:
	for found: AcceptanceStep in AcceptanceSuite.load_file(SUITE_PATH).steps:
		if found.id == STEP_ID:
			return found
	return null


## Off unless RECORD_SWITCH is `1` or lists STEP_ID; see the top of this file.
func test_record_when_asked() -> String:
	if not RecordSwitch.asks_for(RECORD_SWITCH, STEP_ID):
		return ""
	var session: LocalSession = Recorder.record()
	session.replay.expected_hash = session.sim.state_hash()
	var file: FileAccess = FileAccess.open(ProjectSettings.globalize_path(REPLAY_PATH), FileAccess.WRITE)
	if file == null:
		return "could not write %s: %s" % [REPLAY_PATH, error_string(FileAccess.get_open_error())]
	file.store_string(REPLAY_HEADER + session.replay.to_text())
	file.close()
	print("Meltdown: recorded %s: seed %d, %d ticks, hold %s, hash %d; put the hash in %s" % [REPLAY_PATH,
		session.sim.run_seed, session.sim.tick, session.sim.ships[0].hold, session.replay.expected_hash,
		SUITE_PATH])
	return ""


func test_m2_suite_has_the_flare_salvage_step() -> String:
	var found: AcceptanceStep = step()
	if found == null:
		return "m2 has no step %s" % STEP_ID
	var wanted: Array[String] = [AcceptanceStep.CHECK_FINAL_HASH, Check.CHECK]
	if found.checks != wanted or found.replay_path != REPLAY_PATH or found.level != "":
		return "%s checks %s flying %s on level '%s'" % [STEP_ID, found.checks, found.replay_path, found.level]
	return ""


## Run twice from the file, the replay ends on the suite's hash, flies under the
## flare seed, and the check passes: a dropped flare reached the hold.
func test_replay_replays_to_its_hash_and_passes() -> String:
	var found: AcceptanceStep = step()
	if found == null:
		return "m2 has no step %s" % STEP_ID
	for attempt: int in 2:
		var replay: Replay = Replay.load_file(REPLAY_PATH)
		if replay.error != "":
			return replay.error
		if replay.run_seed != Recorder.flare_seed():
			return "the replay flies seed %d, the flare seed is %d (re-record: see the top of this file)" % [
				replay.run_seed, Recorder.flare_seed()]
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


## The replay pins one flight; this checks the bot as it is now still takes a flare.
func test_the_bot_still_takes_a_dropped_flare() -> String:
	var session: LocalSession = Recorder.record()
	var result: Array = Check.judge(session.replay, {})
	if result[0] != AcceptanceReport.RESULT_PASS:
		return "after %d ticks, hull %.1f, hold %s: %s" % [session.sim.tick, session.sim.ships[0].hull,
			session.sim.ships[0].hold, result[1]]
	return ""


## Under a seed whose draws give no flare, the same flight fails the check, so
## the step proves the drop came from the salvage table.
func test_the_check_fails_when_no_flare_drops() -> String:
	var replay: Replay = Replay.load_file(REPLAY_PATH)
	if replay.error != "":
		return replay.error
	var other: int = Recorder.flare_seed() + 1
	while other < Recorder.flare_seed() + Recorder.SEED_LIMIT:
		var session: LocalSession = Recorder.tunnel_session(other)
		var flares: bool = false
		for robot: RobotState in session.sim.robots:
			var serial: int = session.sim.robot_serials.get(robot, -1)
			flares = flares or Recorder.flare_in(session.sim, [SalvageDrop.pick(robot.def, other, serial)])
		if not flares:
			break
		other += 1
	replay.run_seed = other
	if Check.judge(replay, {})[0] != AcceptanceReport.RESULT_FAIL:
		return "the check passed under seed %d, whose robots drop no flare" % other
	return ""
