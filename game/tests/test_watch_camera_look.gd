extends RefCounted

## The watching camera's look file (#3195, ARC-4).


func test_the_shipped_look_parses_and_matches_the_fallback() -> String:
	var look: Dictionary = WatchCameraLook.parse(FileAccess.get_file_as_string(WatchCameraLook.DEFAULT_FILE))
	if look != WatchCameraLook.FALLBACK:
		return "the file gives %s, the fallback is %s" % [look, WatchCameraLook.FALLBACK]
	return ""


func test_a_bad_look_is_rejected_by_name() -> String:
	var text: String = FileAccess.get_file_as_string(WatchCameraLook.DEFAULT_FILE)
	# What to replace, with what, and the key the message must name.
	var cases: Array[PackedStringArray] = [
		["\"clearance_m\": 0.25", "\"clearance_m\": 1.0", "clearance_m"],
		["\"turn_deg_per_s\": 150.0", "\"turn_deg_per_s\": true", "turn_deg_per_s"],
		["\"turn_ease_s\": 0.2", "\"turn_ease_s\": -1", "turn_ease_s"],
		["\"back_out_m_per_s\": 5.0", "\"back_out_m_per_s\": 0", "back_out_m_per_s"],
		["[0.0, 1.6, 6.0]", "[0.0, 1.6]", "behind.offset_m"],
		["[0.0, 1.0, -7.0]", "[0.0, 1.0, -70.0]", "ahead.offset_m"],
		["\"pitch_deg\": -8.0", "\"pitch_deg\": -90.0", "behind.pitch_deg"],
		["\"yaw_deg\": 180.0", "\"yaw_deg\": \"back\"", "ahead.yaw_deg"],
		["\"level\": false", "\"level\": 0", "seat.level"],
		["\"seat\"", "\"nose\"", "nose"],
		["\"turn_ease_s\"", "\"ease\"", "ease"],
	]
	for case: PackedStringArray in cases:
		if not text.contains(case[0]):
			return "the shipped file has no %s" % case[0]
		var look: Dictionary = WatchCameraLook.parse(text.replace(case[0], case[1]))
		if not str(look.get("error", "")).contains(case[2]):
			return "%s gave %s" % [case[1], look]
	for bad: String in ["{}", "[]", "{", "{\"views\": 1}"]:
		if not WatchCameraLook.parse(bad).has("error"):
			return "%s was accepted" % bad
	return ""
