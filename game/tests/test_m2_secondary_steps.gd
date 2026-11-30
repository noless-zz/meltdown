extends RefCounted

## The m2 steps for the secondary weapons (#1553, CMB-1, ARC-2, DEV-6): in a
## session built like the main scene's test tunnel, flown with the test ship
## file that carries both secondaries (the default ship's stay empty, so no
## other replay moves), `secondary_fire` destroys a robot with secondary shots
## alone and `secondary_empty` fires both slots dry and presses again.
##
## Re-recording after an intended change (from the repository root; then paste
## the printed hash into `expected_hash` of the step in `acceptance/suites/m2.json`):
##
##     MELTDOWN_RECORD_M2=secondary_fire,secondary_empty godot --headless --path game -s res://tests/run_tests.gd

const SUITE_PATH: String = "res://acceptance/suites/m2.json"
const SHIP_PATH: String = "res://acceptance/ships/secondary_test_ship.json"
const FIRE_STEP: String = "secondary_fire"
const EMPTY_STEP: String = "secondary_empty"
const REPLAY_DIR: String = "res://acceptance/replays/"
const RECORD_SWITCH: String = "MELTDOWN_RECORD_M2"
const RecordSwitch := preload("res://tests/record_switch.gd")
const Check := preload("res://acceptance/checks/secondary_fire_check.gd")
const Main := preload("res://main.gd")
## A minute of flight at most.
const TICK_LIMIT: int = 3600
## Ticks flown on after the first robot is destroyed, so its end is in the replay.
const AFTER_KILL_TICKS: int = 30
## `secondary_empty`: ticks with the trigger let go once both slots are dry,
## then ticks pressing it again.
const RELEASE_TICKS: int = 20
const PRESS_TICKS: int = 20
const HEADERS: Dictionary = {
	FIRE_STEP: "# The bot destroying a test tunnel robot with secondary shots alone (#1553).\n",
	EMPTY_STEP: "# Both secondary slots fired dry in the test tunnel, then the trigger pressed again (#1553).\n",
}
const RE_RECORD: String = """# Re-record from the repository root, then copy the printed hash into m2.json:
#     MELTDOWN_RECORD_M2=%s godot --headless --path game -s res://tests/run_tests.gd
"""


## The bot's flight with its trigger moved to the secondaries: it aims and
## fires as at a robot, and only the secondaries shoot.
class SecondaryBotSource extends ShipInputSource:
	var bot: BotPilot = null

	func next_input(tick: int) -> ShipInput:
		if bot == null:
			return ShipInput.new()
		var input: ShipInput = bot.next_input(tick)
		input.fire_secondary = input.fire_primary
		input.fire_primary = false
		return input


## Holds the secondary trigger still until every slot is dry, lets it go for
## RELEASE_TICKS, then presses it for PRESS_TICKS.
class DryFireSource extends ShipInputSource:
	var sim: Sim = null
	var dry_at: int = -1

	func next_input(tick: int) -> ShipInput:
		var input: ShipInput = ShipInput.new()
		if sim == null:
			return input
		if dry_at < 0 and sim.ships[0].secondary.ammo.all(func(rounds: int) -> bool: return rounds == 0):
			dry_at = tick
		input.fire_secondary = dry_at < 0 or tick >= dry_at + RELEASE_TICKS
		return input

	func done(tick: int) -> bool:
		return dry_at >= 0 and tick >= dry_at + RELEASE_TICKS + PRESS_TICKS


static func _session(source: ShipInputSource) -> LocalSession:
	return LocalSession.new(0, source, TestTunnel.interior_box(Main.TUNNEL_OFFSET),
		LocalSession.load_tuning(SHIP_PATH), LocalSession.load_spawns(Main.ROBOT_SPAWNS_PATH),
		null, LocalSession.load_parts()).use_salvage_rules(SpawnLoader.load_salvage_rules())


## `secondary_fire`: the bot flies until AFTER_KILL_TICKS after the first robot
## is destroyed, the ship is lost, or TICK_LIMIT.
static func record_fire() -> LocalSession:
	var source: SecondaryBotSource = SecondaryBotSource.new()
	var session: LocalSession = _session(source)
	source.bot = BotPilot.new(session.sim)
	var robots: int = session.sim.robots.size()
	var killed_at: int = -1
	while session.sim.ships[0].hull > 0.0 and session.sim.tick < TICK_LIMIT:
		session.advance(ShipState.TICK_DT)
		# Destroyed robots leave `robots` at the end of their tick.
		if killed_at < 0 and session.sim.robots.size() < robots:
			killed_at = session.sim.tick
		if killed_at >= 0 and session.sim.tick >= killed_at + AFTER_KILL_TICKS:
			break
	return session


## `secondary_empty`: see `DryFireSource`.
static func record_empty() -> LocalSession:
	var source: DryFireSource = DryFireSource.new()
	var session: LocalSession = _session(source)
	source.sim = session.sim
	while not source.done(session.sim.tick) and session.sim.ships[0].hull > 0.0 \
			and session.sim.tick < TICK_LIMIT:
		session.advance(ShipState.TICK_DT)
	return session


static func step(id: String) -> AcceptanceStep:
	for found: AcceptanceStep in AcceptanceSuite.load_file(SUITE_PATH).steps:
		if found.id == id:
			return found
	return null


static func _write(id: String, session: LocalSession) -> String:
	session.replay.expected_hash = session.sim.state_hash()
	var path: String = REPLAY_DIR + id + ".replay"
	var file: FileAccess = FileAccess.open(ProjectSettings.globalize_path(path), FileAccess.WRITE)
	if file == null:
		return "could not write %s: %s" % [path, error_string(FileAccess.get_open_error())]
	file.store_string(HEADERS[id] + RE_RECORD % id + session.replay.to_text())
	file.close()
	print("Meltdown: recorded %s: %d ticks, hash %d; put the hash in %s" % [path, session.sim.tick,
		session.replay.expected_hash, SUITE_PATH])
	return ""


## Off unless RECORD_SWITCH is `1` or lists the step; see the top of this file.
func test_record_when_asked() -> String:
	if RecordSwitch.asks_for(RECORD_SWITCH, FIRE_STEP):
		var problem: String = _write(FIRE_STEP, record_fire())
		if problem != "":
			return problem
	if RecordSwitch.asks_for(RECORD_SWITCH, EMPTY_STEP):
		return _write(EMPTY_STEP, record_empty())
	return ""


func test_m2_suite_has_both_secondary_steps() -> String:
	for id: String in [FIRE_STEP, EMPTY_STEP]:
		var found: AcceptanceStep = step(id)
		if found == null:
			return "m2 has no step %s" % id
		var wanted: Array[String] = [AcceptanceStep.CHECK_FINAL_HASH, id]
		if found.checks != wanted or found.replay_path != REPLAY_DIR + id + ".replay" or found.level != "":
			return "%s checks %s flying %s on level '%s'" % [id, found.checks, found.replay_path, found.level]
		if found.expected_hash == Replay.NO_HASH:
			return "%s pins no hash" % id
	return ""


## Run twice from the file, each replay ends on the suite's hash and passes its check.
func test_replays_fly_to_their_hash_and_pass() -> String:
	for id: String in [FIRE_STEP, EMPTY_STEP]:
		var found: AcceptanceStep = step(id)
		if found == null:
			return "m2 has no step %s" % id
		for attempt: int in 2:
			var replay: Replay = Replay.load_file(found.replay_path)
			if replay.error != "":
				return replay.error
			var sim: Sim = replay.run()
			if sim == null:
				return replay.run_error
			if sim.state_hash() != found.expected_hash or sim.state_hash() != replay.expected_hash:
				return "%s run %d flew to %d; suite expects %d, replay %d (re-record: see the top of this file)" \
					% [id, attempt + 1, sim.state_hash(), found.expected_hash, replay.expected_hash]
			var measurements: Dictionary = {}
			var result: Array = (Check.judge_fire(replay, measurements) if id == FIRE_STEP
				else Check.judge_empty(replay, measurements))
			if result[0] != AcceptanceReport.RESULT_PASS:
				return "%s run %d: %s" % [id, attempt + 1, result[1]]
	return ""


## The replays pin one flight each; this checks the bot and the rule as they
## are now still pass.
func test_fresh_flights_still_pass() -> String:
	var fire: Replay = Replay.from_text(record_fire().replay.to_text())
	var result: Array = Check.judge_fire(fire, {})
	if result[0] != AcceptanceReport.RESULT_PASS:
		return "secondary_fire: %s" % result[1]
	var empty: Replay = Replay.from_text(record_empty().replay.to_text())
	result = Check.judge_empty(empty, {})
	if result[0] != AcceptanceReport.RESULT_PASS:
		return "secondary_empty: %s" % result[1]
	return ""


## The default ship's secondary slots stay empty, so its flights and pinned
## hashes are untouched; the test ship carries both secondaries.
func test_only_the_test_ship_carries_secondaries() -> String:
	var plain: ShipTuning = LocalSession.load_tuning(Main.SHIP_TUNING_PATH)
	if plain.error != "" or str(plain.loadout.secondary_ids) != str(["", ""]):
		return "the default ship's secondaries are %s (%s)" % [plain.loadout.secondary_ids, plain.error]
	var test_ship: ShipTuning = LocalSession.load_tuning(SHIP_PATH)
	if test_ship.error != "":
		return test_ship.error
	if str(test_ship.loadout.secondary_ids) != str(["breaker_charge", "wisp_seeker"]):
		return "the test ship carries %s" % [test_ship.loadout.secondary_ids]
	for weapon: WeaponDef in test_ship.loadout.secondary_weapons:
		if weapon == null or not weapon.is_secondary():
			return "a test ship secondary did not resolve"
	return ""
