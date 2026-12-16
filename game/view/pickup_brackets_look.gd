class_name PickupBracketsLook
extends RefCounted

## Parses the `pickups` object of `res://view/robot_brackets.json`, the look of
## the brackets on pickups worth flying to (#2448, SLV-1, CRF-1, ARC-4). It
## sits in the robots' bracket file because the two are one marker language:
## the pickups' brackets share its `corner_share` and `line_share` and differ
## only by shape (`PickupBrackets`) and colour.
##
##     "pickups": {"capacity": 1..256, "margin": 1..6, "min_degrees": 0.2..20,
##                 "fade_start_m": 1..500, "fade_end_m": 2..1000, "alpha": 0.05..1}
##
## A bracket's colour is its pickup's own look row (the part's
## `emission_color` in `salvage_look.json`, the kind's colour in
## `component_look.json`), with `alpha` as its alpha before the fade. The other
## keys mean what they mean for the robots' brackets.

const KEY: String = "pickups"

const RANGES: Dictionary[String, Array] = {
	"capacity": [1.0, 256.0],
	"margin": [1.0, 6.0],
	"min_degrees": [0.2, 20.0],
	"fade_start_m": [1.0, 500.0],
	"fade_end_m": [2.0, 1000.0],
	"alpha": [0.05, 1.0],
}

## Matches the shipped file. Pickups are smaller and matter nearer than robots,
## so they fade out sooner.
const FALLBACK: Dictionary = {
	"capacity": 32.0,
	"margin": 1.6,
	"min_degrees": 1.2,
	"fade_start_m": 20.0,
	"fade_end_m": 60.0,
	"alpha": 0.85,
}


## The section `value` with every number a float, or a dictionary holding only
## `"error"`, which names the key under `pickups`.
static func parse_section(value: Variant) -> Dictionary:
	if typeof(value) != TYPE_DICTIONARY:
		return {"error": "\"%s\" must be an object" % KEY}
	var data: Dictionary = value
	for key: Variant in data:
		if typeof(key) != TYPE_STRING or not RANGES.has(key):
			return {"error": "unknown key \"%s.%s\"" % [KEY, str(key)]}
	var look: Dictionary = {}
	for key: String in RANGES:
		if not data.has(key):
			return {"error": "missing key \"%s.%s\"" % [KEY, key]}
		var number: Variant = data[key]
		# A bool must not pass as 0 or 1.
		if typeof(number) != TYPE_FLOAT and typeof(number) != TYPE_INT:
			return {"error": "\"%s.%s\" must be a number" % [KEY, key]}
		var bounds: Array = RANGES[key]
		if float(number) < float(bounds[0]) or float(number) > float(bounds[1]):
			return {"error": "\"%s.%s\" is %s, must be within %s..%s" % [KEY, key, number, bounds[0], bounds[1]]}
		look[key] = float(number)
	if float(look["fade_end_m"]) <= float(look["fade_start_m"]):
		return {"error": "\"%s.fade_end_m\" must be more than \"%s.fade_start_m\"" % [KEY, KEY]}
	return look
