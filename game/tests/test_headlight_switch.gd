extends RefCounted

## The headlight switch in the simulation (#1602; CMB-5, LGT-2, ARC-1, ARC-2,
## MP-2): `ShipInput.headlight_toggle` flips `ShipState.headlight_on` once per
## press, the same seed and inputs give the same hash, and a replay carries the
## switch at format 27 while every older replay loads with the light on.

const OLD_HEADER: String = "meltdown-replay 26\nseed 1\nships 1\ninputs\n"
const NEW_HEADER: String = "meltdown-replay 27\nseed 1\nships 1\ninputs\n"


static func _input(toggle: bool) -> ShipInput:
	var input: ShipInput = ShipInput.new(Vector3i(0, 0, -1000), Vector3i(0, 120, 0))
	input.headlight_toggle = toggle
	return input


## One ship's switch, one entry per tick: held or not.
static func _fly(presses: Array[bool], run_seed: int = 7) -> Sim:
	var sim: Sim = Sim.new(run_seed)
	for held: bool in presses:
		var inputs: Array[ShipInput] = [_input(held)]
		sim.step(inputs)
	return sim


func test_the_light_starts_on_and_the_input_starts_released() -> String:
	if not ShipState.new().headlight_on:
		return "a new ship starts with the headlight off"
	if ShipInput.new().headlight_toggle or ShipInput.from_floats(Vector3.FORWARD, Vector3.ZERO, true).headlight_toggle:
		return "a new input holds the headlight switch"
	return ""


func test_each_press_flips_the_light_once_however_long_it_is_held() -> String:
	var ship: ShipState = ShipState.new()
	var held: Array[bool] = [false, true, true, true, false, false, true, false, true, true]
	var want: Array[bool] = [true, false, false, false, false, false, true, true, false, false]
	for tick: int in held.size():
		HeadlightSwitch.apply(ship, held[tick])
		if ship.headlight_on != want[tick]:
			return "tick %d: light %s, want %s" % [tick, ship.headlight_on, want[tick]]
	return ""


func test_a_destroyed_ship_keeps_its_light() -> String:
	var ship: ShipState = ShipState.new()
	ship.apply_damage(ship.max_hull + ship.max_shield)
	if HeadlightSwitch.apply(ship, true) or not ship.headlight_on:
		return "a wreck switched its light"
	return ""


func test_the_sim_switches_the_light_from_the_input() -> String:
	var sim: Sim = _fly([true, true, false] as Array[bool])
	if sim.ships[0].headlight_on:
		return "one press left the light on"
	sim = _fly([true, false, true] as Array[bool])
	if not sim.ships[0].headlight_on:
		return "two presses left the light off"
	return ""


func test_same_seed_and_inputs_give_the_same_hash() -> String:
	var presses: Array[bool] = [false, true, true, false, false, true, false, true]
	var first: Sim = _fly(presses)
	var second: Sim = _fly(presses)
	if first.state_hash() != second.state_hash():
		return "two runs of the same inputs hash %d and %d" % [first.state_hash(), second.state_hash()]
	# A light left off must show in the hash, so a desync on it is caught (MP-2).
	var off: Sim = _fly([true, false, false] as Array[bool])
	var on: Sim = _fly([false, false, false] as Array[bool])
	if off.state_hash() == on.state_hash():
		return "the hash does not see the light off"
	# Switched off and on again is the state of never switching: earlier runs keep their hashes.
	var twice: Sim = _fly([true, false, true] as Array[bool])
	if twice.state_hash() != on.state_hash():
		return "off and on again hashes %d, never switched %d" % [twice.state_hash(), on.state_hash()]
	return ""


func test_a_replay_records_the_switch_at_format_27() -> String:
	var replay: Replay = Replay.new(3, 1)
	for held: bool in [false, true, true, false]:
		var inputs: Array[ShipInput] = [_input(held)]
		replay.add_tick(inputs)
	var text: String = replay.to_text()
	if not text.begins_with("meltdown-replay %d\n" % ReplayLines.HEADLIGHT_VERSION):
		return "written as %s" % text.get_slice("\n", 0)
	if not text.contains("\n0 0 -1000 0 120 0 0 0 0 0 0 1\n"):
		return "a pressed tick is not twelve numbers ending in 1: %s" % text
	var reread: Replay = Replay.from_text(text)
	if reread.error != "":
		return reread.error
	for tick: int in replay.frames.size():
		if (reread.frames[tick][0] as ShipInput).headlight_toggle != (replay.frames[tick][0] as ShipInput).headlight_toggle:
			return "tick %d read back differently" % tick
	if reread.to_text() != text:
		return "the text read back is written differently"
	if reread.run().state_hash() != replay.run().state_hash():
		return "the replay read back flies differently"
	return ""


func test_older_replays_load_with_the_light_on() -> String:
	var old: Replay = Replay.from_text(OLD_HEADER + "0 0 -1000 0 0 0 1 0 1 0 1\n")
	if old.error != "":
		return "version 26 text rejected: %s" % old.error
	var first: ShipInput = old.frames[0][0]
	if first.headlight_toggle or not first.fire_secondary or not first.fire_primary:
		return "version 26 columns moved"
	var sim: Sim = old.run()
	if sim == null or not sim.ships[0].headlight_on:
		return "a version 26 replay flew with the light off"
	var plain: Replay = Replay.new(1, 1)
	var inputs: Array[ShipInput] = [_input(false)]
	plain.add_tick(inputs)
	if plain.to_text().begins_with("meltdown-replay %d" % ReplayLines.HEADLIGHT_VERSION):
		return "a replay without the switch is written as format 27"
	var cases: Dictionary[String, String] = {
		NEW_HEADER + "0 0 0 0 0 0 0 0 0 0 0\n": "each ship needs 12 numbers, or 15 with an aim, found 11",
		NEW_HEADER + "0 0 0 0 0 0 0 0 0 0 0 2\n": "headlight must be 0 or 1, found 2",
	}
	for text: String in cases:
		var replay: Replay = Replay.from_text(text)
		if not replay.error.ends_with(cases[text]):
			return "%s: got '%s'" % [text.c_escape(), replay.error]
	return ""
