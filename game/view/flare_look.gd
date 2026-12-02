class_name FlareLook
extends RefCounted

## Parses `res://view/flare_look.json`, how a burning flare looks (#1603,
## CMB-5, LGT-1, ARC-4), so its light can be retuned without code:
##
##     {"color": [r, g, b] each 0..1, "energy": 0..16, "range_m": 1..40,
##      "glow_radius_m": 0.02..1, "fade_out_seconds": 0..60}
##
## The light dims over the last `fade_out_seconds` of the flare's burn, so a
## flare going out never pops dark.

const DEFAULT_FILE: String = "res://view/flare_look.json"

## Inclusive ranges of the number keys.
const RANGES: Dictionary[String, Array] = {
	"energy": [0.0, 16.0],
	"range_m": [1.0, 40.0],
	"glow_radius_m": [0.02, 1.0],
	"fade_out_seconds": [0.0, 60.0],
}
const COLOR_KEY: String = "color"

## Look used when the file is missing or rejected; matches the shipped file.
const FALLBACK: Dictionary = {
	"color": Color(1.0, 0.86, 0.6),
	"energy": 2.5,
	"range_m": 14.0,
	"glow_radius_m": 0.12,
	"fade_out_seconds": 4.0,
}


## Returns the look, `color` as a `Color` and the rest as floats, or a
## dictionary holding only `"error"`, which names the field.
static func parse(text: String) -> Dictionary:
	var json: JSON = JSON.new()
	if json.parse(text) != OK:
		return {"error": "invalid JSON at line %d: %s" % [json.get_error_line(), json.get_error_message()]}
	if typeof(json.data) != TYPE_DICTIONARY:
		return {"error": "top level must be a JSON object"}
	var data: Dictionary = json.data
	for key: Variant in data:
		if typeof(key) != TYPE_STRING or not FALLBACK.has(key):
			return {"error": "unknown key \"%s\"" % str(key)}
	var look: Dictionary = {}
	for key: String in FALLBACK:
		if not data.has(key):
			return {"error": "missing \"%s\"" % key}
	var color: Variant = data[COLOR_KEY]
	if typeof(color) != TYPE_ARRAY or (color as Array).size() != 3:
		return {"error": "\"color\" must be [r, g, b]"}
	for channel: Variant in color:
		if (typeof(channel) != TYPE_FLOAT and typeof(channel) != TYPE_INT) \
				or float(channel) < 0.0 or float(channel) > 1.0:
			return {"error": "\"color\" channels must be numbers from 0 to 1"}
	look[COLOR_KEY] = Color(float(color[0]), float(color[1]), float(color[2]))
	for key: String in RANGES:
		var value: Variant = data[key]
		if typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_INT:
			return {"error": "\"%s\" must be a number" % key}
		var bounds: Array = RANGES[key]
		if float(value) < float(bounds[0]) or float(value) > float(bounds[1]):
			return {"error": "\"%s\" must be from %s to %s" % [key, bounds[0], bounds[1]]}
		look[key] = float(value)
	return look


## The energy a flare with `seconds_left` of burn asks for under `look`: full,
## then down to 0 over the last `fade_out_seconds`.
static func energy_at(look: Dictionary, seconds_left: float) -> float:
	var fade: float = float(look["fade_out_seconds"])
	var level: float = 1.0 if fade <= 0.0 else clampf(seconds_left / fade, 0.0, 1.0)
	return float(look["energy"]) * level
