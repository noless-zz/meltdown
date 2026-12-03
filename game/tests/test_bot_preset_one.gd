extends RefCounted

## The bot pilot's preset-1 mode (#1609, CMF-5, CMF-3, gate G3): with roll
## input always zero and turns held to the slowest smooth caps a shipped preset
## allows, the bot still clears and escapes twenty generated levels at G3's
## rate. The caps are checked against the preset files, so a retuned preset
## cannot leave the bot flying faster than the pilot may, and a recorded flight
## shows no input the bot sends breaks them.

const Sweep := preload("res://tests/bot_escape_sweep.gd")
const Levels := preload("res://tests/bot_sweep_levels.gd")
const SEEDS: int = 20
const FIRST_SEED: int = 1
## About fifteen seconds on a desktop, as the ordinary sweep; CI machines are slower.
const TIME_LIMIT_MS: int = 60000
## The seed whose every input is recorded, and how long it is flown.
const RECORDED_SEED: int = 1
const RECORDED_TICKS: int = 6000


## Feeds the session the bot's input and keeps every input it sent.
class RecordingSource extends ShipInputSource:
	var bot: BotPilot = null
	var sent: Array[ShipInput] = []

	func next_input(tick: int) -> ShipInput:
		var input: ShipInput = bot.next_input(tick) if bot != null else ShipInput.new()
		sent.append(input)
		return input


func test_twenty_seeds_clear_and_escape_at_the_g3_rate_on_preset_one() -> String:
	var result: Dictionary = Sweep.run(FIRST_SEED, SEEDS, false, false, true)
	print("  %s" % Sweep.summary(result))
	print("  %s" % Sweep.details(result))
	for line: String in result["failures"]:
		print("  %s" % line)
	if result["ms"] > TIME_LIMIT_MS:
		return "took %d ms, over %d" % [result["ms"], TIME_LIMIT_MS]
	if result["no_reactor"] != 0:
		return "%d seeds without a reactor" % result["no_reactor"]
	var cleared_share: float = float(result["cleared"]) / float(SEEDS)
	if cleared_share < Sweep.REQUIRED_RATE:
		return "cleared %d of %d seeds: %s" % [result["cleared"], SEEDS,
				", ".join(result["failures"])]
	if result["rate"] < Sweep.REQUIRED_RATE:
		return "escape rate %.4f under %.2f: %s" % [result["rate"], Sweep.REQUIRED_RATE,
				", ".join(result["failures"])]
	if not Sweep.summary(result).ends_with(',"preset_1":true}'):
		return "summary does not say preset 1: %s" % Sweep.summary(result)
	return ""


func test_a_preset_one_flight_never_rolls_or_turns_past_the_caps() -> String:
	var levels: Levels = Levels.new()
	var level: LevelDef = levels.level_of(levels.generate(RECORDED_SEED))
	var source: RecordingSource = RecordingSource.new()
	var session: LocalSession = LocalSession.for_level(level, 0, source, levels.tuning)
	source.bot = BotPilot.new(session.sim, 0, level)
	source.bot.preset_one = true
	var sim: Sim = session.sim
	while sim.outcome() == ExitRule.Outcome.RUNNING and sim.ships[0].hull > 0.0 \
			and sim.tick < RECORDED_TICKS:
		session.advance(ShipState.TICK_DT)
	if source.sent.is_empty():
		return "the bot sent no input"
	var pitch_cap: int = BotComfort.cap_q(BotComfort.PITCH_CAP_DEG_PER_S)
	var yaw_cap: int = BotComfort.cap_q(BotComfort.YAW_CAP_DEG_PER_S)
	var turned: bool = false
	for index: int in source.sent.size():
		var turn: Vector3i = source.sent[index].turn_q
		if turn.z != 0:
			return "input %d rolls: %s" % [index, turn]
		if absi(turn.x) > pitch_cap or absi(turn.y) > yaw_cap:
			return "input %d turns past the caps: %s" % [index, turn]
		turned = turned or turn.x != 0 or turn.y != 0
	if not turned:
		return "the bot never turned, so the flight checks nothing"
	return ""


func test_limit_removes_roll_caps_turns_and_keeps_everything_else() -> String:
	var input: ShipInput = ShipInput.from_floats(Vector3(0.2, -0.5, -1.0), Vector3(3.0, -3.0, 1.5),
			true)
	input.fire_primary = true
	input.fire_secondary = true
	input.aim_q = Vector3i(100, 0, -900)
	var out: ShipInput = BotComfort.limit(input)
	var pitch_cap: int = BotComfort.cap_q(BotComfort.PITCH_CAP_DEG_PER_S)
	var yaw_cap: int = BotComfort.cap_q(BotComfort.YAW_CAP_DEG_PER_S)
	if out.turn_q != Vector3i(pitch_cap, -yaw_cap, 0):
		return "turn %s, expected %s" % [out.turn_q, Vector3i(pitch_cap, -yaw_cap, 0)]
	if out.thrust_q != input.thrust_q or not out.afterburner or not out.fire_primary \
			or not out.fire_secondary or out.aim_q != input.aim_q:
		return "a field other than turn changed"
	if input.turn_q != Vector3i(3000, -3000, 1500):
		return "the bot's own input was changed: %s" % input.turn_q
	var slow: ShipInput = ShipInput.from_floats(Vector3.ZERO, Vector3(0.1, -0.2, 0.0))
	if BotComfort.limit(slow).turn_q != slow.turn_q:
		return "a turn under the caps was changed: %s" % BotComfort.limit(slow).turn_q
	return ""


## Preset 1 ignores roll and snaps, so it has no smooth rate of its own; the
## bot's caps are the slowest smooth caps among the shipped presets.
func test_the_caps_are_the_slowest_smooth_caps_the_presets_ship() -> String:
	var anchored: ComfortPreset = ComfortPresetFiles.load_number(1)
	if anchored == null:
		return "preset 1 did not load"
	if anchored.roll_mode != ComfortPreset.RollMode.OFF_AUTO_LEVEL:
		return "preset 1 no longer turns roll off"
	var slowest_yaw: float = INF
	var slowest_pitch: float = INF
	for number: int in range(1, ComfortPresetFiles.PATHS.size() + 1):
		var preset: ComfortPreset = ComfortPresetFiles.load_number(number)
		if preset == null:
			return "preset %d did not load" % number
		if preset.yaw_mode == ComfortPreset.YawMode.SMOOTH \
				and preset.yaw_rate_cap_deg_per_s != ComfortPreset.NO_LIMIT:
			slowest_yaw = minf(slowest_yaw, preset.yaw_rate_cap_deg_per_s)
		if preset.pitch_mode == ComfortPreset.PitchMode.SMOOTH \
				and preset.pitch_rate_cap_deg_per_s != ComfortPreset.NO_LIMIT:
			slowest_pitch = minf(slowest_pitch, preset.pitch_rate_cap_deg_per_s)
	if not is_equal_approx(slowest_yaw, BotComfort.YAW_CAP_DEG_PER_S):
		return "slowest yaw cap %.1f, bot uses %.1f" % [slowest_yaw, BotComfort.YAW_CAP_DEG_PER_S]
	if not is_equal_approx(slowest_pitch, BotComfort.PITCH_CAP_DEG_PER_S):
		return "slowest pitch cap %.1f, bot uses %.1f" % [slowest_pitch,
				BotComfort.PITCH_CAP_DEG_PER_S]
	return ""


func test_the_bot_flies_freely_unless_asked() -> String:
	var levels: Levels = Levels.new()
	var level: LevelDef = levels.level_of(levels.generate(RECORDED_SEED))
	var session: LocalSession = LocalSession.for_level(level, 0, ShipInputSource.new(),
			levels.tuning)
	if BotPilot.new(session.sim, 0, level).preset_one:
		return "a new bot starts in preset-1 mode"
	return ""
