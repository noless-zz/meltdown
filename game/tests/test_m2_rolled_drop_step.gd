extends RefCounted

## The m2 step for a rolled primary drop (#1918, SLV-1, CMB-1, ARC-2): in a
## session built like the main scene's test tunnel, with the shipped rolls
## table, the bot destroys the first robot, flies through the rolled part it
## drops, slots it into the empty second slot and holds the trigger. The step
## pins the final hash, and `rolled_drop` checks the slot fires the rolled
## numbers.
##
## Re-recording after an intended change (from the repository root; then paste
## the printed hash into `expected_hash` of the step in `acceptance/suites/m2.json`):
##
##     MELTDOWN_RECORD_M2=rolled_drop godot --headless --path game -s res://tests/run_tests.gd

const SUITE_PATH: String = "res://acceptance/suites/m2.json"
const STEP_ID: String = "rolled_drop"
const REPLAY_PATH: String = "res://acceptance/replays/rolled_drop.replay"
const RECORD_SWITCH: String = "MELTDOWN_RECORD_M2"
const RecordSwitch := preload("res://tests/record_switch.gd")
const BothPrimaries := preload("res://tests/test_m2_both_primaries_step.gd")
const RolledDropCheck := preload("res://acceptance/checks/rolled_drop_check.gd")
const Main := preload("res://main.gd")
## A minute of flight; the recording needs well under half of it.
const TICK_LIMIT: int = 3600
## Ticks the trigger is held before the recording ends, enough for the rolled
## slot to fire at least twice at the slowest roll.
const FIRE_TICKS: int = 90
## Robots in the test tunnel; the seed is one that rolls every one's drop, so
## whichever the bot reaches first is rolled.
const TUNNEL_ROBOTS: int = 6
const SEED_SEARCH: int = 5000
const REPLAY_HEADER: String = """# The bot taking a test tunnel robot's rolled primary, slotting it into slot 2 and firing it (#1918).
# Re-record from the repository root, then copy the printed hash into m2.json:
#     MELTDOWN_RECORD_M2=rolled_drop godot --headless --path game -s res://tests/run_tests.gd
"""


static func table() -> PrimaryRolls:
	return RunLevelRules.read_rolls(RunLevelRules.ROLLS_FILE)


## The lowest run seed whose drops by every tunnel robot all roll, or -1.
static func rolling_seed(rolls: PrimaryRolls) -> int:
	for run_seed: int in SEED_SEARCH:
		var all: bool = true
		for serial: int in TUNNEL_ROBOTS:
			all = all and rolls.roll(run_seed, serial) != null
		if all:
			return run_seed
	return -1


## A session like the main scene's in the test tunnel, with the rolls table,
## flown by `BothPrimaries.SlotAndFireSource` until the trigger was held
## FIRE_TICKS, the ship is lost, or TICK_LIMIT.
static func record() -> LocalSession:
	var rolls: PrimaryRolls = table()
	var source: BothPrimaries.SlotAndFireSource = BothPrimaries.SlotAndFireSource.new()
	var session: LocalSession = LocalSession.new(rolling_seed(rolls), source,
		TestTunnel.interior_box(Main.TUNNEL_OFFSET), LocalSession.load_tuning(Main.SHIP_TUNING_PATH),
		LocalSession.load_spawns(Main.ROBOT_SPAWNS_PATH), null, LocalSession.load_parts()) \
		.use_salvage_rules(SpawnLoader.load_salvage_rules())
	session.sim.set_primary_rolls(rolls)
	session.replay.primary_rolls = rolls
	source.sim = session.sim
	source.seek.sim = session.sim
	source.seek.bot = BotPilot.new(session.sim)
	var fire_ticks: int = 0
	while session.sim.ships[0].hull > 0.0 and session.sim.tick < TICK_LIMIT and fire_ticks < FIRE_TICKS:
		var tick: int = session.sim.tick
		session.advance(ShipState.TICK_DT)
		if session.sim.tick != tick and source.slotted:
			fire_ticks += 1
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
	print("Meltdown: recorded %s: seed %d, %d ticks, slots %s, hash %d; put the hash in %s" % [REPLAY_PATH,
		session.sim.run_seed, session.sim.tick, session.sim.ships[0].primary_ids, session.replay.expected_hash,
		SUITE_PATH])
	return ""


func test_m2_suite_has_the_rolled_drop_step() -> String:
	var found: AcceptanceStep = step()
	if found == null:
		return "m2 has no step %s" % STEP_ID
	var wanted: Array[String] = [AcceptanceStep.CHECK_FINAL_HASH, RolledDropCheck.CHECK,
		AcceptanceStep.CHECK_SHIP_ALIVE]
	if found.checks != wanted or found.replay_path != REPLAY_PATH or found.level != "":
		return "%s checks %s flying %s on level '%s'" % [STEP_ID, found.checks, found.replay_path, found.level]
	return ""


## Run twice from the file, the replay ends on the suite's hash and the
## rolled slot fired its rolled numbers.
func test_replay_replays_to_its_hash_firing_the_rolled_numbers() -> String:
	var found: AcceptanceStep = step()
	if found == null:
		return "m2 has no step %s" % STEP_ID
	for attempt: int in 2:
		var replay: Replay = Replay.load_file(REPLAY_PATH)
		if replay.error != "":
			return replay.error
		var sim: Sim = replay.run()
		if sim == null:
			return replay.run_error
		if sim.state_hash() != found.expected_hash or sim.state_hash() != replay.expected_hash:
			return "run %d flew to %d; suite expects %d, replay %d (re-record: see the top of this file)" \
				% [attempt + 1, sim.state_hash(), found.expected_hash, replay.expected_hash]
		var result: Array = RolledDropCheck.judge(Replay.load_file(REPLAY_PATH), {})
		if result[0] != AcceptanceReport.RESULT_PASS:
			return "run %d: %s" % [attempt + 1, result[1]]
	return ""


## The replay pins one flight; this checks the bot as it is now still slots a
## rolled primary and fires it with its rolled numbers.
func test_the_bot_still_fires_a_rolled_primary() -> String:
	var session: LocalSession = record()
	session.replay.expected_hash = session.sim.state_hash()
	var result: Array = RolledDropCheck.judge(Replay.from_text(session.replay.to_text()), {})
	if result[0] != AcceptanceReport.RESULT_PASS:
		return "after %d ticks, hull %.1f, slots %s: %s" % [session.sim.tick,
			session.sim.ships[0].hull, session.sim.ships[0].primary_ids, result[1]]
	return ""


## The check fails a replay without a rolls line, so an unrolled flight cannot pass it.
func test_the_check_needs_the_rolls_line() -> String:
	var replay: Replay = Replay.load_file(REPLAY_PATH)
	replay.primary_rolls = null
	var result: Array = RolledDropCheck.judge(Replay.from_text(replay.to_text()), {})
	if result[0] != AcceptanceReport.RESULT_FAIL or str(result[1]).find("rolls line") < 0:
		return "without the rolls line: %s" % [result]
	return ""
