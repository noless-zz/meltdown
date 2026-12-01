class_name HubCrewLook
extends RefCounted

## How the Crew Quarters' figures fill their screen (#1557, part of playtest
## #1539, CRW-2, ARC-4), from `xr/hub_crew.json`. Presentation only (ARC-3):
## nothing here reaches the simulation, the profile or the crew.
##
## - `min_picture_share`: the least part of the station template's picture
##   side the figures (each figure's plate or an empty place's outline, as
##   drawn) must cover. The unit test and the `crew_look` check fail below it.
## - `side_margin_m`, `top_margin_m`, `bottom_margin_m`: the picture side
##   kept clear round the figures; the top one leaves the title its line.
## - `columns`: figures to a line; the lines share the height left.
## - `gap_m`: the room between two figures and inside a figure's edge.
## - `role_icon_share`: the role icon's height as a part of a figure's height.
## - `figure_icon_m`: the benefit's attribute icon.
## - `caption_font_size`: the count and the benefit number, in the screen's
##   `pixel_size`; no caption may be taller than the icon it describes.
## - `min_icon_deg`: the least angle a role icon must subtend from the seat
##   with the station in use.

const DEFAULT_FILE: String = "res://xr/hub_crew.json"
const RANGES: Dictionary[String, Array] = {
	"min_picture_share": [0.0, 1.0],
	"side_margin_m": [0.0, 0.1],
	"top_margin_m": [0.0, 0.1],
	"bottom_margin_m": [0.0, 0.1],
	"columns": [1.0, 6.0],
	"gap_m": [0.0, 0.02],
	"role_icon_share": [0.2, 0.8],
	"figure_icon_m": [0.01, 0.1],
	"caption_font_size": [16.0, 128.0],
	"min_icon_deg": [0.0, 20.0],
}
const WHOLE_KEYS: Array[String] = ["columns", "caption_font_size"]
const FALLBACK: Dictionary = {
	"min_picture_share": 0.6,
	"side_margin_m": 0.006,
	"top_margin_m": 0.046,
	"bottom_margin_m": 0.012,
	"columns": 2.0,
	"gap_m": 0.004,
	"role_icon_share": 0.55,
	"figure_icon_m": 0.024,
	"caption_font_size": 32.0,
	"min_icon_deg": 3.0,
}


## The look in `path`, or `FALLBACK` with a warning naming the key.
static func load_file(path: String = DEFAULT_FILE) -> Dictionary:
	var look: Dictionary = parse(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) \
		else {"error": "file not found"}
	if look.has("error"):
		push_warning("The Crew Quarters use their built-in look; %s: %s" % [path, look["error"]])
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
