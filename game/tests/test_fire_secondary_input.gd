extends RefCounted

## `ShipInput.fire_secondary` is recorded input (#1552, part 1 of #1543): a
## replay and a network packet carry it exactly, everything recorded before it
## reads and is written back as it was, and until a secondary weapon exists the
## flag changes nothing in the simulation (CMB-1, ARC-2, MP-2).

const PULSE_CANNON: String = "res://data/weapons/pulse_cannon.json"
const REPLAY_DIR: String = "res://acceptance/replays/"
## Recordings from before the column, each with a pinned hash: format 17 with
## two guns firing, 17 with aim columns, 19 with a slot choice.
const PINNED: Array[String] = ["both_primaries_fire", "look_aim_shot", "slot_choice_replace"]
## Ticks of `_recorded` that hold secondary fire.
const FIRING_TICKS: Array[int] = [0, 3, 4, 9]
const OLD_HEADER: String = "meltdown-replay 21\nseed 1\nships 1\ninputs\n"
const NEW_HEADER: String = "meltdown-replay 22\nseed 1\nships 1\ninputs\n"


static func _input(secondary: bool, primary: bool = false) -> ShipInput:
	var input: ShipInput = ShipInput.new(Vector3i(0, 0, -1000), Vector3i(0, 120, 0), false, false, primary)
	input.fire_secondary = secondary
	return input


## Ten ticks of two ships: ship 0 fires its secondaries on `FIRING_TICKS`,
## ship 1 on the others, and ship 1 aims off the nose on tick 3.
static func _recorded() -> Replay:
	var replay: Replay = Replay.new(11, 2)
	for tick: int in 10:
		var first: ShipInput = _input(FIRING_TICKS.has(tick), tick % 2 == 0)
		var second: ShipInput = _input(not FIRING_TICKS.has(tick))
		if tick == 3:
			second.aim_q = Vector3i(0, 200, -980)
		var inputs: Array[ShipInput] = [first, second]
		replay.add_tick(inputs)
	return replay


func test_fire_secondary_is_off_by_default() -> String:
	if ShipInput.new().fire_secondary:
		return "a new input fires its secondaries"
	if ShipInput.new(Vector3i.ZERO, Vector3i.ZERO, true, true, true, true).fire_secondary:
		return "an input built with every constructor argument fires its secondaries"
	if ShipInput.from_floats(Vector3.FORWARD, Vector3.ZERO, true).fire_secondary:
		return "from_floats fires the secondaries"
	return ""


func test_replay_round_trips_the_flag_on_chosen_ticks() -> String:
	var replay: Replay = _recorded()
	var text: String = replay.to_text()
	if not text.begins_with("meltdown-replay %d\n" % ReplayLines.SECONDARY_VERSION):
		return "a replay with secondary fire is written as %s" % text.get_slice("\n", 0)
	if not text.contains("\n0 0 -1000 0 120 0 0 0 1 0 1 | 0 0 -1000 0 120 0 0 0 0 0 0\n"):
		return "tick 0 is not eleven numbers a ship: %s" % text
	if not text.contains(" | 0 0 -1000 0 120 0 0 0 0 0 0 0 200 -980\n"):
		return "tick 3 does not end with the secondary column and then the aim: %s" % text
	var reread: Replay = Replay.from_text(text)
	if reread.error != "":
		return reread.error
	if reread.frames.size() != replay.frames.size():
		return "read %d ticks, wrote %d" % [reread.frames.size(), replay.frames.size()]
	for tick: int in replay.frames.size():
		for ship: int in 2:
			var sent: ShipInput = replay.frames[tick][ship]
			var read: ShipInput = reread.frames[tick][ship]
			if read.fire_secondary != sent.fire_secondary or read.fire_primary != sent.fire_primary \
					or read.aim_q != sent.aim_q or read.thrust_q != sent.thrust_q or read.turn_q != sent.turn_q:
				return "tick %d ship %d read back differently" % [tick, ship]
	if reread.to_text() != text:
		return "the text read back is written differently"
	return ""


func test_a_replay_without_the_flag_is_written_as_before() -> String:
	var replay: Replay = Replay.new(5, 1)
	var plain: Array[ShipInput] = [_input(false, true)]
	replay.add_tick(plain)
	var text: String = replay.to_text()
	if not text.begins_with("meltdown-replay 17\n") or not text.contains("\n0 0 -1000 0 120 0 0 0 1 0\n"):
		return "written as %s" % text
	var chooser: ShipInput = _input(false)
	chooser.slot_choice = ShipInput.SLOT_CHOICE_SLOT_2
	var chosen: Array[ShipInput] = [chooser]
	replay.add_tick(chosen)
	text = replay.to_text()
	if not text.begins_with("meltdown-replay %d\n" % ReplayLines.CHOICE_VERSION) \
			or not text.contains("\n0 0 -1000 0 120 0 0 0 0 4\n"):
		return "with a slot choice, written as %s" % text
	return ""


func test_old_format_text_reads_with_the_flag_off() -> String:
	var old: Replay = Replay.from_text(OLD_HEADER + "0 0 -1000 0 0 0 1 0 1 3\n0 0 0 0 0 0 0 0 0 0 0 200 -980\n")
	if old.error != "":
		return "version 21 text rejected: %s" % old.error
	for frame: Array in old.frames:
		if (frame[0] as ShipInput).fire_secondary:
			return "version 21 text read with secondary fire on"
	var first: ShipInput = old.frames[0][0]
	if not first.fire_primary or not first.slot_held or first.slot_choice != ShipInput.SLOT_CHOICE_SLOT_1:
		return "version 21 columns moved"
	if (old.frames[1][0] as ShipInput).aim_q != Vector3i(0, 200, -980):
		return "version 21 aim columns moved"
	var cases: Dictionary[String, String] = {
		OLD_HEADER + "0 0 0 0 0 0 0 0 0 0 1\n": "each ship needs 10 numbers, or 13 with an aim, found 11",
		NEW_HEADER + "0 0 0 0 0 0 0 0 0 0\n": "each ship needs 11 numbers, or 14 with an aim, found 10",
		NEW_HEADER + "0 0 0 0 0 0 0 0 0 0 2\n": "fire secondary must be 0 or 1, found 2",
		"meltdown-replay %d\nseed 1\nships 1\ninputs\n" % (Replay.FORMAT_VERSION + 1):
				"unsupported format version %d" % (Replay.FORMAT_VERSION + 1),
	}
	for text: String in cases:
		var replay: Replay = Replay.from_text(text)
		if not replay.error.ends_with(cases[text]):
			return "%s: got '%s'" % [text.c_escape(), replay.error]
	return ""


## The recordings in the repository are untouched: each still reads, with the
## flag off on every tick, ends on its pinned hash, and is written back in a
## format from before the column.
func test_recordings_from_before_read_back_unchanged() -> String:
	for name: String in PINNED:
		var replay: Replay = Replay.load_file(REPLAY_DIR + name + ".replay")
		if replay.error != "":
			return "%s: %s" % [name, replay.error]
		if replay.parse_version >= ReplayLines.SECONDARY_VERSION or replay.expected_hash == Replay.NO_HASH:
			return "%s is format %d with hash %d; pick an older pinned recording" % [name,
				replay.parse_version, replay.expected_hash]
		for frame: Array in replay.frames:
			for input: ShipInput in frame:
				if input.fire_secondary:
					return "%s read with secondary fire on" % name
		var sim: Sim = replay.run()
		if sim == null:
			return "%s: %s" % [name, replay.run_error]
		if sim.state_hash() != replay.expected_hash:
			return "%s ends on %d, pinned %d" % [name, sim.state_hash(), replay.expected_hash]
		var text: String = replay.to_text()
		if not text.begins_with("meltdown-replay %d\n" % replay.parse_version):
			return "%s (format %d) is written back as %s" % [name, replay.parse_version,
				text.get_slice("\n", 0)]
		var again: Replay = Replay.from_text(text)
		if again.error != "" or again.to_text() != text:
			return "%s does not survive a second round trip: %s" % [name, again.error]
	return ""


## With no secondary weapon in the slots, holding secondary fire through a
## whole recorded fight ends on the same pinned hash.
func test_the_flag_alone_leaves_a_pinned_run_on_its_hash() -> String:
	var replay: Replay = Replay.load_file(REPLAY_DIR + "both_primaries_fire.replay")
	if replay.error != "":
		return replay.error
	for frame: Array in replay.frames:
		for input: ShipInput in frame:
			input.fire_secondary = true
	var sim: Sim = replay.run()
	if sim == null:
		return replay.run_error
	for slot: WeaponDef in sim.ships[0].secondary_slots:
		if slot != null:
			return "the recording's ship has a secondary weapon; the test needs empty slots"
	if sim.state_hash() != replay.expected_hash:
		return "holding secondary fire ends on %d, pinned %d" % [sim.state_hash(), replay.expected_hash]
	return ""


func test_the_flag_alone_does_not_change_the_state_hash() -> String:
	var hashes: Array[int] = []
	for secondary: bool in [false, true]:
		var sim: Sim = Sim.new(7, 1, null)
		sim.ships[0].primary_slots[0] = WeaponDef.parse_json(FileAccess.get_file_as_string(PULSE_CANNON))
		for tick: int in 120:
			var inputs: Array[ShipInput] = [_input(secondary and tick % 3 != 0, tick > 30)]
			sim.step(inputs)
		for slot: WeaponDef in sim.ships[0].secondary_slots:
			if slot != null:
				return "the ship's secondary slots are not empty"
		hashes.append(sim.state_hash())
	if hashes[0] != hashes[1]:
		return "secondary fire with empty slots changed the hash: %d, then %d" % [hashes[0], hashes[1]]
	return ""


func test_the_packet_round_trips_the_flag() -> String:
	var alone: ShipInput = ShipInput.new()
	alone.fire_secondary = true
	var full: ShipInput = ShipInput.new(Vector3i(1000, -1000, 250), Vector3i(-5, 6, 7), true, true, true, true)
	full.fire_secondary = true
	full.slot_choice = ShipInput.SLOT_CHOICE_DUMP
	full.aim_q = Vector3i(0, 200, -980)
	var without: ShipInput = ShipInput.new(Vector3i(1000, -1000, 250), Vector3i(-5, 6, 7), true, true, true, true)
	without.slot_choice = ShipInput.SLOT_CHOICE_DUMP
	for sent: ShipInput in [alone, full, without]:
		var bytes: PackedByteArray = NetMessages.encode_input(77, 2, sent)
		if bytes.size() != (NetMessages.INPUT_SIZE if not sent.aims_off_nose() else NetMessages.INPUT_AIM_SIZE):
			return "the flag changed the packet's size to %d bytes" % bytes.size()
		var message: Dictionary = NetMessages.decode(bytes)
		if message.has("error"):
			return message["error"]
		var read: ShipInput = message["input"]
		if read.fire_secondary != sent.fire_secondary:
			return "sent secondary fire %s, received %s" % [sent.fire_secondary, read.fire_secondary]
		if read.fire_primary != sent.fire_primary or read.slot_held != sent.slot_held \
				or read.slot_choice != sent.slot_choice or read.aim_q != sent.aim_q \
				or read.afterburner != sent.afterburner or read.reset_to_start != sent.reset_to_start:
			return "the flag disturbed another field"
	var flags: int = NetMessages.encode_input(1, 0, alone)[NetMessages.INPUT_SIZE - 1]
	if flags != NetMessages.FIRE_SECONDARY_FLAG:
		return "secondary fire alone sets flags 0x%02x" % flags
	return ""


## The packet layout changed, so builds from before must be refused at hello
## rather than have bit 7 read as an error on every input (MP-11).
func test_the_protocol_version_was_raised() -> String:
	if NetMessages.PROTOCOL_VERSION < 5:
		return "protocol is still %d" % NetMessages.PROTOCOL_VERSION
	return ""
