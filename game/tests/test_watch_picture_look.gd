extends RefCounted

## The file of the watched teammate's picture (#3196, ARC-4): the shipped one is
## read, a bad one is refused by the name of its key.


static func _with(key: String, value: Variant) -> Dictionary:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(WatchPictureLook.DEFAULT_FILE))
	data[key] = value
	return WatchPictureLook.parse(JSON.stringify(data))


func test_the_shipped_file_is_read_and_matches_the_fallback() -> String:
	var look: Dictionary = WatchPictureLook.parse(FileAccess.get_file_as_string(WatchPictureLook.DEFAULT_FILE))
	return "" if look == WatchPictureLook.FALLBACK else "read %s" % look


func test_the_size_and_the_rate_are_data() -> String:
	var look: Dictionary = _with("size_px", [640, 360])
	if look.get("size_px") != Vector2i(640, 360):
		return "size read as %s" % look
	for every: int in [1, 2, 3]:
		if _with("every_frames", every).get("every_frames") != every:
			return "every %d read as %s" % [every, _with("every_frames", every)]
	return ""


func test_bad_values_are_refused_by_name() -> String:
	var bad: Array[Array] = [["every_frames", 0], ["every_frames", 4], ["every_frames", 1.5], ["every_frames", true],
		["size_px", [100, 90]], ["size_px", [4096, 576]], ["size_px", [640.5, 360]], ["size_px", 640],
		["fov_deg", 20], ["near_m", 0.5], ["far_m", "far"], ["hide_ship_within_m", -1], ["colour", 1]]
	for each: Array in bad:
		var look: Dictionary = _with(each[0], each[1])
		if not str(look.get("error", "")).contains("\"%s\"" % each[0]):
			return "%s = %s gave %s" % [each[0], each[1], look]
	if not WatchPictureLook.parse("{}").has("error") or not WatchPictureLook.parse("[1]").has("error"):
		return "an empty file is accepted"
	return ""


func test_a_picture_wider_than_the_rooms_are_chosen_for_is_refused() -> String:
	# 90 degrees high fits at 16:9 and not at twice as wide as high.
	if _with("fov_deg", 90).has("error"):
		return "90 degrees at 16:9 is refused: %s" % _with("fov_deg", 90)
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(WatchPictureLook.DEFAULT_FILE))
	data["fov_deg"] = 90
	data["size_px"] = [1200, 600]
	return "" if WatchPictureLook.parse(JSON.stringify(data)).has("error") else "too wide a picture is accepted"
