extends RefCounted

## The m2 step `secondary_salvage` (#1646, SLV-1, CMB-1, ARC-2, DEV-6): in a
## session built like the main scene's test tunnel, with the default ship and
## the shipped robot and weapon files, the bot fights until a robot drops a
## secondary, flies through it so it is pulled into the hold, clicks it into
## an empty secondary slot and fires it on the secondary trigger. Primary
## parts it takes on the way are slotted or dumped, so the hold is free.
##
## Re-recording after an intended change (from the repository root; then paste
## the printed hash into `expected_hash` of the step in `acceptance/suites/m2.json`):
##
##     MELTDOWN_RECORD_M2=secondary_salvage godot --headless --path game -s res://tests/run_tests.gd

const SUITE_PATH: String = "res://acceptance/suites/m2.json"
const STEP_ID: String = "secondary_salvage"
const REPLAY_PATH: String = "res://acceptance/replays/secondary_salvage.replay"
const RECORD_SWITCH: String = "MELTDOWN_RECORD_M2"
const RecordSwitch := preload("res://tests/record_switch.gd")
const Check := preload("res://acceptance/checks/secondary_salvage_check.gd")
const Main := preload("res://main.gd")
## Two minutes of flight at most.
const TICK_LIMIT: int = 7200
## Ticks flown on, idle, after the first secondary shot, so the step ends settled.
const SETTLE_TICKS: int = 30
const REPLAY_HEADER: String = """# The bot taking a robot's secondary, slotting it and firing it (#1646).
# Re-record from the repository root, then copy the printed hash into m2.json:
#     MELTDOWN_RECORD_M2=secondary_salvage godot --headless --path game -s res://tests/run_tests.gd
"""


## The bot, except that it goes for a floating secondary when one is free,
## clears any primary part from the hold, slots the secondary and then fires
## the secondaries where the bot would fire its guns.
class SalvageSource extends ShipInputSource:
	var sim: Sim = null
	var bot: BotPilot = null
	## Set once the secondary is slotted.
	var slotted: bool = false
	## Set once a secondary shot has left the ship.
	var fired: bool = false

	func next_input(tick: int) -> ShipInput:
		if sim == null:
			return ShipInput.new()
		var ship: ShipState = sim.ships[0]
		if not fired and slotted:
			fired = ship.secondary.cooldowns.any(func(ticks: int) -> bool: return ticks > 0)
		if fired:
			return ShipInput.new()
		if slotted:
			var input: ShipInput = bot.next_input(tick)
			input.fire_secondary = true
			input.fire_primary = false
			return input
		if not ship.hold.is_empty() and not ship.slot_was_held and ship.slot_choice_was == ShipInput.SLOT_CHOICE_NONE:
			return _clear_hold(ship)
		var target: SalvageItem = _secondary_target()
		if target == null or not ship.hold.is_empty():
			var fight: ShipInput = bot.next_input(tick)
			fight.slot_held = false
			return fight
		var local: Vector3 = ship.orientation.inverse() * (target.position - ship.position)
		var thrust: float = 0.6 if local.normalized().z < -0.8 else 0.0
		return ShipInput.from_floats(Vector3(0.0, 0.0, -thrust), BotPilot.turn_towards(local), false)

	## A fresh click for a secondary or a primary with a slot free, else a dump.
	func _clear_hold(ship: ShipState) -> ShipInput:
		var input: ShipInput = ShipInput.new()
		var held: WeaponDef = sim.part(ship.hold[0])
		if held != null and held.is_secondary():
			slotted = true
			input.slot_held = true
		elif ship.primary_slots.has(null):
			input.slot_held = true
		else:
			input.slot_choice = ShipInput.SLOT_CHOICE_DUMP
		return input

	func _secondary_target() -> SalvageItem:
		for item: SalvageItem in sim.salvage:
			var weapon: WeaponDef = sim.part(item.part_id)
			if item.ignored_ship < 0 and weapon != null and weapon.is_secondary():
				return item
		return null


## A session like the main scene's in the test tunnel, flown by `SalvageSource`
## until SETTLE_TICKS after the first secondary shot, the ship is lost, or TICK_LIMIT.
static func record() -> LocalSession:
	var source: SalvageSource = SalvageSource.new()
	var session: LocalSession = LocalSession.new(0, source, TestTunnel.interior_box(Main.TUNNEL_OFFSET),
		LocalSession.load_tuning(Main.SHIP_TUNING_PATH), LocalSession.load_spawns(Main.ROBOT_SPAWNS_PATH),
		null, LocalSession.load_parts()).use_salvage_rules(SpawnLoader.load_salvage_rules())
	source.sim = session.sim
	source.bot = BotPilot.new(session.sim)
	var settled: int = 0
	while settled < SETTLE_TICKS and session.sim.ships[0].hull > 0.0 and session.sim.tick < TICK_LIMIT:
		var tick: int = session.sim.tick
		session.advance(ShipState.TICK_DT)
		if session.sim.tick != tick and source.fired:
			settled += 1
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
	print("Meltdown: recorded %s: %d ticks, secondaries %s, hash %d; put the hash in %s" % [REPLAY_PATH,
		session.sim.tick, session.sim.ships[0].secondary.ids, session.replay.expected_hash, SUITE_PATH])
	return ""


func test_m2_suite_has_the_secondary_salvage_step() -> String:
	var found: AcceptanceStep = step()
	if found == null:
		return "m2 has no step %s" % STEP_ID
	var wanted: Array[String] = [AcceptanceStep.CHECK_FINAL_HASH, Check.CHECK]
	if found.checks != wanted or found.replay_path != REPLAY_PATH or found.level != "":
		return "%s checks %s flying %s on level '%s'" % [STEP_ID, found.checks, found.replay_path, found.level]
	return ""


## Run twice from the file, the replay ends on the suite's hash, and the check
## passes: a dropped secondary was held, slotted and fired.
func test_replay_replays_to_its_hash_and_passes() -> String:
	var found: AcceptanceStep = step()
	if found == null:
		return "m2 has no step %s" % STEP_ID
	for attempt: int in 2:
		var replay: Replay = Replay.load_file(REPLAY_PATH)
		if replay.error != "":
			return replay.error
		if replay.parse_version != ReplayPartLines.SECONDARY_PART_VERSION:
			return "the replay is format version %d, not %d" % [replay.parse_version,
				ReplayPartLines.SECONDARY_PART_VERSION]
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


## The replay pins one flight; this checks the bot as it is now still takes,
## slots and fires a secondary.
func test_the_bot_still_takes_slots_and_fires_a_secondary() -> String:
	var session: LocalSession = record()
	var result: Array = Check.judge(session.replay, {})
	if result[0] != AcceptanceReport.RESULT_PASS:
		return "after %d ticks, hull %.1f, secondaries %s: %s" % [session.sim.tick,
			session.sim.ships[0].hull, session.sim.ships[0].secondary.ids, result[1]]
	return ""


## Without the slot clicks the secondary stays in the hold and the check fails,
## so the step proves the slotting travels in the replay.
func test_the_check_fails_without_the_clicks() -> String:
	var replay: Replay = Replay.load_file(REPLAY_PATH)
	if replay.error != "":
		return replay.error
	for frame: Array in replay.frames:
		(frame[0] as ShipInput).slot_held = false
	if Check.judge(replay, {})[0] != AcceptanceReport.RESULT_FAIL:
		return "the check passed a replay with no slot clicks"
	return ""
