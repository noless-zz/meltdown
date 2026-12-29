extends RefCounted

## The session packets (#2291, #2303): welcome, rejoin, state and ship lost
## round-trip, and a wrong size or a value out of range is refused.


func test_welcome_and_rejoin_round_trip() -> String:
	for ship: int in [0, 3, NetMessages.MAX_SHIP_INDEX]:
		for token: int in [0, 123456789, 0xFFFFFFFF]:
			for type: int in [NetSessionMessages.TYPE_WELCOME, NetSessionMessages.TYPE_REJOIN]:
				var bytes: PackedByteArray = NetSessionMessages.encode_welcome(ship, token) \
						if type == NetSessionMessages.TYPE_WELCOME \
						else NetSessionMessages.encode_rejoin(ship, token)
				if bytes.size() != NetSessionMessages.WELCOME_SIZE:
					return "type %d is %d bytes" % [type, bytes.size()]
				var message: Dictionary = NetMessages.decode(bytes)
				if message.get("type", -1) != type or message.get("ship", -1) != ship \
						or message.get("token", -1) != token:
					return "type %d ship %d token %d came back as %s" % [type, ship, token, message]
	if not NetSessionMessages.encode_welcome(-1, 0).is_empty() \
			or not NetSessionMessages.encode_welcome(256, 0).is_empty() \
			or not NetSessionMessages.encode_rejoin(0, -1).is_empty():
		return "an index or token out of range was encoded"
	return ""


func test_state_and_ship_lost_round_trip() -> String:
	var state: PackedByteArray = PackedByteArray([1, 2, 3, 250])
	var message: Dictionary = NetMessages.decode(NetSessionMessages.encode_state(18000, state))
	if message.get("type", -1) != NetSessionMessages.TYPE_STATE or message.get("tick", -1) != 18000 \
			or message.get("state", PackedByteArray()) != state:
		return "state came back as %s" % message
	message = NetMessages.decode(NetSessionMessages.encode_ship_lost(18001, 2))
	if message.get("type", -1) != NetSessionMessages.TYPE_SHIP_LOST or message.get("tick", -1) != 18001 \
			or message.get("ship", -1) != 2:
		return "ship_lost came back as %s" % message
	if not NetSessionMessages.encode_ship_lost(-1, 0).is_empty() \
			or not NetSessionMessages.encode_ship_lost(0, 256).is_empty():
		return "a ship_lost out of range was encoded"
	return ""


func test_a_request_for_the_state_round_trips() -> String:
	var message: Dictionary = NetMessages.decode(NetSessionMessages.encode_resync())
	return "" if message == {"type": NetSessionMessages.TYPE_RESYNC} else "resync came back as %s" % message


func test_the_word_that_the_run_is_suspended_round_trips() -> String:
	var message: Dictionary = NetMessages.decode(NetSessionMessages.encode_suspended())
	return "" if message == {"type": NetSessionMessages.TYPE_SUSPENDED} else "suspended came back as %s" % message


func test_bad_sizes_are_refused() -> String:
	var cases: Dictionary[String, PackedByteArray] = {
		"truncated welcome": PackedByteArray([NetSessionMessages.TYPE_WELCOME, 1]),
		"oversized rejoin": PackedByteArray([NetSessionMessages.TYPE_REJOIN, 1, 0, 0, 0, 0, 0]),
		"truncated state": PackedByteArray([NetSessionMessages.TYPE_STATE, 0, 0]),
		"oversized resync": PackedByteArray([NetSessionMessages.TYPE_RESYNC, 0]),
		"oversized suspended": PackedByteArray([NetSessionMessages.TYPE_SUSPENDED, 0]),
		"truncated ship_lost": PackedByteArray([NetSessionMessages.TYPE_SHIP_LOST, 0, 0, 0, 0]),
	}
	for expected: String in cases:
		var message: Dictionary = NetMessages.decode(cases[expected])
		if not String(message.get("error", "")).begins_with(expected):
			return "expected '%s', got %s" % [expected, message]
	return ""
