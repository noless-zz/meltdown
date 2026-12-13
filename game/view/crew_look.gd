class_name CrewLook
extends RefCounted

## Parses `res://view/crew_look.json`, the numbers of what a teammate's ship
## shows of its pilot (#2306, ARC-4): the helmet, how quickly it follows the
## head as heads arrive ten times a second, the ship's headlight and the held
## map hologram. Colours come from the ship look, so a skin changes them too.

const DEFAULT_FILE: String = "res://view/crew_look.json"

## Inclusive range of each key.
const RANGES: Dictionary[String, Array] = {
	"helmet_radius_m": [0.05, 0.3],
	"visor_glow": [0.0, 8.0],
	# Share of the way to the newest head covered each frame: 1 snaps.
	"head_blend": [0.05, 1.0],
	"headlight_ahead_m": [0.0, 3.0],
	"headlight_range_m": [5.0, 120.0],
	"headlight_angle_deg": [5.0, 80.0],
	"headlight_energy": [0.0, 16.0],
	"map_size_m": [0.05, 0.5],
	"map_ahead_m": [0.05, 1.0],
	"map_below_m": [0.0, 0.5],
	"map_glow": [0.0, 8.0],
}

## Used when the file is missing or rejected; matches the shipped file.
const FALLBACK: Dictionary = {
	"helmet_radius_m": 0.12,
	"visor_glow": 1.5,
	"head_blend": 0.35,
	"headlight_ahead_m": 1.1,
	"headlight_range_m": 40.0,
	"headlight_angle_deg": 28.0,
	"headlight_energy": 2.0,
	"map_size_m": 0.14,
	"map_ahead_m": 0.25,
	"map_below_m": 0.15,
	"map_glow": 2.0,
}


## The shipped look, or `FALLBACK` when the file is missing or rejected.
static func load_file(path: String = DEFAULT_FILE) -> Dictionary:
	var look: Dictionary = parse(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else {}
	return FALLBACK.duplicate() if look.is_empty() or look.has("error") else look


## Every key as a float, or a dictionary holding only `"error"`, which names the key.
static func parse(text: String) -> Dictionary:
	var json: JSON = JSON.new()
	if json.parse(text) != OK:
		return {"error": "invalid JSON at line %d: %s" % [json.get_error_line(), json.get_error_message()]}
	if typeof(json.data) != TYPE_DICTIONARY:
		return {"error": "top level must be a JSON object"}
	var data: Dictionary = json.data
	for key: Variant in data:
		if typeof(key) != TYPE_STRING or not RANGES.has(key):
			return {"error": "unknown key \"%s\"" % str(key)}
	var look: Dictionary = {}
	for key: String in RANGES:
		if not data.has(key):
			return {"error": "missing \"%s\"" % key}
		var value: Variant = data[key]
		if typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_INT:
			return {"error": "\"%s\" must be a number" % key}
		var bounds: Array = RANGES[key]
		if float(value) < float(bounds[0]) or float(value) > float(bounds[1]):
			return {"error": "\"%s\" must be from %s to %s" % [key, bounds[0], bounds[1]]}
		look[key] = float(value)
	return look
