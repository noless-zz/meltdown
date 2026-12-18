class_name TunnelRingRules
extends RefCounted

## Parses the optional `"tunnel_rings"` section of `level_look.json` (#2368,
## LGT-1, GFX-4, ARC-4): the glowing rings across a mine's tunnels, so a
## tunnel's shape and its run read in the dark. `TunnelRings` places them.
##
##     "tunnel_rings": {
##         "spacing_m": 2..50, "width_m": 0.02..1, "end_margin_m": 0..20,
##         "clear_m": 0..5, "up_to_width_m": 0.5..1000, "min_stretch": 1..10,
##         "energy": 0..4, "color": [r, g, b]
##     }
##
## - A box is a tunnel when its middle side is at most `up_to_width_m` (the
##   width rule of `AmbientRules`) and its longest side is at least
##   `min_stretch` times its middle one, so the way it runs is plain.
## - Rings stand `spacing_m` apart along that longest side, centred on it and
##   at least `end_margin_m` from its ends. A ring nearer than `clear_m` to an
##   opening is left out whole: a cut ring would not read as the tunnel's shape.
## - A ring is `width_m` across and glows `color` at `energy`.
##
## Without the section no ring is drawn. A bad key names its field.

const KEY: String = "tunnel_rings"
const COLOR_KEY: String = "color"
## Inclusive ranges of the number keys.
const RANGES: Dictionary[String, Array] = {
	"spacing_m": [2.0, 50.0],
	"width_m": [0.02, 1.0],
	"end_margin_m": [0.0, 20.0],
	"clear_m": [0.0, 5.0],
	"up_to_width_m": [0.5, 1000.0],
	"min_stretch": [1.0, 10.0],
	# The guide lights' cap: above it a ring starts to glare.
	"energy": [0.0, 4.0],
}


## The rules in `value` (the section's parsed JSON), the colour as a `Color`;
## or a dictionary holding only `"error"`, which names the field.
static func parse(value: Variant) -> Dictionary:
	if typeof(value) != TYPE_DICTIONARY:
		return _rejected("%s must be a JSON object" % KEY)
	var data: Dictionary = value
	for key: Variant in data:
		if typeof(key) != TYPE_STRING or not (RANGES.has(key) or key == COLOR_KEY):
			return _rejected("%s has unknown key \"%s\"" % [KEY, str(key)])
	var rules: Dictionary = {}
	for key: String in RANGES:
		var field: String = "%s.%s" % [KEY, key]
		if not data.has(key):
			return _rejected("%s is missing \"%s\"" % [KEY, key])
		var number: Variant = data[key]
		# A bool must not pass as 0 or 1.
		if typeof(number) != TYPE_FLOAT and typeof(number) != TYPE_INT:
			return _rejected("%s must be a number" % field)
		var bounds: Array = RANGES[key]
		if float(number) < float(bounds[0]) or float(number) > float(bounds[1]):
			return _rejected("%s is %s, must be within %s..%s" % [field, number, bounds[0], bounds[1]])
		rules[key] = float(number)
	var parts: Variant = data.get(COLOR_KEY)
	if typeof(parts) != TYPE_ARRAY or (parts as Array).size() != 3:
		return _rejected("%s.%s must be [red, green, blue]" % [KEY, COLOR_KEY])
	for part: Variant in parts:
		if typeof(part) != TYPE_FLOAT and typeof(part) != TYPE_INT:
			return _rejected("%s.%s must hold numbers" % [KEY, COLOR_KEY])
		if float(part) < 0.0 or float(part) > 1.0:
			return _rejected("%s.%s has %s, must be within 0..1" % [KEY, COLOR_KEY, part])
	rules[COLOR_KEY] = Color(float(parts[0]), float(parts[1]), float(parts[2]))
	return rules


static func _rejected(message: String) -> Dictionary:
	return {"error": message}
