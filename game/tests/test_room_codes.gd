extends RefCounted

## Room codes, the room registry and the room packets (MP-4, #2294), with no
## socket: codes are five letters of the agreed alphabet and never repeat among
## open rooms, rooms open, are found, close and expire, and the limit holds.


func test_codes_are_five_letters_of_the_alphabet() -> String:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 2294
	for draw: int in 2000:
		var code: String = RoomCodes.fresh(rng, {})
		if code.length() != 5:
			return "code '%s' is not five letters" % code
		for letter: String in code:
			if not RoomCodes.ALPHABET.contains(letter):
				return "code '%s' has '%s'" % [code, letter]
	for alike: String in ["B", "I", "L", "O", "Q", "S", "U", "V", "Z", "0", "1", "2", "5", "8"]:
		if RoomCodes.ALPHABET.contains(alike):
			return "the alphabet has %s, which reads like another letter or a digit" % alike
	return ""


func test_codes_never_repeat_among_open_rooms() -> String:
	# 500 rooms open at once from one seed all get different codes.
	var registry: RoomRegistry = RoomRegistry.new(7, 500)
	var seen: Dictionary[String, bool] = {}
	for owner: int in 500:
		var opened: Dictionary = registry.register(owner, "10.0.0.1", 24750, 0.0)
		if opened.has("error"):
			return "room %d refused: %s" % [owner, opened["error"]]
		if seen.has(opened["code"]):
			return "code %s was handed out twice" % opened["code"]
		seen[opened["code"]] = true
	# `fresh` skips a code that is taken.
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 1
	var first: String = RoomCodes.fresh(rng, {})
	rng.seed = 1
	if RoomCodes.fresh(rng, {first: true}) == first:
		return "fresh returned a taken code"
	return ""


func test_typed_codes_are_normalised() -> String:
	var cases: Dictionary[String, String] = {"acdef": "ACDEF", " AC-DEF ": "ACDEF", "ac def": "ACDEF",
		"ACDE": "", "ACDEFG": "", "ABCDE": "", "AC0EF": ""}
	for typed: String in cases:
		if RoomCodes.normalise(typed) != cases[typed]:
			return "'%s' read as '%s', not '%s'" % [typed, RoomCodes.normalise(typed), cases[typed]]
	return ""


func test_a_room_opens_is_found_and_closes() -> String:
	var registry: RoomRegistry = RoomRegistry.new(3)
	var opened: Dictionary = registry.register(11, "203.0.113.5", 24750, 10.0)
	if opened.has("error"):
		return "refused: %s" % opened["error"]
	var code: String = opened["code"]
	var found: Dictionary = registry.lookup(code.to_lower(), 20.0)
	if found.get("address", "") != "203.0.113.5" or found.get("port", 0) != 24750:
		return "lookup gave %s" % found
	if registry.close_owner(11) != code or registry.open_rooms() != 0:
		return "closing the host's room left %d open" % registry.open_rooms()
	if not str(registry.lookup(code, 30.0).get("error", "")).begins_with("no room has the code %s" % code):
		return "a closed room was still found: %s" % registry.lookup(code, 30.0)
	return ""


func test_a_host_that_registers_again_keeps_one_room() -> String:
	var registry: RoomRegistry = RoomRegistry.new(3)
	var first: String = registry.register(1, "a", 24750, 0.0)["code"]
	var second: String = registry.register(1, "a", 24751, 1.0)["code"]
	if registry.open_rooms() != 1 or registry.codes() != [second]:
		return "rooms %s after registering twice" % [registry.codes()]
	if registry.lookup(first, 2.0).has("address") and first != second:
		return "the old code still leads somewhere"
	return ""


func test_unknown_malformed_and_expired_codes_are_refused_clearly() -> String:
	var registry: RoomRegistry = RoomRegistry.new(5, 10, 100.0)
	var code: String = registry.register(1, "a", 24750, 0.0)["code"]
	var expired: String = str(registry.lookup(code, 100.0).get("error", ""))
	if expired != "room %s has expired; ask the host for a new code" % code:
		return "expired lookup said '%s'" % expired
	if registry.open_rooms() != 0:
		return "the expired room is still open"
	var unknown: String = str(registry.lookup("WWWWW", 0.0).get("error", ""))
	if unknown != "no room has the code WWWWW; check it with the host":
		return "unknown lookup said '%s'" % unknown
	var malformed: String = str(registry.lookup("AB1", 0.0).get("error", ""))
	if malformed != "\"AB1\" is not a room code: codes are 5 letters":
		return "malformed lookup said '%s'" % malformed
	return ""


func test_the_registry_refuses_rooms_past_its_limit() -> String:
	var registry: RoomRegistry = RoomRegistry.new(9, 3)
	for owner: int in 3:
		if registry.register(owner, "a", 24750, 0.0).has("error"):
			return "room %d of 3 refused" % owner
	var refused: Dictionary = registry.register(3, "a", 24750, 0.0)
	if refused.get("error", "") != "the server already has its limit of 3 rooms open; try again later":
		return "the fourth room got %s" % refused
	registry.close_owner(0)
	if registry.register(3, "a", 24750, 0.0).has("error"):
		return "a room was refused after one closed"
	if registry.register(9, "a", 0, 0.0).get("error", "") != "the game port 0 is not a UDP port":
		return "a port of 0 was taken"
	return ""


func test_room_packets_round_trip_and_refuse_garbage() -> String:
	var cases: Array[Array] = [
		[RoomMessages.encode_register(24750), {"type": RoomMessages.TYPE_REGISTER, "port": 24750}],
		[RoomMessages.encode_room("ACDEF"), {"type": RoomMessages.TYPE_ROOM, "code": "ACDEF"}],
		[RoomMessages.encode_join("ACDEF"), {"type": RoomMessages.TYPE_JOIN, "code": "ACDEF"}],
		[RoomMessages.encode_found("203.0.113.5", 24750),
			{"type": RoomMessages.TYPE_FOUND, "port": 24750, "address": "203.0.113.5"}],
		[RoomMessages.encode_refused("no room"), {"type": RoomMessages.TYPE_REFUSED, "reason": "no room"}],
		[RoomMessages.encode_close(), {"type": RoomMessages.TYPE_CLOSE}],
		[RoomMessages.encode_relay_join("ACDEF"), {"type": RoomMessages.TYPE_RELAY_JOIN, "code": "ACDEF"}],
		[RoomMessages.encode_seated(2), {"type": RoomMessages.TYPE_SEATED, "seat": 2}],
		[RoomMessages.encode_data(3, PackedByteArray([7, 8])),
			{"type": RoomMessages.TYPE_DATA, "seat": 3, "packet": PackedByteArray([7, 8])}],
		[RoomMessages.encode_left(1), {"type": RoomMessages.TYPE_LEFT, "seat": 1}],
	]
	for case: Array in cases:
		var decoded: Dictionary = RoomMessages.decode(case[0])
		if decoded != case[1]:
			return "decoded %s, expected %s" % [decoded, case[1]]
	var old: PackedByteArray = RoomMessages.encode_join("ACDEF")
	old[1] = RoomMessages.VERSION + 1
	if not str(RoomMessages.decode(old).get("error", "")).begins_with("room protocol version mismatch"):
		return "another version was not refused by name"
	for garbage: PackedByteArray in [PackedByteArray(), PackedByteArray([99]),
			PackedByteArray([RoomMessages.TYPE_ROOM, 65]), PackedByteArray([RoomMessages.TYPE_FOUND, 1, 2, 9]),
			PackedByteArray([RoomMessages.TYPE_DATA]), PackedByteArray([RoomMessages.TYPE_SEATED, 1, 2])]:
		if not RoomMessages.decode(garbage).has("error"):
			return "garbage %s decoded" % garbage
	return ""
