class_name HazardLook
extends RefCounted

## Parses `res://view/hazard_look.json`, the one warning colour every hazard
## piece is outlined in (#2442; RUN-4, LGT-1, SKN-2, ARC-4, GFX-4):
##
##     {"outline_color": [r, g, b] each 0..1, "outline_energy": 0..16,
##      "rim_width": 0.05..0.9, "edge_width_m": 0.01..1,
##      "min_hue_degrees": 0..180, "min_saturation": 0..1}
##
## Fire, fallen rock and fallen slabs (a cave-in's or a shut blast door's) all
## glow in `outline_color` at their edges, so a shape says "danger" before its
## material is read. A round piece (a rock, a flame) glows where its surface
## turns away from the eye: where the facing (the cosine between its normal and
## the view) is under `rim_width`. A slab glows along its box edges, `edge_width_m`
## in from each one. The glow is steady and adds no light and no material.
##
## The colour is reserved: it must stay at least `min_hue_degrees` of hue from
## every pickup, component and miner colour (`component_look.json`,
## `salvage_look.json`, `miner_look.json`) saturated to `min_saturation` or more,
## below which a colour reads grey and its hue says nothing. `test_hazard_outline`
## holds that distance with the numbers from this file. A skin pack never reads
## this file (SKN-2): a hazard is outlined alike under every pack.

const DEFAULT_FILE: String = "res://view/hazard_look.json"

const COLOR_KEY: String = "outline_color"
## Inclusive ranges of the number keys.
const RANGES: Dictionary[String, Array] = {
	"outline_energy": [0.0, 16.0],
	"rim_width": [0.05, 0.9],
	"edge_width_m": [0.01, 1.0],
	"min_hue_degrees": [0.0, 180.0],
	"min_saturation": [0.0, 1.0],
}

## Look used when the file is missing or rejected; matches the shipped file.
const FALLBACK: Dictionary = {
	"outline_color": Color(1.0, 0.15, 0.7),
	"outline_energy": 3.0,
	"rim_width": 0.35,
	"edge_width_m": 0.12,
	"min_hue_degrees": 40.0,
	"min_saturation": 0.2,
}


## Returns the look, `outline_color` as a `Color` and the rest as floats, or a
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
	for key: String in FALLBACK:
		if not data.has(key):
			return {"error": "missing \"%s\"" % key}
	var look: Dictionary = {}
	var color: Variant = data[COLOR_KEY]
	if typeof(color) != TYPE_ARRAY or (color as Array).size() != 3:
		return {"error": "\"%s\" must be [r, g, b]" % COLOR_KEY}
	for channel: Variant in color:
		if (typeof(channel) != TYPE_FLOAT and typeof(channel) != TYPE_INT) \
				or float(channel) < 0.0 or float(channel) > 1.0:
			return {"error": "\"%s\" channels must be numbers from 0 to 1" % COLOR_KEY}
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


## The look in `path`, or `FALLBACK` with a warning naming the problem.
static func load_or_fallback(path: String = DEFAULT_FILE) -> Dictionary:
	var values: Dictionary = {"error": "file not found"}
	if FileAccess.file_exists(path):
		values = parse(FileAccess.get_file_as_string(path))
	if values.has("error"):
		push_warning("hazard look falls back: %s: %s" % [path, values["error"]])
		return FALLBACK
	return values


## How strongly a round piece glows in the outline colour where its surface
## faces the eye by `facing` (the cosine, 0 edge-on to 1 square on), under a
## `rim_width`: full at the silhouette, none from `rim_width` in. The shader's
## rule (`hazard_outline.gdshaderinc`); change both together.
static func rim_strength(facing: float, rim_width: float) -> float:
	return 1.0 - smoothstep(rim_width * 0.6, rim_width, absf(facing))


## How strongly a slab glows `edge_m` from its nearest box edge, under
## `edge_width_m`: full on the edge, none from `edge_width_m` in. The shader's
## rule; change both together.
static func edge_strength(edge_m: float, edge_width_m: float) -> float:
	return 1.0 - smoothstep(edge_width_m * 0.6, edge_width_m, edge_m)
