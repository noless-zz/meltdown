class_name MapEffects
extends RefCounted

## The held map's effects (#614) as data, `res://xr/map_effects.json` (ARC-4):
## every time, strength and per-preset switch. Presentation only; nothing here
## reads or writes simulation state (ARC-3, MP-2). The open sweep (#1996), the
## draw-in of newly explored boxes (#1997) and the shimmer (#1998):
##
##     {"sweep_seconds": 0.1..3, "sweep_band": 0.05..0.5, "sweep_strength": 0..1,
##      "preset_1_strength": 0..1, "draw_in_seconds": 0..3,
##      "shimmer_depth": 0..0.1, "shimmer_hz": 0.05..2,
##      "sweep_on": {"1": bool, "2": bool, "3": bool, "4": bool, "custom": bool},
##      "draw_in_on": {...as sweep_on}, "shimmer_on": {...as sweep_on}}
##
## `sweep_seconds` is how long the band takes to cross the map, `sweep_band`
## its width as a fraction of the map's size, `sweep_strength` the brightness
## its peak adds as a fraction of the line colour on presets 2 to 4 and the
## custom mode, and `preset_1_strength` the same on preset 1, which may not be
## higher (CMF-3, CMF-8). `sweep_on` switches the sweep per preset; off leaves
## today's map. `draw_in_seconds` is how long a newly explored tunnel or room
## takes to draw in along its length (`MapDrawIn`); 0, or `draw_in_on` off for
## the preset, draws it at once as today. `shimmer_depth` is the most the
## lines' brightness dips below today's, as a fraction of it, and `shimmer_hz`
## the fastest it varies (`MapShimmer`); `shimmer_on` off for the preset, or a
## depth of 0, leaves the lines steady. A missing or rejected file turns every
## effect off, so a bad file shows today's map rather than an effect nobody checked.

const DEFAULT_FILE: String = "res://xr/map_effects.json"
## `sweep_on` keys: presets 1 to 4 by number, and the custom mode.
const CUSTOM_KEY: String = "custom"
const PRESET_KEYS: Array[String] = ["1", "2", "3", "4", CUSTOM_KEY]
const NUMBER_KEYS: Array[String] = ["sweep_seconds", "sweep_band", "sweep_strength", "preset_1_strength",
	"draw_in_seconds", "shimmer_depth", "shimmer_hz"]
const SWITCH_KEYS: Array[String] = ["sweep_on", "draw_in_on", "shimmer_on"]
## Inclusive ranges of the number keys.
const RANGES: Dictionary[String, Array] = {
	# Under a tenth of a second the band reads as a flash; over three it is
	# still crossing when the pilot needs the map (gate G3).
	"sweep_seconds": [0.1, 3.0],
	# Narrower than a twentieth is lost between the lines; wider than half
	# lights the whole map at once, a flash again.
	"sweep_band": [0.05, 0.5],
	"sweep_strength": [0.0, 1.0],
	"preset_1_strength": [0.0, 1.0],
	# 0 is today's map; over three a new tunnel is still drawing when the pilot
	# needs it (gate G3).
	"draw_in_seconds": [0.0, 3.0],
	# A slight shimmer, never a flicker (#1998): a tenth of the brightness at
	# most, and never faster than 2 Hz, far below the 3 to 30 Hz band that
	# flashing-light guidance warns about (CMF-1, CMF-8).
	"shimmer_depth": [0.0, 0.1],
	"shimmer_hz": [0.05, 2.0],
}

## Set when the file was rejected; empty otherwise.
var error: String = ""
var sweep_seconds: float = 0.6
var sweep_band: float = 0.2
var sweep_strength: float = 0.0
var preset_1_strength: float = 0.0
var draw_in_seconds: float = 0.0
var shimmer_depth: float = 0.0
var shimmer_hz: float = 0.5
## `PRESET_KEYS` -> whether the sweep plays on that preset.
var sweep_on: Dictionary = {}
## `PRESET_KEYS` -> whether new boxes draw in on that preset.
var draw_in_on: Dictionary = {}
## `PRESET_KEYS` -> whether the lines shimmer on that preset.
var shimmer_on: Dictionary = {}


## The `PRESET_KEYS` entry for comfort preset `number`: "1" to "4", and the
## custom mode (any other number) as `CUSTOM_KEY`.
static func key_for(number: int) -> String:
	return str(number) if number >= 1 and number <= 4 else CUSTOM_KEY


## The sweep's peak brightness on preset `number`: 0 when it is switched off there.
func sweep_strength_for(number: int) -> float:
	if not bool(sweep_on.get(key_for(number), false)):
		return 0.0
	return preset_1_strength if number == 1 else sweep_strength


## Seconds a new box takes to draw in on preset `number`: 0 (at once) when it is switched off there.
func draw_in_seconds_for(number: int) -> float:
	return draw_in_seconds if bool(draw_in_on.get(key_for(number), false)) else 0.0


## How far the lines' brightness may dip on preset `number`: 0 (steady) when the shimmer is off there.
func shimmer_depth_for(number: int) -> float:
	return shimmer_depth if bool(shimmer_on.get(key_for(number), false)) else 0.0


## Parses the text of an effects file. On failure `error` names the field and
## every effect is off.
static func parse(text: String) -> MapEffects:
	var json: JSON = JSON.new()
	if json.parse(text) != OK:
		return _rejected("invalid JSON at line %d: %s" % [json.get_error_line(), json.get_error_message()])
	if typeof(json.data) != TYPE_DICTIONARY:
		return _rejected("top level must be a JSON object")
	var data: Dictionary = json.data
	for key: Variant in data:
		if typeof(key) != TYPE_STRING or not (NUMBER_KEYS.has(key) or SWITCH_KEYS.has(key)):
			return _rejected("unknown key \"%s\"" % str(key))
	for key: String in NUMBER_KEYS + SWITCH_KEYS:
		if not data.has(key):
			return _rejected("missing key \"%s\"" % key)
	var effects: MapEffects = MapEffects.new()
	for key: String in NUMBER_KEYS:
		var value: Variant = data[key]
		# A bool must not pass as 0 or 1.
		if typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_INT:
			return _rejected("\"%s\" must be a number" % key)
		var bounds: Array = RANGES[key]
		if float(value) < float(bounds[0]) or float(value) > float(bounds[1]):
			return _rejected("\"%s\" is %s, must be within %s..%s" % [key, value, bounds[0], bounds[1]])
		effects.set(key, float(value))
	if effects.preset_1_strength > effects.sweep_strength:
		return _rejected("\"preset_1_strength\" %s must not be above \"sweep_strength\" %s" \
				% [effects.preset_1_strength, effects.sweep_strength])
	for key: String in SWITCH_KEYS:
		var problem: String = _read_switches(data[key], key, effects)
		if problem != "":
			return _rejected(problem)
	return effects


## Reads and parses the file at `path`; a missing file is rejected like bad
## text, with the path in `error`, and a warning is pushed.
static func load_file(path: String = DEFAULT_FILE) -> MapEffects:
	var effects: MapEffects = _rejected("file not found")
	if FileAccess.file_exists(path):
		effects = parse(FileAccess.get_file_as_string(path))
	if effects.error != "":
		effects.error = "%s: %s" % [path, effects.error]
		push_warning("MapHologram shows no effects; %s" % effects.error)
	return effects


## Fills the switches `key` (one of `SWITCH_KEYS`) from `raw`, which must switch every preset; "" or the problem.
static func _read_switches(raw: Variant, key: String, effects: MapEffects) -> String:
	if typeof(raw) != TYPE_DICTIONARY:
		return "\"%s\" must be an object of %s" % [key, ", ".join(PRESET_KEYS)]
	var switches: Dictionary = raw
	var into: Dictionary = effects.get(key)
	for preset: Variant in switches:
		if not PRESET_KEYS.has(preset):
			return "\"%s\" has unknown preset \"%s\"" % [key, str(preset)]
	for preset: String in PRESET_KEYS:
		if not switches.has(preset):
			return "\"%s\" is missing preset \"%s\"" % [key, preset]
		if typeof(switches[preset]) != TYPE_BOOL:
			return "\"%s.%s\" must be true or false" % [key, preset]
		into[preset] = switches[preset]
	return ""


static func _rejected(message: String) -> MapEffects:
	var effects: MapEffects = MapEffects.new()
	effects.error = message
	return effects
