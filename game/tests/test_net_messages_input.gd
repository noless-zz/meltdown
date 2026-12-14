extends "res://tests/net_messages_checks.gd"

## `NetMessages` input packets: every `ShipInput` field, flag bit, slot choice
## and the headlight switch round-trip exactly, and out-of-range values are
## refused (MP-2, MP-7, MP-11, ARC-2). Separate from `test_net_messages.gd`, which
## keeps hello, state hash and malformed-packet cases, so each file stays under
## the 300-line limit as co-op messages are added (issue #2121).


func test_input_round_trip_idle_and_typical() -> String:
	var inputs: Array[ShipInput] = [
		ShipInput.new(),
		ShipInput.new(Vector3i(250, -500, -1000), Vector3i(1200, -800, 30), true),
	]
	for input: ShipInput in inputs:
		var result: String = _round_trip_input(1234, 2, input)
		if not result.is_empty():
			return result
	return ""


func test_input_round_trip_extreme_values() -> String:
	var largest: int = 0x7FFFFFFF
	var smallest: int = -0x80000000
	var maxed: ShipInput = ShipInput.new(
			Vector3i(1000, 1000, 1000), Vector3i(largest, largest, largest), true, true, true)
	var minned: ShipInput = ShipInput.new(
			Vector3i(-1000, -1000, -1000), Vector3i(smallest, smallest, smallest))
	for input: ShipInput in [maxed, minned]:
		# Plain ints rather than Vector2i, whose 32-bit axes cannot hold MAX_TICK.
		for header: Array[int] in [[0, 0] as Array[int], [NetMessages.MAX_TICK, NetMessages.MAX_SHIP_INDEX] as Array[int]]:
			var result: String = _round_trip_input(header[0], header[1], input)
			if not result.is_empty():
				return "%s (tick %d, ship %d)" % [result, header[0], header[1]]
	return ""


func test_each_bool_travels_on_its_own() -> String:
	for field: String in NetMessages.BOOL_FIELDS:
		var input: ShipInput = ShipInput.new()
		input.set(field, true)
		var result: String = _round_trip_input(7, 1, input)
		if not result.is_empty():
			return "only %s set: %s" % [field, result]
	return ""


func test_input_packet_is_at_most_32_bytes() -> String:
	var bytes: PackedByteArray = NetMessages.encode_input(
			NetMessages.MAX_TICK, 3, ShipInput.new(Vector3i(1000, -1000, 1000), Vector3i(-1, 2, -3), true, true, true))
	if bytes.size() > 32:
		return "input packet is %d bytes" % bytes.size()
	# 60 packets a second must stay far under MP-7's 128 kbps upstream.
	if bytes.size() * 8 * 60 > 128000 / 4:
		return "input stream is %d bps" % (bytes.size() * 8 * 60)
	return ""


func test_net_messages_carries_every_ship_input_property() -> String:
	var carried: Array[String] = NetMessages.VECTOR_FIELDS + NetMessages.BOOL_FIELDS
	carried.append(NetMessages.AIM_FIELD)
	carried.append(NetMessages.SLOT_CHOICE_FIELD)
	carried.append(NetMessages.FIRE_SECONDARY_FIELD)
	carried.append(NetMessages.HEADLIGHT_FIELD)
	var declared: Array[String] = []
	for property: Dictionary in ShipInput.new().get_property_list():
		if property["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
			declared.append(property["name"])
	if declared.is_empty():
		return "found no script properties on ShipInput"
	for name: String in declared:
		if not carried.has(name):
			return "ShipInput.%s is not carried by NetMessages" % name
	for name: String in carried:
		if not declared.has(name):
			return "NetMessages carries %s, which ShipInput does not declare" % name
	return ""


func test_encode_input_refuses_values_that_do_not_fit() -> String:
	var ok: ShipInput = ShipInput.new()
	var cases: Dictionary = {
		"negative tick": NetMessages.encode_input(-1, 0, ok),
		"tick over u32": NetMessages.encode_input(NetMessages.MAX_TICK + 1, 0, ok),
		"negative ship": NetMessages.encode_input(0, -1, ok),
		"ship over u8": NetMessages.encode_input(0, NetMessages.MAX_SHIP_INDEX + 1, ok),
		"null input": NetMessages.encode_input(0, 0, null),
		"thrust 1001": NetMessages.encode_input(0, 0, ShipInput.new(Vector3i(0, 1001, 0))),
	}
	for name: String in cases:
		if not (cases[name] as PackedByteArray).is_empty():
			return "%s was encoded" % name
	return ""


func test_input_with_out_of_range_thrust_is_refused() -> String:
	var bytes: PackedByteArray = NetMessages.encode_input(1, 0, ShipInput.new())
	var thrust: PackedByteArray = bytes.duplicate()
	thrust.encode_s16(NetMessages.FLAGS_OFFSET + 2, 5000)
	return _expect_error(thrust, "thrust")


## Since protocol 5 every bit of the flags byte has a meaning, so decode has no
## unknown bit to refuse. This holds the byte to that: the named bits do not
## overlap and fill it, and every value decodes to an input that encodes back
## to the same byte, so one input still has exactly one packet (MP-2).
func test_every_flags_byte_is_one_input() -> String:
	var bools: int = (1 << NetMessages.BOOL_FIELDS.size()) - 1
	var masks: Array[int] = [bools, NetMessages.AIM_FLAG, NetMessages.SLOT_CHOICE_MASK,
		NetMessages.FIRE_SECONDARY_FLAG]
	var seen: int = 0
	for mask: int in masks:
		if seen & mask != 0:
			return "flag bits 0x%02x are used twice" % (seen & mask)
		seen |= mask
	if seen != 0xFF:
		return "flag bits 0x%02x have no meaning, and decode no longer refuses them" % (~seen & 0xFF)
	var aimed: ShipInput = ShipInput.new()
	aimed.aim_q = Vector3i(0, 200, -980)
	for flags: int in 256:
		var source: ShipInput = aimed if flags & NetMessages.AIM_FLAG != 0 else ShipInput.new()
		var bytes: PackedByteArray = NetMessages.encode_input(1, 0, source)
		bytes.encode_u8(NetMessages.FLAGS_OFFSET, flags)
		var message: Dictionary = NetMessages.decode(bytes)
		if message.has("error"):
			return "flags 0x%02x: %s" % [flags, message["error"]]
		if NetMessages.encode_input(1, 0, message["input"]) != bytes:
			return "flags 0x%02x decode to an input that encodes differently" % flags
	return ""


func test_each_slot_choice_travels_with_and_without_an_aim() -> String:
	for choice: int in range(ShipInput.SLOT_CHOICE_NONE, ShipInput.SLOT_CHOICE_DUMP + 1):
		for aim: Vector3i in [ShipInput.NOSE_AIM_Q, Vector3i(0, 200, -980)]:
			var input: ShipInput = ShipInput.new(Vector3i.ZERO, Vector3i.ZERO, false, false, true, true)
			input.slot_choice = choice
			input.aim_q = aim
			var result: String = _round_trip_input(9, 0, input)
			if not result.is_empty():
				return "choice %d, aim %s: %s" % [choice, aim, result]
	return ""


func test_encode_input_refuses_an_unknown_slot_choice() -> String:
	var input: ShipInput = ShipInput.new()
	input.slot_choice = ShipInput.SLOT_CHOICE_DUMP + 1
	if not NetMessages.encode_input(1, 0, input).is_empty():
		return "encoded slot choice %d" % input.slot_choice
	return ""


## The headlight switch rides in the second flags byte (#1602, CMB-5): it
## travels alone and beside an aim, and a second byte with any other bit set
## is refused whole, so one input still has exactly one packet (MP-2).
func test_the_headlight_switch_travels_in_the_second_flags_byte() -> String:
	for aim: Vector3i in [ShipInput.NOSE_AIM_Q, Vector3i(0, 200, -980)]:
		var input: ShipInput = ShipInput.new()
		input.headlight_toggle = true
		input.aim_q = aim
		var result: String = _round_trip_input(3, 0, input)
		if not result.is_empty():
			return "aim %s: %s" % [aim, result]
		var bytes: PackedByteArray = NetMessages.encode_input(3, 0, input)
		if bytes[NetMessages.MORE_FLAGS_OFFSET] != NetMessages.HEADLIGHT_FLAG or bytes[NetMessages.FLAGS_OFFSET] & 0x0F != 0:
			return "aim %s: flags 0x%02x 0x%02x" % [aim, bytes[NetMessages.FLAGS_OFFSET], bytes[NetMessages.MORE_FLAGS_OFFSET]]
	# Bit 1 widens the turn (#2350): on a narrow packet it leaves the turn short.
	var narrow: PackedByteArray = NetMessages.encode_input(1, 0, ShipInput.new())
	narrow.encode_u8(NetMessages.MORE_FLAGS_OFFSET, NetInputWire.WIDE_TURN_FLAG)
	var short: String = _expect_error(narrow, "truncated input")
	if not short.is_empty():
		return "wide turn flag on a narrow packet: %s" % short
	for more: int in range(4, 256):
		var bytes: PackedByteArray = NetMessages.encode_input(1, 0, ShipInput.new())
		bytes.encode_u8(NetMessages.MORE_FLAGS_OFFSET, more)
		var result: String = _expect_error(bytes, "unknown bits")
		if not result.is_empty():
			return "second flags byte 0x%02x: %s" % [more, result]
	return ""
