class_name CoopPodLook
extends RefCounted

## Parses `res://view/coop_pod_look.json`, the look of co-op escape pods, their
## tow line and the repair point (#2392, COOP-3, ARC-4):
##
##     {"pod_color": [r, g, b], "pod_radius_m": 0.1..2, "pod_length_m": 0.2..4,
##      "glow_energy": 0..10, "blink_hz": 0..5, "tow_color": [r, g, b],
##      "tow_width_m": 0.01..0.3, "repair_color": [r, g, b],
##      "repair_ring_thickness_m": 0.02..1, "repair_text": "...",
##      "repair_text_height_m": 0.2..3}
##
## The pod is a blue capsule, never green like a trapped miner's beacon nor
## orange like the reactor (#1208), so a lost teammate reads as neither.

const DEFAULT_FILE: String = "res://view/coop_pod_look.json"
const COLOR_KEYS: Array[String] = ["pod_color", "tow_color", "repair_color"]
## Inclusive ranges of the number keys.
const RANGES: Dictionary[String, Array] = {
	"pod_radius_m": [0.1, 2.0],
	"pod_length_m": [0.2, 4.0],
	"glow_energy": [0.0, 10.0],
	"blink_hz": [0.0, 5.0],
	"tow_width_m": [0.01, 0.3],
	"repair_ring_thickness_m": [0.02, 1.0],
	"repair_text_height_m": [0.2, 3.0],
}

## Look used when the file is missing or rejected; matches the shipped file.
const FALLBACK: Dictionary = {
	"pod_color": Color(0.35, 0.7, 1.0),
	"pod_radius_m": 0.45,
	"pod_length_m": 1.3,
	"glow_energy": 2.5,
	"blink_hz": 1.5,
	"tow_color": Color(0.35, 0.7, 1.0),
	"tow_width_m": 0.05,
	"repair_color": Color(0.85, 0.95, 1.0),
	"repair_ring_thickness_m": 0.08,
	"repair_text": "REPAIR",
	"repair_text_height_m": 0.6,
}


## The look in `path`, or `FALLBACK` when it is missing or rejected, with the
## reason pushed as a warning.
static func load_file(path: String = DEFAULT_FILE) -> Dictionary:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_warning("%s missing, using the built-in co-op pod look" % path)
		return FALLBACK
	var look: Dictionary = parse(file.get_as_text())
	if look.has("error"):
		push_warning("%s rejected: %s" % [path, look["error"]])
		return FALLBACK
	return look


## The look with colours as `Color` and numbers as floats, or a dictionary
## holding only `"error"`, which names the field.
static func parse(text: String) -> Dictionary:
	var data: Variant = JSON.parse_string(text)
	if typeof(data) != TYPE_DICTIONARY:
		return {"error": "must be one JSON object"}
	var found: Dictionary = data
	for key: Variant in found:
		if not FALLBACK.has(key):
			return {"error": "unknown key \"%s\"" % str(key)}
	for key: String in FALLBACK:
		if not found.has(key):
			return {"error": "missing key \"%s\"" % key}
	var look: Dictionary = {}
	for key: String in COLOR_KEYS:
		var color: Variant = _color(found[key])
		if color == null:
			return {"error": "\"%s\" must be [red, green, blue], each 0..1" % key}
		look[key] = color
	for key: String in RANGES:
		var value: Variant = found[key]
		var bounds: Array = RANGES[key]
		if typeof(value) not in [TYPE_INT, TYPE_FLOAT] or float(value) < float(bounds[0]) \
				or float(value) > float(bounds[1]):
			return {"error": "\"%s\" must be a number within %s..%s" % [key, bounds[0], bounds[1]]}
		look[key] = float(value)
	if typeof(found["repair_text"]) != TYPE_STRING or (found["repair_text"] as String).strip_edges() == "":
		return {"error": "\"repair_text\" must be a text that is not empty"}
	look["repair_text"] = found["repair_text"]
	return look


static func _color(value: Variant) -> Variant:
	if typeof(value) != TYPE_ARRAY or (value as Array).size() != 3:
		return null
	var parts: Array[float] = []
	for part: Variant in value:
		if typeof(part) not in [TYPE_INT, TYPE_FLOAT] or float(part) < 0.0 or float(part) > 1.0:
			return null
		parts.append(float(part))
	return Color(parts[0], parts[1], parts[2])
