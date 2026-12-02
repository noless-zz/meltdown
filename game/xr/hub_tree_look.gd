class_name HubTreeLook
extends RefCounted

## How the Workbench's tech tree fills its screen (#1556, CRW-2, GFX-2,
## ARC-4), from `xr/hub_tree.json`. The tree's own places and sizes are the hub
## file's `craft_tree` section (`HubTreeLayout`), which the stick, the aim and
## the craft rules share; this file holds only what the picture adds round
## them. Presentation only (ARC-3): nothing here reaches the simulation, the
## profile or crafting.
##
## - `min_picture_share`: the least part of the screen's face the picture
##   must paint (`HubTreePaint`: node frames and icons, edges, the selected
##   ring, cost icons, stripes and bands that stand out; not the caption's
##   words). The unit test and the `workbench_look` acceptance check fail below it.
## - `min_node_share`: the least part the nodes' own frames and icons must
##   paint, so bright bands cannot pass a tree of tiny nodes.
## - `min_band_contrast`: how far a band must stand out from the screen's
##   colour (WCAG ratio) to count as picture; a fainter band is backdrop. The
##   caption's words keep their 7:1 on their own plates, not on the bands.
## - `band_top_m`, `band_bottom_m`: the face the branch bands cover, under the
##   station's title; `band_stripe_m` the brighter stripe along each band's top.
## - `band_colors`, `stripe_colors`: each branch's band and stripe
##   (`UpgradeDef.BRANCHES`), so branches are told apart by colour as well as
##   by place.
## - `legend_names`: each branch's name, written on its band's foot so the
##   colours have a legend (#1709: blue, brown, green and red columns said
##   nothing of hull, shield, weapons or utility); `legend_font_size` its
##   letters, held to the measured limits of #1359 like the card's.
## - `min_icon_deg`: the least angle any node's icon must subtend from the
##   seat with the station in use, so an upgrade can be told by its icon. It
##   is measured on a locked node, drawn smallest; a full node is about half
##   as large again.
##
## The selected node's card and its sizes are the home base's station
## template's (`HubStationTemplate`, #1647), as on every station.

const DEFAULT_FILE: String = "res://xr/hub_tree.json"
const RANGES: Dictionary[String, Array] = {
	"min_picture_share": [0.0, 1.0],
	"min_node_share": [0.0, 1.0],
	"min_band_contrast": [1.0, 21.0],
	"band_top_m": [-0.12, 0.12],
	"band_bottom_m": [-0.12, 0.12],
	"band_stripe_m": [0.0, 0.02],
	"min_icon_deg": [0.0, 20.0],
	"legend_font_size": [16.0, 128.0],
}
const COLOR_KEYS: Array[String] = ["band_colors", "stripe_colors"]
const WHOLE_KEYS: Array[String] = ["legend_font_size"]
const TEXT_KEYS: Array[String] = []
const FALLBACK_COLOR: Color = Color(0.1, 0.1, 0.12)


## The look in `path`, or the built-in one with a warning naming the key.
static func load_file(path: String = DEFAULT_FILE) -> Dictionary:
	var look: Dictionary = parse(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) \
		else {"error": "file not found"}
	if look.has("error"):
		push_warning("The Workbench uses its built-in look; %s: %s" % [path, look["error"]])
		return fallback()
	return look


## The look this file ships, should the file be missing or refused.
static func fallback() -> Dictionary:
	var colors: Dictionary[String, Color] = {}
	for branch: String in UpgradeDef.BRANCHES:
		colors[branch] = FALLBACK_COLOR
	return {"min_picture_share": 0.6, "min_node_share": 0.06, "min_band_contrast": 1.7, "band_top_m": 0.072, "band_bottom_m": -0.108, "band_stripe_m": 0.003,
		"band_colors": colors, "stripe_colors": colors.duplicate(), "min_icon_deg": 1.8,
		"legend_names": {"weapons": "Weapons", "defence": "Defence", "engines": "Engines", "utility": "Utility"},
		"legend_font_size": 26.0}


## The look with numbers as floats and colours as `Color`, or a dictionary
## holding only `"error"`, naming the key.
static func parse(text: String) -> Dictionary:
	var json: JSON = JSON.new()
	if json.parse(text) != OK:
		return {"error": "invalid JSON at line %d: %s" % [json.get_error_line(), json.get_error_message()]}
	if typeof(json.data) != TYPE_DICTIONARY:
		return {"error": "top level must be a JSON object"}
	var data: Dictionary = json.data
	var known: Dictionary = fallback()
	for key: Variant in data:
		if typeof(key) != TYPE_STRING or not known.has(key):
			return {"error": "unknown key \"%s\"" % str(key)}
	for key: String in known:
		if not data.has(key):
			return {"error": "missing key \"%s\"" % key}
	var look: Dictionary = {}
	for key: String in TEXT_KEYS:
		if typeof(data[key]) != TYPE_STRING:
			return {"error": "\"%s\" must be a text" % key}
		look[key] = data[key]
	for key: String in RANGES:
		var value: Variant = data[key]
		if typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_INT:  # A bool must not pass as 0 or 1.
			return {"error": "\"%s\" must be a number" % key}
		var bounds: Array = RANGES[key]
		if float(value) < float(bounds[0]) or float(value) > float(bounds[1]):
			return {"error": "\"%s\" is %s, must be within %s..%s" % [key, value, bounds[0], bounds[1]]}
		if WHOLE_KEYS.has(key) and float(value) != floorf(float(value)):
			return {"error": "\"%s\" must be a whole number" % key}
		look[key] = float(value)
	if look["band_bottom_m"] >= look["band_top_m"]:
		return {"error": "\"band_bottom_m\" must be under \"band_top_m\""}
	for key: String in COLOR_KEYS:
		var colors: Variant = _colors(data[key])
		if colors is String:
			return {"error": "\"%s\" %s" % [key, colors]}
		look[key] = colors
	var names: Variant = _names(data["legend_names"])
	if names is String:
		return {"error": "\"legend_names\" %s" % names}
	look["legend_names"] = names
	return look


## A name per branch from `value`, or why it cannot be read.
static func _names(value: Variant) -> Variant:
	if typeof(value) != TYPE_DICTIONARY:
		return "must be an object of branches"
	for branch: Variant in value:
		if not UpgradeDef.BRANCHES.has(branch):
			return "names \"%s\", which is no branch" % str(branch)
	var names: Dictionary[String, String] = {}
	for branch: String in UpgradeDef.BRANCHES:
		var said: Variant = (value as Dictionary).get(branch)
		if typeof(said) != TYPE_STRING or str(said).strip_edges() == "":
			return "needs \"%s\" as a name" % branch
		names[branch] = said
	return names


## A colour per branch from `value`, or why it cannot be read.
static func _colors(value: Variant) -> Variant:
	if typeof(value) != TYPE_DICTIONARY:
		return "must be an object of branches"
	var colors: Dictionary[String, Color] = {}
	for branch: Variant in value:
		if not UpgradeDef.BRANCHES.has(branch):
			return "names \"%s\", which is no branch" % str(branch)
	for branch: String in UpgradeDef.BRANCHES:
		var rgb: Variant = (value as Dictionary).get(branch)
		if typeof(rgb) != TYPE_ARRAY or (rgb as Array).size() != 3:
			return "needs \"%s\" as three numbers" % branch
		for channel: Variant in rgb:
			if (typeof(channel) != TYPE_FLOAT and typeof(channel) != TYPE_INT) or float(channel) < 0.0 or float(channel) > 1.0:
				return "\"%s\" must be three numbers within 0..1" % branch
		colors[branch] = Color(float(rgb[0]), float(rgb[1]), float(rgb[2]))
	return colors
