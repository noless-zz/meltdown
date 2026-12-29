extends "res://tests/net_messages_checks.gd"

## The compact input wire and the host's one-message-a-tick bundle (#2350,
## MP-2, MP-7): every input survives the round trip at its smallest size, the
## widened turn and the aim appear only when needed, and bytes that could mean
## a second encoding of the same input are refused.


func _mixed_inputs() -> Array[ShipInput]:
	var aimed: ShipInput = ShipInput.new(Vector3i(1000, -1000, 3), Vector3i(-40, 0, 9000), true, false, true)
	aimed.aim_q = Vector3i(300, -200, -900)
	aimed.slot_choice = ShipInput.SLOT_CHOICE_DUMP
	aimed.fire_secondary = true
	var wide: ShipInput = ShipInput.new(Vector3i.ZERO, Vector3i(0x7FFFFFFF, -32768, 5))
	wide.headlight_toggle = true
	return [ShipInput.new(), aimed, wide, ShipInput.new(Vector3i(-1000, 0, 0), Vector3i(32767, -32767, 0))]


func _idle_waits(ships: int) -> Array[int]:
	var waits: Array[int] = []
	waits.resize(ships)
	return waits


## How long each ship's inputs waited (#3162): after the inputs, whatever their sizes.
func test_each_ships_wait_travels_in_a_tick() -> String:
	var waits: Array[int] = [0, 7, 119, 300]
	var decoded: Dictionary = NetMessages.decode(NetMessages.encode_tick(8, _mixed_inputs(), waits))
	if decoded.has("error"):
		return "decode failed: %s" % decoded["error"]
	if decoded["waits"] != [0, 7, 119, NetMessages.MAX_WAIT]:
		return "the waits %s came back as %s" % [waits, decoded["waits"]]
	return ""


func test_tick_round_trips_mixed_inputs() -> String:
	var inputs: Array[ShipInput] = _mixed_inputs()
	var bytes: PackedByteArray = NetMessages.encode_tick(4321, inputs, _idle_waits(4))
	var decoded: Dictionary = NetMessages.decode(bytes)
	if decoded.has("error"):
		return "decode failed: %s" % decoded["error"]
	if decoded["type"] != NetMessages.TYPE_TICK or decoded["tick"] != 4321:
		return "header came back as %s" % decoded
	var back: Array = decoded["inputs"]
	if back.size() != inputs.size():
		return "%d inputs came back, expected %d" % [back.size(), inputs.size()]
	for index: int in inputs.size():
		var problem: String = _same_input(inputs[index], back[index])
		if not problem.is_empty():
			return "ship %d: %s" % [index, problem]
	return ""


func test_inputs_take_their_smallest_size() -> String:
	var expected: Array[int] = [
		NetInputWire.SIZE,
		NetInputWire.SIZE + NetInputWire.AIM_BYTES,
		NetInputWire.SIZE + NetInputWire.WIDE_TURN_BYTES,
		NetInputWire.SIZE,
	]
	var inputs: Array[ShipInput] = _mixed_inputs()
	var total: int = NetMessages.TICK_HEADER_SIZE + inputs.size() * NetMessages.TICK_WAIT_SIZE
	for index: int in inputs.size():
		var size: int = NetInputWire.size_of(inputs[index])
		if size != expected[index]:
			return "ship %d takes %d bytes, expected %d" % [index, size, expected[index]]
		total += size
	var bytes: PackedByteArray = NetMessages.encode_tick(1, inputs, _idle_waits(4))
	if bytes.size() != total:
		return "tick message is %d bytes, expected %d" % [bytes.size(), total]
	return ""


func test_every_flag_and_slot_choice_travels_in_a_tick() -> String:
	for choice: int in [ShipInput.SLOT_CHOICE_NONE, ShipInput.SLOT_CHOICE_SLOT_1,
			ShipInput.SLOT_CHOICE_SLOT_2, ShipInput.SLOT_CHOICE_DUMP]:
		for field: String in NetMessages.BOOL_FIELDS + ["fire_secondary", "headlight_toggle"]:
			var input: ShipInput = ShipInput.new()
			input.slot_choice = choice
			input.set(field, true)
			var decoded: Dictionary = NetMessages.decode(NetMessages.encode_tick(9, [input] as Array[ShipInput], _idle_waits(1)))
			if decoded.has("error"):
				return "%s with slot choice %d: %s" % [field, choice, decoded["error"]]
			var problem: String = _same_input(input, decoded["inputs"][0])
			if not problem.is_empty():
				return "%s with slot choice %d: %s" % [field, choice, problem]
	return ""


func test_encode_tick_refuses_bad_bundles() -> String:
	var bad_thrust: ShipInput = ShipInput.new(Vector3i(1001, 0, 0))
	var too_many: Array[ShipInput] = []
	for index: int in NetMessages.MAX_SHIP_INDEX + 2:
		too_many.append(ShipInput.new())
	var cases: Dictionary = {
		"no ships": NetMessages.encode_tick(1, [] as Array[ShipInput], _idle_waits(0)),
		"thrust out of range": NetMessages.encode_tick(1, [ShipInput.new(), bad_thrust] as Array[ShipInput], _idle_waits(2)),
		"too many ships": NetMessages.encode_tick(1, too_many, _idle_waits(too_many.size())),
		"negative tick": NetMessages.encode_tick(-1, [ShipInput.new()] as Array[ShipInput], _idle_waits(1)),
		"a ship without its wait": NetMessages.encode_tick(1, _mixed_inputs(), _idle_waits(3)),
	}
	for name: String in cases:
		if not (cases[name] as PackedByteArray).is_empty():
			return "%s was encoded" % name
	return ""


func test_decode_tick_refuses_truncated_and_padded() -> String:
	var bytes: PackedByteArray = NetMessages.encode_tick(5, _mixed_inputs(), _idle_waits(4))
	var short: PackedByteArray = bytes.slice(0, bytes.size() - 1)
	var problem: String = _expect_error(short, "truncated")
	if not problem.is_empty():
		return "one byte short: %s" % problem
	var padded: PackedByteArray = bytes.duplicate()
	padded.append(0)
	if not NetMessages.decode(padded).has("error"):
		return "a padded tick message decoded"
	var empty: PackedByteArray = bytes.slice(0, NetMessages.TICK_HEADER_SIZE)
	empty.encode_u8(5, 0)
	if not NetMessages.decode(empty).has("error"):
		return "a tick message with no ships decoded"
	return ""


func test_a_narrow_turn_sent_wide_is_refused() -> String:
	# Widening a turn that fits 16 bits would give one input two packets (MP-2).
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(NetMessages.TICK_HEADER_SIZE + NetInputWire.SIZE + NetInputWire.WIDE_TURN_BYTES)
	bytes.encode_u8(0, NetMessages.TYPE_TICK)
	bytes.encode_u32(1, 3)
	bytes.encode_u8(5, 1)
	bytes.encode_u8(NetMessages.TICK_HEADER_SIZE + 1, NetInputWire.WIDE_TURN_FLAG)
	return _expect_error(bytes, "fits 16 bits")


func test_an_aim_on_the_nose_is_refused() -> String:
	var input: ShipInput = ShipInput.new()
	input.aim_q = Vector3i(100, 0, -900)
	var bytes: PackedByteArray = NetMessages.encode_tick(2, [input] as Array[ShipInput], _idle_waits(1))
	var aim_at: int = NetMessages.TICK_HEADER_SIZE + NetInputWire.SIZE
	for axis: int in 3:
		bytes.encode_s16(aim_at + axis * 2, ShipInput.NOSE_AIM_Q[axis])
	return _expect_error(bytes, "off the nose")
