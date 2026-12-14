class_name ExitIrisLook
extends RefCounted

## Parses `res://view/exit_iris.json`, the size, blades, colours and times of
## the carrier's pressure iris at the exit (#1887, RUN-3, CMF-3, GFX-2, ARC-4):
##
##     {"blade_count": 5..16, "blade_length_ratio": 1.05..2.0,
##      "blade_width_ratio": 0.25..0.8, "blade_curve_ratio": 1..3,
##      "blade_segments": 2..8, "blade_thickness_m": 0.01..0.2,
##      "blade_gap_m": 0..0.05, "wall_clearance_m": 0..0.2,
##      "closed_deg": -40..40, "closed_gap_m": 0..0.5, "open_deg": 90,
##      "launch_openness": 0.55..0.95, "open_seconds": 1..10,
##      "close_seconds": 0.3..3, "blade_color": [r, g, b], "metallic": 0..1,
##      "roughness": 0..1, "fade_close_presets": [preset numbers],
##      "open_distance_m": 0..200}
##
## Lengths, widths and the curve are fractions of the exit ring's radius,
## which is the iris's opening (`EscapeCueLook`). A blade is curved
## (`ExitIrisBlade`, #2230): its leading edge is an arc of
## `blade_curve_ratio` times the ring's radius, `blade_length_ratio` long and
## drawn in `blade_segments` pieces, and its body is `blade_width_ratio` wide
## behind it. It turns about a pin on the rim from `closed_deg`, where the
## blades overlap over the whole ring, leaving no gap wider than
## `closed_gap_m`, to `open_deg`, where it lies along the rim outside the
## opening; 90 is the only angle at which no part of a blade is inside the
## ring. The blades are stacked in front of the wall the iris is set into, the
## rearmost `wall_clearance_m` off its face.
##
## Once the level's objective is done the iris opens as a ship comes within
## `open_distance_m` of it; 0 opens it as soon as the objective is done (#1958).
##
## The blades must turn slowly (CMF-3): at most `MAX_BLADE_DEG_PER_S` at the
## fastest moment of the eased motion, so a file that would swing them faster
## is rejected. The presets listed in `fade_close_presets` do not watch the
## iris close at all: it stays open until the escape's fade is dark and is
## shut behind it.

const DEFAULT_FILE: String = "res://view/exit_iris.json"

## Peak turn rate of the blades, degrees a second. A smoothstep's fastest
## moment is 1.5 times its mean rate.
const MAX_BLADE_DEG_PER_S: float = 180.0
const EASE_PEAK: float = 1.5
## Inclusive ranges of the number keys.
const RANGES: Dictionary[String, Array] = {
	"blade_count": [5.0, 16.0],
	"blade_length_ratio": [1.05, 2.0],
	"blade_width_ratio": [0.25, 0.8],
	"blade_curve_ratio": [1.0, 3.0],
	"blade_segments": [2.0, 8.0],
	"blade_thickness_m": [0.01, 0.2],
	"blade_gap_m": [0.0, 0.05],
	"wall_clearance_m": [0.0, 0.2],
	"closed_deg": [-40.0, 40.0],
	"closed_gap_m": [0.0, 0.5],
	"open_deg": [90.0, 90.0],
	"launch_openness": [0.55, 0.95],
	"open_seconds": [1.0, 10.0],
	"close_seconds": [0.3, 3.0],
	"metallic": [0.0, 1.0],
	"roughness": [0.0, 1.0],
	"open_distance_m": [0.0, 200.0],
}
const INTEGER_KEYS: Array[String] = ["blade_count", "blade_segments"]

## Look used when the file is missing or rejected; matches the shipped file.
const FALLBACK: Dictionary = {
	"blade_count": 10,
	"blade_length_ratio": 1.7,
	"blade_width_ratio": 0.43,
	"blade_curve_ratio": 1.02,
	"blade_segments": 4,
	"blade_thickness_m": 0.02,
	"blade_gap_m": 0.006,
	"wall_clearance_m": 0.02,
	"closed_deg": 6.0,
	"closed_gap_m": 0.02,
	"open_deg": 90.0,
	"launch_openness": 0.7,
	"open_seconds": 3.0,
	"close_seconds": 0.9,
	"blade_color": Color(0.42, 0.45, 0.48),
	"metallic": 0.85,
	"roughness": 0.4,
	"fade_close_presets": [1],
	"open_distance_m": 30.0,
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
		push_warning("%s missing, using the built-in exit iris look" % path)
		return FALLBACK
	var look: Dictionary = parse(FileAccess.get_file_as_string(path))
	if look.has("error"):
		push_warning("%s rejected: %s" % [path, look["error"]])
		return FALLBACK
	return look


## Returns the look with the colour as `Color`, numbers as floats (the blade
## count and segments as ints) and the presets as ints, or a dictionary holding only
## `"error"`, which names the field.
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
	var color: Variant = data["blade_color"]
	if typeof(color) != TYPE_ARRAY or (color as Array).size() != 3:
		return _rejected("\"blade_color\" must be [red, green, blue]")
	for part: Variant in color:
		if (typeof(part) != TYPE_FLOAT and typeof(part) != TYPE_INT) or float(part) < 0.0 or float(part) > 1.0:
			return _rejected("\"blade_color\" must be three numbers within 0..1")
	look["blade_color"] = Color(float(color[0]), float(color[1]), float(color[2]))
	var presets: Variant = data["fade_close_presets"]
	if typeof(presets) != TYPE_ARRAY:
		return _rejected("\"fade_close_presets\" must be a list of preset numbers")
	var numbers: Array[int] = []
	for each: Variant in presets:
		if (typeof(each) != TYPE_FLOAT and typeof(each) != TYPE_INT) or float(each) != floorf(float(each)) \
				or float(each) < 1.0:
			return _rejected("\"fade_close_presets\" must hold whole preset numbers from 1")
		numbers.append(int(each))
	look["fade_close_presets"] = numbers
	var swing: float = float(look["open_deg"]) - float(look["closed_deg"])
	for key: String in ["open_seconds", "close_seconds"]:
		# Both swing the whole way: it opens for the escape from shut (#1958).
		var peak: float = EASE_PEAK * swing / float(look[key])
		if peak > MAX_BLADE_DEG_PER_S:
			return _rejected("\"%s\" turns the blades at %.0f degrees a second at their fastest, more than %.0f" % [
				key, peak, MAX_BLADE_DEG_PER_S])
	return look


static func _rejected(message: String) -> Dictionary:
	return {"error": message}
