extends RefCounted

## Shared checks for the `NetMessages` test files. They live in a base script
## rather than in one test file so the message tests could be split by subject
## under the 300-line limit (issue #2121) while both files use one copy.


func _same_input(a: ShipInput, b: ShipInput) -> String:
	for field: String in NetMessages.VECTOR_FIELDS + NetMessages.BOOL_FIELDS + [NetMessages.AIM_FIELD,
			NetMessages.SLOT_CHOICE_FIELD, NetMessages.FIRE_SECONDARY_FIELD, NetMessages.HEADLIGHT_FIELD]:
		if a.get(field) != b.get(field):
			return "%s: sent %s, received %s" % [field, a.get(field), b.get(field)]
	return ""


func _round_trip_input(tick: int, ship: int, input: ShipInput) -> String:
	var bytes: PackedByteArray = NetMessages.encode_input(tick, ship, input)
	if bytes.is_empty():
		return "encode refused a valid input"
	var message: Dictionary = NetMessages.decode(bytes)
	if message.has("error"):
		return "decode failed: %s" % message["error"]
	if message["type"] != NetMessages.TYPE_INPUT or message["tick"] != tick or message["ship"] != ship:
		return "header came back as %s" % message
	return _same_input(input, message["input"])


func _expect_error(bytes: PackedByteArray, text: String) -> String:
	var message: Dictionary = NetMessages.decode(bytes)
	if not message.has("error"):
		return "decoded %s without an error" % message
	if message.size() != 1:
		return "an error came back with other fields: %s" % message
	if not String(message["error"]).contains(text):
		return "error '%s' does not mention '%s'" % [message["error"], text]
	return ""
