class_name DebrisLook
extends RefCounted

## Parses `res://view/debris_look.json`, the look of meltdown debris (RUN-4,
## ARC-4), so colours, glow and the warning time can be retuned without code.
## Kept apart from `DebrisView` so the node stays small.
##
##     {"solid_color": [r, g, b], "solid_energy": 0..16,
##      "warn_color": [r, g, b], "warn_energy": 0..16, "warn_alpha": 0..1,
##      "warn_seconds": 0.5..10,
##      "held_color": [r, g, b], "held_energy": 0..16, "held_alpha": 0..1,
##      "slab_color": [r, g, b], "slab_energy": 0..16,
##      "slab_warn_color": [r, g, b], "slab_warn_energy": 0..16,
##      "slab_warn_alpha": 0..1,
##      "fire_color": [r, g, b], "fire_energy": 0..16, "fire_alpha": 0..1,
##      "fire_flicker": 0..0.5,
##      "rubble_rocks": 5..16, "rubble_variants": 1..8,
##      "rubble_rock_min": 0.15..0.6, "rubble_rock_max": 0.2..0.8,
##      "rubble_press": 0..0.4,
##      "slab_frame": 0.04..0.3, "slab_ribs": 0..6, "slab_stripes": 0..8,
##      "cavein_rock_m": 0.5..4,
##      "fire_cards": 3..8, "fire_rise_hz": 0..2.5, "max_draw_calls": 1..150}
##
## Energies are emission multipliers. A held entry never became solid, so it
## is drawn see-through (`held_alpha`): an opaque rock there would show a
## sealed tunnel where the route is open. Debris carries a faint glow of its own
## because the mine is dark (LGT-1) and an unlit rock in a tunnel reads as
## nothing until the ship hits it.
##
## Box entries (blast doors, cave-in slabs, #459) have their own `slab_*`
## colours: a flat grey-metal slab and a hazard-yellow warning, so a door about
## to slam reads differently from a rock about to fall. They share
## `warn_seconds` with spheres, so both warn equally early.
##
## Fire entries (#496) burn see-through in `fire_color`, so they never read as a
## wall the ship must avoid touching. The colour is a cold plasma blue, far in
## hue from the reactor's orange, so a fire is never taken for the reactor
## (#1208, held there by `test_look_hues`). Their glow swings by up to `fire_flicker`
## of `fire_energy`, slowly and from the simulation's tick (`fire_energy_at`).
##
## The shape keys (#2564) say what each hazard is built of, so a hazard reads as
## the thing it is without training (`HazardShapes`): a fallen rock is a heap of
## `rubble_rocks` rocks of `rubble_rock_min` to `rubble_rock_max` of its radius,
## in `rubble_variants` shared heaps, each rock pushed `rubble_press` of the radius
## past the sphere that stops the ship and cut back to it (#2713); a fallen slab or shut door is a panel in a
## frame `slab_frame` of its face wide, with `slab_ribs` ribs and `slab_stripes`
## diagonal warning stripes; a generated cave-in's slab is rocks about
## `cavein_rock_m` metres across filling its box (#2714, `HazardRocks`), in the
## fallen rock's colours and warning, so it never reads as a door; a burning fire is `fire_cards` flame cards over a
## glowing bed, whose brightness climbs them `fire_rise_hz` times a second. The
## colour stays `fire_color`: a warm fire would come within 60 degrees of the
## reactor's orange, which `test_look_hues` keeps out (#1208). `max_draw_calls`
## is what the most debris the generator places may draw, its share of PRF-4's 150.

const DEFAULT_FILE: String = "res://view/debris_look.json"

const COLOR_KEYS: Array[String] = ["solid_color", "warn_color", "held_color", "slab_color",
	"slab_warn_color", "fire_color"]
## Inclusive ranges of the number keys.
const RANGES: Dictionary[String, Array] = {
	"solid_energy": [0.0, 16.0],
	"warn_energy": [0.0, 16.0],
	"warn_alpha": [0.0, 1.0],
	# Under half a second the warning is gone before the player can react;
	# over ten it stops reading as "about to fall".
	"warn_seconds": [0.5, 10.0],
	"held_energy": [0.0, 16.0],
	"held_alpha": [0.0, 1.0],
	"slab_energy": [0.0, 16.0],
	"slab_warn_energy": [0.0, 16.0],
	"slab_warn_alpha": [0.0, 1.0],
	"fire_energy": [0.0, 16.0],
	"fire_alpha": [0.0, 1.0],
	# Past half the glow, the swing reads as flashing rather than burning.
	"fire_flicker": [0.0, 0.5],
	"rubble_rocks": [5.0, 16.0],
	"rubble_variants": [1.0, 8.0],
	"rubble_rock_min": [0.15, 0.6],
	"rubble_rock_max": [0.2, 0.8],
	# Past this the rocks flatten against the sphere and the heap reads as a ball.
	"rubble_press": [0.0, 0.4],
	"slab_frame": [0.04, 0.3],
	"slab_ribs": [0.0, 6.0],
	"slab_stripes": [0.0, 8.0],
	# Under half a metre the slab is gravel; past four a rock or two fills a tunnel.
	"cavein_rock_m": [0.5, 4.0],
	"fire_cards": [3.0, 8.0],
	# Under 3 Hz, the flash rate photosensitivity guidance warns about.
	"fire_rise_hz": [0.0, 2.5],
	"max_draw_calls": [1.0, 150.0],
}
## Keys that count pieces, so must be whole numbers.
const WHOLE_KEYS: Array[String] = ["rubble_rocks", "rubble_variants", "slab_ribs", "slab_stripes",
	"fire_cards", "max_draw_calls"]
## The keys `HazardShapes` builds the meshes from.
const SHAPE_KEYS: Array[String] = ["rubble_rocks", "rubble_variants", "rubble_rock_min", "rubble_rock_max",
	"rubble_press", "slab_frame", "slab_ribs", "slab_stripes", "cavein_rock_m", "fire_cards"]
## The flicker's two waves, in cycles per second. Both stay under 3 Hz, the
## flash rate photosensitivity guidance warns about, and they never line up, so
## the glow wavers instead of pulsing.
const FLICKER_HZ: Array[float] = [0.9, 2.3]
## Simulation ticks per second; the view's own copy of the core's 60 Hz tick.
const TICKS_PER_SECOND: float = 60.0

## Look used when the file is missing or rejected; matches the shipped file.
const FALLBACK: Dictionary = {
	"solid_color": Color(0.32, 0.27, 0.22),
	"solid_energy": 0.15,
	"warn_color": Color(1.0, 0.45, 0.1),
	"warn_energy": 1.5,
	"warn_alpha": 0.35,
	"warn_seconds": 3.0,
	"held_color": Color(0.55, 0.5, 0.42),
	"held_energy": 0.3,
	"held_alpha": 0.3,
	"slab_color": Color(0.36, 0.36, 0.38),
	"slab_energy": 0.15,
	"slab_warn_color": Color(1.0, 0.8, 0.1),
	"slab_warn_energy": 1.5,
	"slab_warn_alpha": 0.3,
	"fire_color": Color(0.3, 0.55, 1.0),
	"fire_energy": 2.0,
	"fire_alpha": 0.4,
	"fire_flicker": 0.2,
	"rubble_rocks": 15.0,
	"rubble_variants": 4.0,
	"rubble_rock_min": 0.3,
	"rubble_rock_max": 0.55,
	"rubble_press": 0.2,
	"slab_frame": 0.1,
	"slab_ribs": 3.0,
	"slab_stripes": 5.0,
	"cavein_rock_m": 1.6,
	"fire_cards": 4.0,
	"fire_rise_hz": 1.1,
	"max_draw_calls": 32.0,
}


## Returns the look with colours as `Color` and numbers as floats, or a
## dictionary holding only `"error"`, which names the key.
static func parse(text: String) -> Dictionary:
	var json: JSON = JSON.new()
	if json.parse(text) != OK:
		return _rejected("invalid JSON at line %d: %s" % [json.get_error_line(), json.get_error_message()])
	if typeof(json.data) != TYPE_DICTIONARY:
		return _rejected("top level must be a JSON object")
	var data: Dictionary = json.data
	for key: Variant in data:
		if typeof(key) != TYPE_STRING or not FALLBACK.has(key):
			return _rejected("unknown key \"%s\"" % str(key))
	for key: String in FALLBACK:
		if not data.has(key):
			return _rejected("missing key \"%s\"" % key)
	var look: Dictionary = {}
	for key: String in COLOR_KEYS:
		var parts: Variant = data[key]
		if typeof(parts) != TYPE_ARRAY or (parts as Array).size() != 3:
			return _rejected("\"%s\" must be [red, green, blue]" % key)
		for part: Variant in parts:
			if typeof(part) != TYPE_FLOAT and typeof(part) != TYPE_INT:
				return _rejected("\"%s\" must hold numbers" % key)
			if float(part) < 0.0 or float(part) > 1.0:
				return _rejected("\"%s\" has %s, must be within 0..1" % [key, part])
		look[key] = Color(float(parts[0]), float(parts[1]), float(parts[2]))
	for key: String in RANGES:
		var value: Variant = data[key]
		# A bool must not pass as 0 or 1.
		if typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_INT:
			return _rejected("\"%s\" must be a number" % key)
		var bounds: Array = RANGES[key]
		if float(value) < float(bounds[0]) or float(value) > float(bounds[1]):
			return _rejected("\"%s\" is %s, must be within %s..%s" % [key, value, bounds[0], bounds[1]])
		if WHOLE_KEYS.has(key) and float(value) != floorf(float(value)):
			return _rejected("\"%s\" is %s, must be a whole number" % [key, value])
		look[key] = float(value)
	if float(look["rubble_rock_max"]) < float(look["rubble_rock_min"]):
		return _rejected("\"rubble_rock_max\" is under \"rubble_rock_min\"")
	return look


## The shape keys of `look` alone, to tell whether the meshes must be rebuilt.
static func shape_of(look: Dictionary) -> Dictionary:
	var shape: Dictionary = {}
	for key: String in SHAPE_KEYS:
		shape[key] = look[key]
	return shape


## The fire's glow at simulation tick `tick`: `fire_energy` swung by at most
## `fire_flicker` of itself. Only the tick moves it, never wall-clock time, so a
## paused session, which keeps its tick, keeps the same glow (CMF-8).
static func fire_energy_at(look: Dictionary, tick: int) -> float:
	var seconds: float = float(tick) / TICKS_PER_SECOND
	var swing: float = 0.6 * sin(TAU * FLICKER_HZ[0] * seconds) \
		+ 0.4 * sin(TAU * FLICKER_HZ[1] * seconds + 1.0)
	return float(look["fire_energy"]) * (1.0 + float(look["fire_flicker"]) * swing)


## The lowest glow `fire_energy_at` reaches: `fire_energy` less all of its
## `fire_flicker`. A skin pack's pattern never takes the fire below it (#1988).
static func fire_energy_floor(look: Dictionary) -> float:
	return float(look["fire_energy"]) * (1.0 - float(look["fire_flicker"]))


## How far the brightness has climbed the flame cards at simulation tick
## `tick`, 0 to 1 and round again: from the tick, never the clock (CMF-8).
static func fire_rise_at(look: Dictionary, tick: int) -> float:
	return fposmod(float(tick) / TICKS_PER_SECOND * float(look["fire_rise_hz"]), 1.0)


static func _rejected(message: String) -> Dictionary:
	return {"error": message}
