class_name SecondarySightLook
extends RefCounted

## Parses `res://view/secondary_sight_look.json`, the look of the secondaries'
## sight (#3157, CMB-6, ARC-4): its shape, how far ahead of the ship it stands
## while a shot would strike nothing within range, its size at that distance,
## its colour, and how much of the colour's alpha it keeps then.
##
##     {"shape": "diamond" | "square", "distance_m": 5..200, "radius_m": 0.05..10,
##      "thickness_m": 0.005..1, "dim_alpha": 0.05..1, "color": [r, g, b, a]}
##
## `radius_m` runs from the middle to a corner. The aim ring (`AimReticleLook`)
## is round and green, so no shape here is round: with both in one place the
## outline alone tells them apart, whatever colours the pilot can see.

const DEFAULT_FILE: String = "res://view/secondary_sight_look.json"
const SHAPE_KEY: String = "shape"
const COLOR_KEY: String = "color"
## Each shape's turn about the line of sight, degrees, from a corner straight up.
const SHAPES: Dictionary[String, float] = {"diamond": 0.0, "square": 45.0}

## Inclusive ranges of the number keys.
const RANGES: Dictionary[String, Array] = {
	"distance_m": [5.0, 200.0],
	"radius_m": [0.05, 10.0],
	"thickness_m": [0.005, 1.0],
	"dim_alpha": [0.05, 1.0],
}

## Look used when the file is missing or rejected; matches the shipped file.
const FALLBACK: Dictionary = {
	"shape": "diamond",
	"distance_m": 25.0,
	"radius_m": 0.8,
	"thickness_m": 0.05,
	"dim_alpha": 0.35,
	"color": Color(1.0, 0.4, 0.9, 0.85),
}


## The look in `path`, or `FALLBACK` when it is missing or rejected.
static func load_file(path: String = DEFAULT_FILE) -> Dictionary:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_warning("%s missing, using the built-in secondary sight look" % path)
		return FALLBACK
	var look: Dictionary = parse(file.get_as_text())
	if look.has("error"):
		push_warning("%s rejected: %s" % [path, look["error"]])
		return FALLBACK
	return look


## Returns the look with the colour as `Color` and numbers as floats, or a
## dictionary holding only `"error"`, which names the key.
static func parse(text: String) -> Dictionary:
	var json: JSON = JSON.new()
	if json.parse(text) != OK:
		return _rejected("invalid JSON at line %d: %s" % [json.get_error_line(), json.get_error_message()])
	if typeof(json.data) != TYPE_DICTIONARY:
		return _rejected("top level must be a JSON object")
	var data: Dictionary = json.data
	for key: Variant in data:
		if not FALLBACK.has(key):
			return _rejected("unknown key \"%s\"" % str(key))
	for key: String in FALLBACK:
		if not data.has(key):
			return _rejected("missing key \"%s\"" % key)
	var shape: Variant = data[SHAPE_KEY]
	if typeof(shape) != TYPE_STRING or not SHAPES.has(shape):
		return _rejected("\"shape\" is %s, must be one of %s" % [shape, ", ".join(SHAPES.keys())])
	var look: Dictionary = {SHAPE_KEY: shape}
	for key: String in RANGES:
		var bounds: Array = RANGES[key]
		if not _is_number(data[key]) or float(data[key]) < float(bounds[0]) or float(data[key]) > float(bounds[1]):
			return _rejected("\"%s\" is %s, must be a number within %s..%s" % [key, data[key], bounds[0], bounds[1]])
		look[key] = float(data[key])
	if float(look["thickness_m"]) >= float(look["radius_m"]):
		return _rejected("\"thickness_m\" must be less than \"radius_m\"")
	var parts: Variant = data[COLOR_KEY]
	if typeof(parts) != TYPE_ARRAY or (parts as Array).size() != 4:
		return _rejected("\"color\" must be [red, green, blue, alpha]")
	for part: Variant in parts:
		if not _is_number(part) or float(part) < 0.0 or float(part) > 1.0:
			return _rejected("\"color\" has %s, must be numbers within 0..1" % part)
	look[COLOR_KEY] = Color(float(parts[0]), float(parts[1]), float(parts[2]), float(parts[3]))
	return look


## A bool must not pass as 0 or 1.
static func _is_number(value: Variant) -> bool:
	return typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT


static func _rejected(reason: String) -> Dictionary:
	return {"error": reason}
