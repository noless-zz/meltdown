extends RefCounted

## The launch wall must leave room for the exit ring (#2874, ARC-4, GFX-2,
## SKN-3): the ring's radius lives in `escape_cue_look.json` and the wall's in
## `exit_iris_launch.json`, so a pairing that does not fit is refused with a
## reason naming both keys and both files, and the built-in look is used.

const TEMP_FILE: String = "user://t2874_exit_iris_launch.json"
const NAMED: Array[String] = ["\"wall_radius_m\"", "\"exit_ring_radius_m\"", "exit_iris_launch.json", "escape_cue_look.json"]


## The shipped file's text with `changes` made to it.
func _text(changes: Dictionary = {}) -> String:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ExitIrisLaunchLook.DEFAULT_FILE))
	data.merge(changes, true)
	return JSON.stringify(data)


## What `load_file` makes of `text` for an exit ring of `ring` m.
func _loaded(text: String, ring: float) -> Dictionary:
	var file: FileAccess = FileAccess.open(TEMP_FILE, FileAccess.WRITE)
	file.store_string(text)
	file.close()
	var look: Dictionary = ExitIrisLaunchLook.load_file(TEMP_FILE, ring)
	DirAccess.remove_absolute(TEMP_FILE)
	return look


## "" when `text` is refused for a ring of `ring` m, naming both keys and files.
func _refusal_problem(text: String, ring: float) -> String:
	var parsed: Dictionary = ExitIrisLaunchLook.parse(text, ring)
	if not parsed.has("error"):
		return "a ring of %.2f m is accepted" % ring
	for part: String in NAMED:
		if not String(parsed["error"]).contains(part):
			return "the reason does not name %s: %s" % [part, parsed["error"]]
	return ""


func test_the_shipped_pair_loads_unchanged() -> String:
	var ring: float = ExitIrisLaunchLook.exit_ring_radius()
	var cue: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(EscapeCueLook.DEFAULT_FILE))
	if not is_equal_approx(ring, float(cue["exit_ring_radius_m"])):
		return "the launch reads a ring of %.2f m, the file has %s" % [ring, cue["exit_ring_radius_m"]]
	var parsed: Dictionary = ExitIrisLaunchLook.parse(_text())
	if parsed.has("error"):
		return "the shipped pair is refused: %s" % parsed["error"]
	var data: Dictionary = JSON.parse_string(_text())
	for key: String in ExitIrisLaunchLook.RANGES:
		if not is_equal_approx(float(parsed[key]), float(data[key])):
			return "\"%s\" is %s, the file has %s" % [key, parsed[key], data[key]]
	return "" if ExitIrisLaunchLook.load_file() == parsed else "the loaded look is not the shipped file's"


func test_a_wall_smaller_than_the_ring_is_refused_and_the_default_used() -> String:
	# Another colour, so the built-in look cannot be mistaken for this file's.
	var text: String = _text({"wall_radius_m": 4.0, "rim_color": [1.0, 0.0, 0.0]})
	var problem: String = _refusal_problem(text, 5.0)
	if problem != "":
		return problem
	if _loaded(text, 5.0) != ExitIrisLaunchLook.FALLBACK:
		return "the refused file's look is used"
	# The ring, not the file, must be what the refusal rests on.
	return "" if _loaded(text, 1.0)["rim_color"] == Color.RED else "the same wall is refused for a ring of 1 m"


func test_the_largest_ring_is_refused_with_the_shipped_wall() -> String:
	# Refused: the shipped 16 m wall is wider than the 10 m ring and its rim, but
	# the rock 3 m behind so wide an opening needs about 16.8 m.
	var largest: float = float(EscapeCueLook.RANGES["exit_ring_radius_m"][1])
	var problem: String = _refusal_problem(_text(), largest)
	if problem != "":
		return problem
	var parsed: Dictionary = ExitIrisLaunchLook.parse(_text({"wall_radius_m": 17.0}), largest)
	return "" if not parsed.has("error") else "a 17 m wall is refused too: %s" % parsed["error"]


func test_the_rim_needs_room_too() -> String:
	# A shallow rock far off spreads less than the rim is wide, so the rim decides.
	var ring: float = 0.5
	var values: Dictionary = ExitIrisLaunchLook.FALLBACK.duplicate()
	values.merge({"distance_m": 12.0, "rock_depth_m": 0.5}, true)
	var rock: float = ExitIrisLaunchLook.rock_radius(ring, values)
	var rim: float = ring + ExitIrisLaunchLook.RIM_WIDTH_M
	if rock >= rim:
		return "the rock needs %.3f m, the rim %.3f m" % [rock, rim]
	values["wall_radius_m"] = (rock + rim) / 2.0
	if ExitIrisLaunchLook.wall_problem(values, ring) == "":
		return "a wall that cuts through the rim is accepted"
	values["wall_radius_m"] = rim
	return ExitIrisLaunchLook.wall_problem(values, ring)
