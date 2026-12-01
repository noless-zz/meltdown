class_name HubLogLook
extends RefCounted

## How the Logbook's gauges fill their screen (#1558, part of playtest #1539,
## CRW-2, ARC-4), from `xr/hub_log.json`. Presentation only (ARC-3): nothing
## here reaches the simulation or the profile.
##
## - `min_picture_share`: the least part of the station template's picture
##   side the gauges' plates must cover. The unit test and the `logbook_look`
##   check fail below it.
## - `side_margin_m`, `top_margin_m`, `bottom_margin_m`: the picture side
##   kept clear round the gauges; the top one leaves the title its line.
## - `columns`: gauges to a line; a short last line's gauges share its width.
## - `gap_m`: the room between two gauges and inside a gauge's edge.
## - `icon_share`: the counter's icon as a part of a plate's height.
## - `figure_font_size`, `caption_font_size`: the number and the short
##   caption, in the screen's `pixel_size`; neither may be taller than the
##   icon it describes.
## - `bar_height_m`: a part-of-a-whole's bar beside its number.
## - `min_icon_deg`: the least angle a counter's icon must subtend from the
##   seat with the station in use.

const DEFAULT_FILE: String = "res://xr/hub_log.json"
const RANGES: Dictionary[String, Array] = {
	"min_picture_share": [0.0, 1.0],
	"side_margin_m": [0.0, 0.1],
	"top_margin_m": [0.0, 0.1],
	"bottom_margin_m": [0.0, 0.1],
	"columns": [1.0, 6.0],
	"gap_m": [0.0, 0.02],
	"icon_share": [0.2, 1.0],
	"figure_font_size": [16.0, 128.0],
	"caption_font_size": [16.0, 128.0],
	"bar_height_m": [0.001, 0.03],
	"min_icon_deg": [0.0, 20.0],
}
const WHOLE_KEYS: Array[String] = ["columns", "figure_font_size", "caption_font_size"]
const FALLBACK: Dictionary = {
	"min_picture_share": 0.6,
	"side_margin_m": 0.004,
	"top_margin_m": 0.046,
	"bottom_margin_m": 0.008,
	"columns": 2.0,
	"gap_m": 0.003,
	"icon_share": 0.85,
	"figure_font_size": 28.0,
	"caption_font_size": 28.0,
	"bar_height_m": 0.006,
	"min_icon_deg": 2.5,
}


## The look in `path`, or `FALLBACK` with a warning naming the key.
static func load_file(path: String = DEFAULT_FILE) -> Dictionary:
	var look: Dictionary = parse(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) \
		else {"error": "file not found"}
	if look.has("error"):
		push_warning("The Logbook uses its built-in look; %s: %s" % [path, look["error"]])
		return FALLBACK
	return look


## The look with numbers as floats, or a dictionary holding only `"error"`,
## naming the key.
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
	for key: String in RANGES:
		if not data.has(key):
			return {"error": "missing key \"%s\"" % key}
		var value: Variant = data[key]
		if typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_INT:  # A bool must not pass as 0 or 1.
			return {"error": "\"%s\" must be a number" % key}
		var bounds: Array = RANGES[key]
		if float(value) < float(bounds[0]) or float(value) > float(bounds[1]):
			return {"error": "\"%s\" is %s, must be within %s..%s" % [key, value, bounds[0], bounds[1]]}
		if WHOLE_KEYS.has(key) and float(value) != floorf(float(value)):
			return {"error": "\"%s\" must be a whole number" % key}
		look[key] = float(value)
	return look
