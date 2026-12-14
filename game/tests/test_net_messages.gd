extends "res://tests/net_messages_checks.gd"

## `NetMessages` round-trips every message exactly and refuses malformed
## packets whole (MP-2, MP-7, MP-11, ARC-2).
##
## Input packets have their own file, `test_net_messages_input.gd`, so each
## stays under the 300-line limit (issue #2121); the shared checks are in
## `net_messages_checks.gd`.


func test_hello_round_trip() -> String:
	for build: String in ["", "a1b2c3d", "0123456789abcdef0123456789abcdef01234567 ünïcode"]:
		var message: Dictionary = NetMessages.decode(NetMessages.encode_hello(build))
		if message.has("error"):
			return "hello '%s' failed: %s" % [build, message["error"]]
		if message["type"] != NetMessages.TYPE_HELLO or message["build"] != build:
			return "hello '%s' came back as %s" % [build, message]
		if message["protocol"] != NetMessages.PROTOCOL_VERSION:
			return "protocol came back as %s" % message["protocol"]
	return ""


func test_hello_with_another_protocol_reports_the_mismatch() -> String:
	var other: int = NetMessages.PROTOCOL_VERSION + 1
	var result: String = _expect_error(NetMessages.encode_hello("abc", other), "protocol version mismatch")
	if not result.is_empty():
		return result
	var error: String = NetMessages.decode(NetMessages.encode_hello("abc", other))["error"]
	if not error.contains(str(other)) or not error.contains(str(NetMessages.PROTOCOL_VERSION)):
		return "mismatch error '%s' does not name both versions" % error
	return ""


func test_hello_refuses_an_overlong_build() -> String:
	if not NetMessages.encode_hello("x".repeat(NetMessages.MAX_BUILD_BYTES)).size() > 0:
		return "the longest allowed build was refused"
	if not NetMessages.encode_hello("x".repeat(NetMessages.MAX_BUILD_BYTES + 1)).is_empty():
		return "an overlong build was encoded"
	return ""


func test_state_hash_round_trip() -> String:
	var sim: Sim = Sim.new(42)
	for value: int in [0, sim.state_hash(), -1, 0x7FFFFFFFFFFFFFFF, -0x7FFFFFFFFFFFFFFF - 1]:
		for tick: int in [0, 99, NetMessages.MAX_TICK]:
			var message: Dictionary = NetMessages.decode(NetMessages.encode_state_hash(tick, value))
			if message.has("error"):
				return "hash %d failed: %s" % [value, message["error"]]
			if message["type"] != NetMessages.TYPE_STATE_HASH or message["tick"] != tick or message["hash"] != value:
				return "hash %d at tick %d came back as %s" % [value, tick, message]
	if not NetMessages.encode_state_hash(-1, 0).is_empty():
		return "a negative tick was encoded"
	return ""


func test_truncated_packets_are_refused_whole() -> String:
	var packets: Dictionary = {
		"hello": NetMessages.encode_hello("abcdef"),
		"input": NetMessages.encode_input(5, 1, ShipInput.new(Vector3i(1, 2, 3), Vector3i(4, 5, 6), true)),
		"state_hash": NetMessages.encode_state_hash(5, 123456),
	}
	for name: String in packets:
		var bytes: PackedByteArray = packets[name]
		for size: int in range(1, bytes.size()):
			var result: String = _expect_error(bytes.slice(0, size), "truncated " + name)
			if not result.is_empty():
				return "%s cut to %d bytes: %s" % [name, size, result]
	return _expect_error(PackedByteArray(), "empty")


func test_oversized_packets_are_refused_whole() -> String:
	var packets: Dictionary = {
		"hello": NetMessages.encode_hello("abcdef"),
		"input": NetMessages.encode_input(5, 1, ShipInput.new()),
		"state_hash": NetMessages.encode_state_hash(5, 123456),
	}
	for name: String in packets:
		var bytes: PackedByteArray = (packets[name] as PackedByteArray).duplicate()
		bytes.append(0)
		var result: String = _expect_error(bytes, "oversized " + name)
		if not result.is_empty():
			return result
	return ""


func test_unknown_type_is_refused() -> String:
	for type: int in [0, 5, 255]:
		var result: String = _expect_error(PackedByteArray([type, 0, 0, 0, 0]), "unknown message type %d" % type)
		if not result.is_empty():
			return result
	return ""


func test_welcome_round_trips_and_refuses_bad_sizes() -> String:
	for ship: int in [0, 3, NetMessages.MAX_SHIP_INDEX]:
		var bytes: PackedByteArray = NetMessages.encode_welcome(ship)
		if bytes.size() != NetMessages.WELCOME_SIZE:
			return "welcome for ship %d is %d bytes" % [ship, bytes.size()]
		var message: Dictionary = NetMessages.decode(bytes)
		if message.get("type", -1) != NetMessages.TYPE_WELCOME or message.get("ship", -1) != ship:
			return "welcome for ship %d decoded as %s" % [ship, message]
	if not NetMessages.encode_welcome(-1).is_empty() or not NetMessages.encode_welcome(256).is_empty():
		return "a ship index that does not fit a byte was encoded"
	var result: String = _expect_error(PackedByteArray([NetMessages.TYPE_WELCOME]), "truncated welcome")
	if result.is_empty():
		result = _expect_error(PackedByteArray([NetMessages.TYPE_WELCOME, 1, 0]), "oversized welcome")
	return result
