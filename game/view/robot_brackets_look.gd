class_name RobotBracketsLook
extends RefCounted

## Parses `res://view/robot_brackets.json`, the look of the brackets around
## every robot in view (#2446, CMB-3, CMB-6, ARC-4):
##
##     {"capacity": 1..256, "margin": 1..4, "min_degrees": 0.2..20,
##      "corner_share": 0.05..0.5, "line_share": 0.01..0.3,
##      "target_scale": 1..3, "fade_start_m": 1..500, "fade_end_m": 2..1000,
##      "color": [r, g, b, a], "target_color": [r, g, b, a],
##      "pickups": {...}}
##
## `capacity` is how many brackets the one multimesh holds before it must grow
## (the stress scene has 20 robots, so the shipped 24 never grows there).
## A bracket's side is the drawn robot's size times 2 `margin`, but never
## smaller than `min_degrees` seen from the eye, so a far robot still shows a
## mark. Each of its four corners has arms `corner_share` of the side long and
## `line_share` of it thick. The robot the guns would hit is `target_scale`
## larger and drawn in `target_color`. From `fade_start_m` to `fade_end_m` the
## alpha falls to nothing; past it no bracket is drawn. `pickups` is the look
## of the pickups' brackets (#2448), parsed by `PickupBracketsLook`.

const DEFAULT_FILE: String = "res://view/robot_brackets.json"

const RANGES: Dictionary[String, Array] = {
	"capacity": [1.0, 256.0],
	"margin": [1.0, 4.0],
	"min_degrees": [0.2, 20.0],
	"corner_share": [0.05, 0.5],
	"line_share": [0.01, 0.3],
	"target_scale": [1.0, 3.0],
	"fade_start_m": [1.0, 500.0],
	"fade_end_m": [2.0, 1000.0],
}
const COLOR_KEYS: Array[String] = ["color", "target_color"]

## Look used when the file is missing or rejected; matches the shipped file.
const FALLBACK: Dictionary = {
	"capacity": 24.0,
	"margin": 1.4,
	"min_degrees": 1.5,
	"corner_share": 0.28,
	"line_share": 0.07,
	"target_scale": 1.35,
	"fade_start_m": 30.0,
	"fade_end_m": 90.0,
	"color": Color(1.0, 0.62, 0.18, 0.9),
	"target_color": Color(1.0, 0.2, 0.15, 1.0),
	"pickups": PickupBracketsLook.FALLBACK,
}


## The look in `path`, or `FALLBACK` when it is missing or rejected.
static func load_file(path: String = DEFAULT_FILE) -> Dictionary:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_warning("%s missing, using the built-in robot bracket look" % path)
		return FALLBACK
	var look: Dictionary = parse(file.get_as_text())
	if look.has("error"):
		push_warning("%s rejected: %s" % [path, look["error"]])
		return FALLBACK
	return look


## The look with colours as `Color` and numbers as floats, or a dictionary
## holding only `"error"`, which names the key.
static func parse(text: String) -> Dictionary:
	var json: JSON = JSON.new()
	if json.parse(text) != OK:
		return _rejected("invalid JSON at line %d: %s" % [json.get_error_line(), json.get_error_message()])
	if typeof(json.data) != TYPE_DICTIONARY:
		return _rejected("top level must be a JSON object")
	var data: Dictionary = json.data
	for key: Variant in data:
		if typeof(key) != TYPE_STRING or not FALLBACK.has(key):
			return _rejected("unknown key \"%s\"" % str(key))
	for key: String in FALLBACK:
		if not data.has(key):
			return _rejected("missing key \"%s\"" % key)
	var look: Dictionary = {}
	for key: String in RANGES:
		var value: Variant = data[key]
		# A bool must not pass as 0 or 1.
		if typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_INT:
			return _rejected("\"%s\" must be a number" % key)
		var bounds: Array = RANGES[key]
		if float(value) < float(bounds[0]) or float(value) > float(bounds[1]):
			return _rejected("\"%s\" is %s, must be within %s..%s" % [key, value, bounds[0], bounds[1]])
		look[key] = float(value)
	if float(look["fade_end_m"]) <= float(look["fade_start_m"]):
		return _rejected("\"fade_end_m\" must be more than \"fade_start_m\"")
	if float(look["corner_share"]) <= float(look["line_share"]):
		return _rejected("\"corner_share\" must be more than \"line_share\"")
	for key: String in COLOR_KEYS:
		var parts: Variant = data[key]
		if typeof(parts) != TYPE_ARRAY or (parts as Array).size() != 4:
			return _rejected("\"%s\" must be [red, green, blue, alpha]" % key)
		for part: Variant in parts:
			if typeof(part) != TYPE_FLOAT and typeof(part) != TYPE_INT:
				return _rejected("\"%s\" must be [red, green, blue, alpha]" % key)
			if float(part) < 0.0 or float(part) > 1.0:
				return _rejected("\"%s\" has %s, must be within 0..1" % [key, part])
		look[key] = Color(float(parts[0]), float(parts[1]), float(parts[2]), float(parts[3]))
	var pickups: Dictionary = PickupBracketsLook.parse_section(data[PickupBracketsLook.KEY])
	if pickups.has("error"):
		return _rejected(pickups["error"])
	look[PickupBracketsLook.KEY] = pickups
	return look


static func _rejected(reason: String) -> Dictionary:
	return {"error": reason}
