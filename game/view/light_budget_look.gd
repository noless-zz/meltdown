class_name LightBudgetLook
extends RefCounted

## Parses `res://view/light_budget.json`, the numbers of the dynamic light
## budget (#1592, GFX-4, ARC-4), so the limit and the fade can be retuned
## without code. Kept apart from `LightBudget` so the node stays small.
##
##     {"max_in_view": 1..32, "reserved_slots": 0..max_in_view - 1,
##      "fade_seconds": 0.05..2}
##
## `reserved_slots` are the lights the budget never handles but always keeps:
## the headlight (view) and the cockpit lamp (`xr/`, which view code may not
## edit). The budget lights at most `max_in_view - reserved_slots` of its own.

const DEFAULT_FILE: String = "res://view/light_budget.json"

## Inclusive ranges of the keys.
const RANGES: Dictionary[String, Array] = {
	"max_in_view": [1.0, 32.0],
	"reserved_slots": [0.0, 31.0],
	# Under 0.05 s a fade is a pop at 90 Hz; over 2 s a lamp lags far behind.
	"fade_seconds": [0.05, 2.0],
}
const WHOLE_KEYS: Array[String] = ["max_in_view", "reserved_slots"]

## Look used when the file is missing or rejected; matches the shipped file.
const FALLBACK: Dictionary = {
	"max_in_view": 8,
	"reserved_slots": 2,
	"fade_seconds": 0.25,
}


## Returns the look with whole numbers as int and the fade as float, or a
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
		var value: Variant = data[key]
		if typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_INT:
			return {"error": "\"%s\" must be a number" % key}
		var number: float = float(value)
		var bounds: Array = RANGES[key]
		if number < float(bounds[0]) or number > float(bounds[1]):
			return {"error": "\"%s\" must be from %s to %s" % [key, bounds[0], bounds[1]]}
		if WHOLE_KEYS.has(key):
			if number != floorf(number):
				return {"error": "\"%s\" must be a whole number" % key}
			look[key] = int(number)
		else:
			look[key] = number
	if int(look["reserved_slots"]) >= int(look["max_in_view"]):
		return {"error": "\"reserved_slots\" must be under \"max_in_view\""}
	return look
