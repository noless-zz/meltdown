class_name SkinWarningColour
extends RefCounted

## The pack check that keeps the hazard warning colour reserved (#2452; SKN-2,
## SKN-3, RUN-4). Hazards are outlined in one colour (`HazardLook`, #2442) that
## no pickup, component or robot wears, so the outline alone says "danger". A
## pack could still take that away in two ways, and both refuse it:
##
## - an image painting a pickup, component heap or robot in the warning colour,
##   so a pickup reads as a hazard and a hazard no longer stands out;
## - an image painting fallen debris or a fire in it, or values reaching the
##   hazards' outline, so the outline is lost against the hazard itself.
##
## The rule is `res://data/skins/warning_check.json`:
##
##     {"targets": [<slot list targets checked>], "textures": [<texture kinds>],
##      "max_share": 0..1, "min_value": 0..1, "sample_px": int}
##
## A pixel is "in the warning colour" when its hue is within the hazard look's
## `min_hue_degrees` of the outline colour's hue, its saturation is at least
## `min_saturation` and its brightness (HSV value) at least `min_value`: the
## same band `test_hazard_outline` keeps the game's own colours out of, so a
## pack is held to what the game holds itself to. An image is refused when
## more than `max_share` of its pixels are, so a fleck of red-violet in a busy
## picture passes and a pink-tinted one does not. Normal and roughness maps
## carry no colour and are not looked at. Pixels are sampled on a grid about
## `sample_px` across, so a 1024-pixel image costs no more than a 64-pixel one;
## `tools/skin_warning.py` samples the same grid, so the PC workbench and the
## headset agree.

const DEFAULT_FILE: String = "res://data/skins/warning_check.json"
const KEYS: Array[String] = ["targets", "textures", "max_share", "min_value", "sample_px"]

## Used when the file is missing or rejected; matches the shipped file.
const FALLBACK: Dictionary = {
	"targets": ["pickups", "robots", "hazards"],
	"textures": ["albedo", "emission"],
	"max_share": 0.05,
	"min_value": 0.2,
	"sample_px": 64,
}

## The target whose images and values must leave the outline visible.
const HAZARDS_TARGET: String = "hazards"


## The rule in `text`, or a dictionary holding only `"error"` naming the field.
static func parse(text: String) -> Dictionary:
	var json: JSON = JSON.new()
	if json.parse(text) != OK:
		return {"error": "invalid JSON at line %d: %s" % [json.get_error_line(), json.get_error_message()]}
	if typeof(json.data) != TYPE_DICTIONARY:
		return {"error": "top level must be a JSON object"}
	var data: Dictionary = json.data
	for key: Variant in data:
		if not KEYS.has(key):
			return {"error": "unknown key \"%s\"" % str(key)}
	var rule: Dictionary = {}
	for key: String in ["targets", "textures"]:
		var list: Variant = data.get(key)
		if typeof(list) != TYPE_ARRAY or (list as Array).is_empty() \
				or not (list as Array).all(func(item: Variant) -> bool: return typeof(item) == TYPE_STRING):
			return {"error": "\"%s\" must be a non-empty list of names" % key}
		var names: Array[String] = []
		names.assign(list)
		rule[key] = names
	for key: String in ["max_share", "min_value"]:
		var value: Variant = data.get(key)
		if typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_INT or float(value) < 0.0 or float(value) > 1.0:
			return {"error": "\"%s\" must be a number from 0 to 1" % key}
		rule[key] = float(value)
	var px: Variant = data.get("sample_px")
	if typeof(px) != TYPE_FLOAT and typeof(px) != TYPE_INT or int(px) < 1:
		return {"error": "\"sample_px\" must be a positive whole number"}
	rule["sample_px"] = int(px)
	return rule


## The shipped rule joined with the hazard look's colour and band
## (`outline_color`, `min_hue_degrees`, `min_saturation`).
static func load_rule(path: String = DEFAULT_FILE, look: Dictionary = {}) -> Dictionary:
	var rule: Dictionary = {"error": "file not found"}
	if FileAccess.file_exists(path):
		rule = parse(FileAccess.get_file_as_string(path))
	if rule.has("error"):
		push_warning("skin warning check falls back: %s: %s" % [path, rule["error"]])
		rule = FALLBACK.duplicate(true)
	var hazard: Dictionary = look if not look.is_empty() else HazardLook.load_or_fallback()
	for key: String in [HazardLook.COLOR_KEY, "min_hue_degrees", "min_saturation"]:
		rule[key] = hazard[key]
	return rule


## Whether `color` reads as the warning colour under `rule`.
static func in_band(color: Color, rule: Dictionary) -> bool:
	if color.s < float(rule["min_saturation"]) or color.v < float(rule["min_value"]):
		return false
	var reserved: Color = rule[HazardLook.COLOR_KEY]
	var apart: float = absf(color.h - reserved.h) * 360.0
	return minf(apart, 360.0 - apart) < float(rule["min_hue_degrees"])


## The share, 0 to 1, of `image`'s sampled opaque pixels in the warning colour.
static func share(image: Image, rule: Dictionary) -> float:
	var step: int = maxi(1, image.get_width() / int(rule["sample_px"]))
	var seen: int = 0
	var hits: int = 0
	for y: int in range(0, image.get_height(), step):
		for x: int in range(0, image.get_width(), step):
			var pixel: Color = image.get_pixel(x, y)
			if pixel.a < 0.5:
				continue
			seen += 1
			hits += 1 if in_band(pixel, rule) else 0
	return 0.0 if seen == 0 else float(hits) / float(seen)


## "" when no checked image of `images` ({slot: Image}) wears the warning
## colour over the rule's share, else the reason naming the first such slot.
static func image_problem(images: Dictionary, rule: Dictionary) -> String:
	var slots: Array = images.keys()
	slots.sort()
	for slot: String in slots:
		var parts: PackedStringArray = slot.split(".")
		if not (rule["targets"] as Array).has(parts[0]) or not (rule["textures"] as Array).has(parts[parts.size() - 1]):
			continue
		var found: float = share(images[slot] as Image, rule)
		if found > float(rule["max_share"]):
			var why: String = "it would hide the hazards' outline" if parts[0] == HAZARDS_TARGET \
					else "it would read as a hazard"
			return "slot \"%s\" is %.0f%% in the reserved hazard warning colour (most %.0f%%): %s (SKN-2)" \
					% [slot, found * 100.0, float(rule["max_share"]) * 100.0, why]
	return ""


## "" unless `given`, a pack's values for `target`, reaches the hazards'
## outline (a key of the hazard look), else the reason.
static func values_problem(target: String, given: Variant) -> String:
	if target != HAZARDS_TARGET or typeof(given) != TYPE_DICTIONARY:
		return ""
	for key: Variant in given:
		if HazardLook.FALLBACK.has(key):
			return "values for \"%s\" may not set \"%s\": the outline in the reserved warning colour is the game's own (SKN-2)" \
					% [target, str(key)]
	return ""
