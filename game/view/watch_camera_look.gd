class_name WatchCameraLook
extends RefCounted

## Parses `res://view/watch_camera_look.json`: where the camera that watches a
## teammate stands in each view and how fast it follows (#3195, ARC-4).
##
##     {"clearance_m": 0.05..0.9, "turn_deg_per_s": 10..720, "turn_ease_s": 0..2,
##      "back_out_m_per_s": 0.5..100,
##      "views": {"behind": VIEW, "seat": VIEW, "ahead": VIEW}}
##     VIEW: {"offset_m": [right, up, back], "yaw_deg": -180..180,
##            "pitch_deg": -89..89, "level": true | false}
##
## `clearance_m` is the camera's distance from rock. It stays under a ship's
## radius (1 m), so the ship's own place always has room for the camera.
## `turn_deg_per_s` is the fastest a level view turns after the ship, and
## `turn_ease_s` how long it takes over most of a small turn. A camera a wall
## has pushed in moves back out at `back_out_m_per_s`.
##
## `offset_m` is from the ship and `yaw_deg` and `pitch_deg` turn the camera from
## the ship's nose. A `level` view follows the nose smoothly and keeps the
## horizon; one that is not is fixed to the ship and turns and rolls with it.

const DEFAULT_FILE: String = "res://view/watch_camera_look.json"
const BEHIND: String = "behind"
const SEAT: String = "seat"
const AHEAD: String = "ahead"
const VIEWS: Array[String] = [BEHIND, SEAT, AHEAD]
const VIEWS_KEY: String = "views"
const OFFSET_KEY: String = "offset_m"
const LEVEL_KEY: String = "level"
## The furthest a camera may stand from the ship on each axis, metres.
const MAX_OFFSET_M: float = 30.0

## Inclusive ranges of the number keys: of the file, and of each view.
const RANGES: Dictionary[String, Array] = {
	"clearance_m": [0.05, 0.9],
	"turn_deg_per_s": [10.0, 720.0],
	"turn_ease_s": [0.0, 2.0],
	"back_out_m_per_s": [0.5, 100.0],
}
const VIEW_RANGES: Dictionary[String, Array] = {
	"yaw_deg": [-180.0, 180.0],
	"pitch_deg": [-89.0, 89.0],
}

## Look used when the file is missing or rejected; matches the shipped file.
const FALLBACK: Dictionary = {
	"clearance_m": 0.25,
	"turn_deg_per_s": 150.0,
	"turn_ease_s": 0.2,
	"back_out_m_per_s": 5.0,
	"views": {
		"behind": {"offset_m": Vector3(0.0, 1.6, 6.0), "yaw_deg": 0.0, "pitch_deg": -8.0, "level": true},
		"seat": {"offset_m": Vector3.ZERO, "yaw_deg": 0.0, "pitch_deg": 0.0, "level": false},
		"ahead": {"offset_m": Vector3(0.0, 1.0, -7.0), "yaw_deg": 180.0, "pitch_deg": -6.0, "level": true},
	},
}


## The look in `path`, or `FALLBACK` when it is missing or rejected.
static func load_file(path: String = DEFAULT_FILE) -> Dictionary:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_warning("%s missing, using the built-in watching camera" % path)
		return FALLBACK
	var look: Dictionary = parse(file.get_as_text())
	if look.has("error"):
		push_warning("%s rejected: %s" % [path, look["error"]])
		return FALLBACK
	return look


## Returns the look with offsets as `Vector3` and numbers as floats, or a
## dictionary holding only `"error"`, which names the key.
static func parse(text: String) -> Dictionary:
	var json: JSON = JSON.new()
	if json.parse(text) != OK:
		return _rejected("invalid JSON at line %d: %s" % [json.get_error_line(), json.get_error_message()])
	var problem: String = _keys_problem(json.data, FALLBACK.keys(), "the file")
	if problem != "":
		return _rejected(problem)
	var data: Dictionary = json.data
	var look: Dictionary = {}
	problem = _read_numbers(data, RANGES, "", look)
	if problem == "":
		problem = _keys_problem(data[VIEWS_KEY], VIEWS, "\"views\"")
	if problem != "":
		return _rejected(problem)
	var views: Dictionary = {}
	for view: String in VIEWS:
		var read: Dictionary = {}
		problem = _read_view(data[VIEWS_KEY][view], view, read)
		if problem != "":
			return _rejected(problem)
		views[view] = read
	look[VIEWS_KEY] = views
	return look


static func _read_view(value: Variant, view: String, read: Dictionary) -> String:
	var problem: String = _keys_problem(value, (FALLBACK[VIEWS_KEY][view] as Dictionary).keys(), "\"%s\"" % view)
	if problem != "":
		return problem
	var data: Dictionary = value
	var offset: Variant = data[OFFSET_KEY]
	if typeof(offset) != TYPE_ARRAY or (offset as Array).size() != 3:
		return "\"%s.offset_m\" must be [right, up, back]" % view
	for part: Variant in offset:
		if not _is_number(part) or absf(float(part)) > MAX_OFFSET_M:
			return "\"%s.offset_m\" has %s, must be numbers within %s m" % [view, part, MAX_OFFSET_M]
	read[OFFSET_KEY] = Vector3(float(offset[0]), float(offset[1]), float(offset[2]))
	if typeof(data[LEVEL_KEY]) != TYPE_BOOL:
		return "\"%s.level\" must be true or false" % view
	read[LEVEL_KEY] = data[LEVEL_KEY]
	return _read_numbers(data, VIEW_RANGES, view + ".", read)


static func _read_numbers(data: Dictionary, ranges: Dictionary[String, Array], prefix: String,
		read: Dictionary) -> String:
	for key: String in ranges:
		var low: float = ranges[key][0]
		var high: float = ranges[key][1]
		if not _is_number(data[key]) or float(data[key]) < low or float(data[key]) > high:
			return "\"%s%s\" is %s, must be a number within %s..%s" % [prefix, key, data[key], low, high]
		read[key] = float(data[key])
	return ""


## "" when `value` is an object with exactly `keys`.
static func _keys_problem(value: Variant, keys: Array, what: String) -> String:
	if typeof(value) != TYPE_DICTIONARY:
		return "%s must be a JSON object" % what
	for key: Variant in value:
		if not keys.has(key):
			return "%s has the unknown key \"%s\"" % [what, key]
	for key: String in keys:
		if not (value as Dictionary).has(key):
			return "%s is missing the key \"%s\"" % [what, key]
	return ""


## A bool must not pass as 0 or 1.
static func _is_number(value: Variant) -> bool:
	return typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT


static func _rejected(reason: String) -> Dictionary:
	return {"error": reason}
