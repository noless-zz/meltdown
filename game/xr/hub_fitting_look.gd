class_name HubFittingLook
extends RefCounted

## How the Fitting Bay's picture fills its screen (#1555, CRW-2, GFX-2, ARC-4),
## from `xr/hub_fitting.json`. Presentation only (ARC-3): nothing here reaches
## the simulation, the profile or the fitting.
##
## - `min_picture_share`: the least part of the picture side the ship drawing
##   (hull, slots and the selected slot's ring, as one rectangle) must cover
##   while the pilot picks a slot. The unit test and the `fitting_look`
##   acceptance check fail below it.
## - `side_margin_m`, `top_margin_m`, `bottom_margin_m`: the face kept clear
##   round the drawing; the top one leaves the station's title its line.
## - `max_stretch`: the ship's outline is the hub file's and is drawn to fill
##   the face; one direction is never stretched more than this many times the
##   other, so the ship stays a ship.
## - `slot_icon_m`: how large a slot's icon is drawn on the filled picture.
## - `min_icon_deg`: the least angle a slot's icon must subtend from the seat
##   with the station in use, so a part can be told by its icon.
##
## The picture fills the station template's picture side and the share is of
## that side (#1649); the selected slot's words are the template's card, whose
## sizes and number count are the template's (`HubStationTemplate`).

const DEFAULT_FILE: String = "res://xr/hub_fitting.json"
const RANGES: Dictionary[String, Array] = {
	"min_picture_share": [0.0, 1.0],
	"side_margin_m": [0.0, 0.1],
	"top_margin_m": [0.0, 0.1],
	"bottom_margin_m": [0.0, 0.1],
	"max_stretch": [1.0, 4.0],
	"slot_icon_m": [0.01, 0.1],
	"min_icon_deg": [0.0, 20.0],
}
const FALLBACK: Dictionary = {
	"min_picture_share": 0.45,
	"side_margin_m": 0.006,
	"top_margin_m": 0.046,
	"bottom_margin_m": 0.012,
	"max_stretch": 2.0,
	"slot_icon_m": 0.036,
	"min_icon_deg": 3.0,
}


## The look in `path`, or `FALLBACK` with a warning naming the key.
static func load_file(path: String = DEFAULT_FILE) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_warning("The Fitting Bay uses its built-in look; %s: file not found" % path)
		return FALLBACK
	var look: Dictionary = parse(FileAccess.get_file_as_string(path))
	if look.has("error"):
		push_warning("The Fitting Bay uses its built-in look; %s: %s" % [path, look["error"]])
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
	for key: String in FALLBACK:
		if not data.has(key):
			return {"error": "missing key \"%s\"" % key}
	var look: Dictionary = {}
	for key: String in RANGES:
		var value: Variant = data[key]
		if typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_INT:  # A bool must not pass as 0 or 1.
			return {"error": "\"%s\" must be a number" % key}
		var bounds: Array = RANGES[key]
		if float(value) < float(bounds[0]) or float(value) > float(bounds[1]):
			return {"error": "\"%s\" is %s, must be within %s..%s" % [key, value, bounds[0], bounds[1]]}
		look[key] = float(value)
	return look
