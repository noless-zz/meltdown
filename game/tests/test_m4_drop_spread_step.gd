extends RefCounted

## The m4 step for a spread drop (#2563, CRF-1, SLV-1, ARC-2, DEV-7): in a
## session built like the main scene's test tunnel, with the shipped component
## rules, the bot destroys a robot whose drop is several heaps, waits for them
## to settle, then flies through every one. The step pins the final hash and
## `drop_spread` checks the heaps settled apart and were all taken.
##
## Re-recording after an intended change (from the repository root; then paste
## the printed hash into `expected_hash` of the step in `acceptance/suites/m4.json`):
##
##     MELTDOWN_RECORD_M4=drop_spread godot --headless --path game -s res://tests/run_tests.gd

const SUITE_PATH: String = "res://acceptance/suites/m4.json"
const STEP_ID: String = "drop_spread"
const REPLAY_PATH: String = "res://acceptance/replays/drop_spread.replay"
const RECORD_SWITCH: String = "MELTDOWN_RECORD_M4"
const RULES_PATH: String = "res://data/components/pickup.json"
const RecordSwitch := preload("res://tests/record_switch.gd")
const DropSpreadCheck := preload("res://acceptance/checks/drop_spread_check.gd")
const Main := preload("res://main.gd")
## A minute and a half of flight; the recording needs well under half of it.
const TICK_LIMIT: int = 5400
## Ticks flown on, idle, once every heap of the first drop is taken.
const SETTLE_TICKS: int = 30
const SEED_SEARCH: int = 5000
const REPLAY_HEADER: String = """# The bot destroying a test tunnel robot and flying through its spread drop (#2563).
# Re-record from the repository root, then copy the printed hash into m4.json:
#     MELTDOWN_RECORD_M4=drop_spread godot --headless --path game -s res://tests/run_tests.gd
"""


## The bot until a drop lies in the tunnel, then, once its heaps have
## settled, straight for the nearest heap until none is left; then the bot
## again, until a drop of `DropSpreadCheck.MIN_HEAPS` heaps or more has been
## taken whole, then nothing. Set `sim` once the session exists.
class SpreadSource extends ShipInputSource:
	var sim: Sim = null
	var bot: BotPilot = null
	## True once a drop of MIN_HEAPS heaps or more has been taken whole.
	var done: bool = false
	var _most: int = 0

	func next_input(tick: int) -> ShipInput:
		if sim == null or done:
			return ShipInput.new()
		if sim.components.is_empty():
			if _most >= DropSpreadCheck.MIN_HEAPS:
				done = true
				return ShipInput.new()
			_most = 0
			return bot.next_input(tick)
		_most = maxi(_most, sim.components.size())
		var ship: ShipState = sim.ships[0]
		var nearest: Vector3 = sim.components[0].position
		for item: ComponentItem in sim.components:
			if item.spread_ticks > 0:
				return ShipInput.new()
			if ship.position.distance_to(item.position) < ship.position.distance_to(nearest):
				nearest = item.position
		var local: Vector3 = ship.orientation.inverse() * (nearest - ship.position)
		var thrust: float = 0.5 if local.normalized().z < -0.8 else 0.0
		return ShipInput.from_floats(Vector3(0.0, 0.0, -thrust), BotPilot.turn_towards(local), false)


static func rules() -> ComponentPickup:
	return ComponentPickup.parse_json(FileAccess.get_file_as_string(RULES_PATH))


## Tunnel robots, nearest first, whose drop the seed must make several heaps:
## the first, as a heap of three or more from each of several is rarer than
## one seed in 5000.
const NEAR_ROBOTS: int = 1


## The lowest run seed whose drop from each of the NEAR_ROBOTS nearest tunnel
## robots with a table of `DropSpreadCheck.MIN_HEAPS` lines or more is at
## least that many heaps, so the bot need not go deep into the tunnel for one,
## or -1.
static func spreading_seed(spawns: Array[RobotSpawn], pickup: ComponentPickup) -> int:
	for run_seed: int in SEED_SEARCH:
		var all: bool = true
		var counted: int = 0
		for serial: int in spawns.size():
			if counted >= NEAR_ROBOTS or not all:
				break
			if spawns[serial].def.components.size() < DropSpreadCheck.MIN_HEAPS:
				continue
			counted += 1
			var heaps: int = ComponentPickup.roll(spawns[serial].def, run_seed, serial, Vector3.ZERO,
				pickup).size()
			all = heaps >= DropSpreadCheck.MIN_HEAPS
		if all:
			return run_seed
	return -1


## A session like the main scene's in the test tunnel, with the shipped
## component rules, flown by `SpreadSource` until a drop of several heaps is
## taken and SETTLE_TICKS more have passed, the ship is lost, or TICK_LIMIT.
static func record() -> LocalSession:
	var pickup: ComponentPickup = rules()
	var spawns: Array[RobotSpawn] = LocalSession.load_spawns(Main.ROBOT_SPAWNS_PATH)
	var source: SpreadSource = SpreadSource.new()
	var session: LocalSession = LocalSession.new(spreading_seed(spawns, pickup), source,
		TestTunnel.interior_box(Main.TUNNEL_OFFSET), LocalSession.load_tuning(Main.SHIP_TUNING_PATH),
		spawns, null, LocalSession.load_parts()).use_salvage_rules(SpawnLoader.load_salvage_rules())
	session.sim.set_component_rules(pickup)
	session.replay.component_rules = pickup
	source.sim = session.sim
	source.bot = BotPilot.new(session.sim)
	var after: int = 0
	while after < SETTLE_TICKS and session.sim.ships[0].hull > 0.0 and session.sim.tick < TICK_LIMIT:
		var tick: int = session.sim.tick
		session.advance(ShipState.TICK_DT)
		if session.sim.tick != tick and source.done:
			after += 1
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
	print("Meltdown: recorded %s: seed %d, %d ticks, collected %s, hash %d; put the hash in %s" % [
		REPLAY_PATH, session.sim.run_seed, session.sim.tick, session.sim.collected,
		session.replay.expected_hash, SUITE_PATH])
	return ""


func test_m4_suite_has_the_drop_spread_step() -> String:
	var found: AcceptanceStep = step()
	if found == null:
		return "m4 has no step %s" % STEP_ID
	var wanted: Array[String] = [AcceptanceStep.CHECK_FINAL_HASH, AcceptanceStep.CHECK_NO_SCRIPT_ERRORS,
		DropSpreadCheck.CHECK, AcceptanceStep.CHECK_SHIP_ALIVE]
	if found.checks != wanted or found.replay_path != REPLAY_PATH or found.level != "":
		return "%s checks %s flying %s on level '%s'" % [STEP_ID, found.checks, found.replay_path, found.level]
	return ""


## Run twice from the file, the replay ends on the suite's hash, carries the
## shipped spread, and `drop_spread` passes.
func test_replay_replays_to_its_hash_with_the_drop_spread_and_taken() -> String:
	var found: AcceptanceStep = step()
	if found == null:
		return "m4 has no step %s" % STEP_ID
	for attempt: int in 2:
		var replay: Replay = Replay.load_file(REPLAY_PATH)
		if replay.error != "":
			return replay.error
		if replay.component_rules == null \
				or replay.component_rules.values_hash() != rules().values_hash():
			return "the replay does not carry the shipped component rules"
		var sim: Sim = replay.run()
		if sim == null:
			return replay.run_error
		if sim.state_hash() != found.expected_hash or sim.state_hash() != replay.expected_hash:
			return "run %d flew to %d; suite expects %d, replay %d (re-record: see the top of this file)" \
				% [attempt + 1, sim.state_hash(), found.expected_hash, replay.expected_hash]
		var result: Array = DropSpreadCheck.judge(Replay.load_file(REPLAY_PATH), {})
		if result[0] != AcceptanceReport.RESULT_PASS:
			return "run %d: %s" % [attempt + 1, result[1]]
	return ""


## The replay pins one flight; this checks the bot as it is now still spreads
## and takes a whole drop.
func test_the_bot_still_takes_a_spread_drop() -> String:
	var session: LocalSession = record()
	var result: Array = DropSpreadCheck.judge(Replay.from_text(session.replay.to_text()), {})
	if result[0] != AcceptanceReport.RESULT_PASS:
		return "%s after %d ticks, hull %.1f" % [result[1], session.sim.tick, session.sim.ships[0].hull]
	return ""


## The check fails a flight whose drops do not spread.
func test_the_check_fails_without_a_spread() -> String:
	var replay: Replay = Replay.new()
	replay.component_rules = ComponentPickup.parse_json("{\"pickup_reach\": 2.5}")
	var result: Array = DropSpreadCheck.judge(Replay.from_text(replay.to_text()), {})
	if result[0] != AcceptanceReport.RESULT_FAIL or not str(result[1]).contains("do not spread"):
		return "a flight without a spread gave %s" % [result]
	return ""
