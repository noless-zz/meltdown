class_name ExitIrisHangarLook
extends RefCounted

## Parses `res://view/exit_iris_hangar.json`, the carrier's hangar seen
## through the open exit iris (#2231, RUN-3, GFX-1, PRF-2, ARC-4). Kept apart
## from `ExitIrisHangar` so the file's rules can be checked without a scene,
## as `ExitIrisLook` is for the blades:
##
##     {"half_width_m": 2.5..20, "floor_m": -20..-2.5, "ceiling_m": 2.5..20,
##      "depth_m": 5..100, "wall_color": [r, g, b], "far_color": [r, g, b],
##      "rib_spacing_m": 1..20, "rib_width_m": 0..2,
##      "strip_color": [r, g, b], "strip_spacing_m": 1..20,
##      "strip_length_m": 0..20, "strip_width_m": 0.05..2,
##      "deck_color": [r, g, b], "deck_lane_m": 0.5..10,
##      "deck_spacing_m": 0.5..20, "deck_size_m": 0.05..2,
##      "back_band_height_m": 0..10, "back_band_width_m": 0..2,
##      "skin_light": 0..1, "exit_draw_calls_max": 1..16}
##
## The hangar is a box in the iris's space: across `half_width_m` either side,
## from `floor_m` below the iris's centre to `ceiling_m` above it, running
## `depth_m` back from the wall. Its walls fade from `wall_color` at the mouth
## to `far_color` at the back, with darker ribs; ceiling strips, a lane of
## deck lamps either side of the middle and a band on the back wall are its
## lights, painted, never real lights (PRF-2). `skin_light` is how bright a
## white skin pack picture is on the walls and deck at the mouth (#2658), well
## under the lamps so they still read as lit. `exit_draw_calls_max` caps what
## the whole exit draws: the sign's ring and word, the blades and the hangar.

const DEFAULT_FILE: String = "res://view/exit_iris_hangar.json"

## Inclusive ranges of the number keys. The smallest box still holds the
## 2 m exit ring with room round it.
const RANGES: Dictionary[String, Array] = {
	"half_width_m": [2.5, 20.0],
	"floor_m": [-20.0, -2.5],
	"ceiling_m": [2.5, 20.0],
	"depth_m": [5.0, 100.0],
	"rib_spacing_m": [1.0, 20.0],
	"rib_width_m": [0.0, 2.0],
	"strip_spacing_m": [1.0, 20.0],
	"strip_length_m": [0.0, 20.0],
	"strip_width_m": [0.05, 2.0],
	"deck_lane_m": [0.5, 10.0],
	"deck_spacing_m": [0.5, 20.0],
	"deck_size_m": [0.05, 2.0],
	"back_band_height_m": [0.0, 10.0],
	"back_band_width_m": [0.0, 2.0],
	"skin_light": [0.0, 1.0],
	"exit_draw_calls_max": [1.0, 16.0],
}
const COLOR_KEYS: Array[String] = ["wall_color", "far_color", "strip_color", "deck_color"]
const INTEGER_KEYS: Array[String] = ["exit_draw_calls_max"]

## Look used when the file is missing or rejected; matches the shipped file.
const FALLBACK: Dictionary = {
	"half_width_m": 6.0,
	"floor_m": -3.0,
	"ceiling_m": 4.5,
	"depth_m": 36.0,
	"wall_color": Color(0.12, 0.13, 0.145),
	"far_color": Color(0.008, 0.01, 0.014),
	"rib_spacing_m": 4.0,
	"rib_width_m": 0.35,
	"strip_color": Color(0.82, 0.88, 0.95),
	"strip_spacing_m": 6.0,
	"strip_length_m": 3.5,
	"strip_width_m": 0.3,
	"deck_color": Color(1.0, 0.62, 0.22),
	"deck_lane_m": 1.6,
	"deck_spacing_m": 3.0,
	"deck_size_m": 0.3,
	"back_band_height_m": 1.2,
	"back_band_width_m": 0.18,
	"skin_light": 0.3,
	"exit_draw_calls_max": 4,
}

static var _shared: Dictionary = {}


## The shipped look, read once; the fallback when the file is missing or
## rejected, with the reason pushed as a warning.
static func shared() -> Dictionary:
	if _shared.is_empty():
		_shared = load_file(DEFAULT_FILE)
	return _shared


## The look in `path`, or `FALLBACK` when it is missing or rejected.
static func load_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_warning("%s missing, using the built-in hangar look" % path)
		return FALLBACK
	var look: Dictionary = parse(FileAccess.get_file_as_string(path))
	if look.has("error"):
		push_warning("%s rejected: %s" % [path, look["error"]])
		return FALLBACK
	return look


## Returns the look with colours as `Color`, numbers as floats (the draw-call
## cap as an int), or a dictionary holding only `"error"`, which names the field.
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
		if INTEGER_KEYS.has(key) and float(value) != floorf(float(value)):
			return _rejected("\"%s\" must be a whole number" % key)
		look[key] = int(value) if INTEGER_KEYS.has(key) else float(value)
	for key: String in COLOR_KEYS:
		var color: Variant = data[key]
		if typeof(color) != TYPE_ARRAY or (color as Array).size() != 3:
			return _rejected("\"%s\" must be [red, green, blue]" % key)
		for part: Variant in color:
			if (typeof(part) != TYPE_FLOAT and typeof(part) != TYPE_INT) or float(part) < 0.0 or float(part) > 1.0:
				return _rejected("\"%s\" must be three numbers within 0..1" % key)
		look[key] = Color(float(color[0]), float(color[1]), float(color[2]))
	return look


static func _rejected(message: String) -> Dictionary:
	return {"error": message}
