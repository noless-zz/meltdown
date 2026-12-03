class_name Headlight
extends SpotLight3D

## The ship's headlight (CMB-5, GFX-4, #609): a spot light fixed to the ship,
## shining along the nose (the light's own -Z), and the one light in the game
## that casts shadows. Whether it is on is the ship's `headlight_on`, which the
## pilot switches (#1602); the light only shows it (`show_switch`).
##
## The look lives in `res://view/headlight_look.json` (ARC-4):
##
##     {"color": [r, g, b], "energy": 0..16, "range_m": 5..100,
##      "angle_deg": 10..80, "attenuation": 0..2,
##      "offset_m": [right, up, back],
##      "follow_max_deg": 0..90, "follow_rate_deg_per_s": 1..360}
##
## `offset_m` is where the lamp sits from the ship's centre, in the ship's own
## axes. A lamp exactly at the eye throws every shadow straight behind what
## casts it, where the eye cannot see it; a little below and ahead, shadows
## show and give the shapes depth. Each part stays within half a metre, inside
## the ship's 1 m radius, so the lamp is never outside a wall the ship touches.
##
## Where the comfort preset asks for it (preset 1, #1778, part 2 of #1717), the
## beam tilts from the nose towards the ship's direction of travel while it
## rises or sinks: a nose held within 60 degrees cannot point along a vertical
## shaft, and the pilot should see what he flies into. The tilt is about the
## ship's right axis only, never beyond `follow_max_deg`, and turns at
## `follow_rate_deg_per_s`, so it eases back to the nose when the climb stops.
## Whoever owns the preset sets `follow_travel` and `travel`; the light
## cannot see comfort settings itself (view never depends on xr).
##
## The view only reads the ship's pose through where its node is placed; it
## never writes simulation state (MP-2).

const NODE_NAME: String = "Headlight"
const DEFAULT_FILE: String = "res://view/headlight_look.json"

const KEYS: Array[String] = ["color", "energy", "range_m", "angle_deg", "attenuation", "offset_m",
	"follow_max_deg", "follow_rate_deg_per_s"]
## Inclusive ranges of the number keys.
const RANGES: Dictionary[String, Array] = {
	"energy": [0.0, 16.0],
	"range_m": [5.0, 100.0],
	# Narrower than 10 degrees is a laser; wider than 80 lights the cockpit glass.
	"angle_deg": [10.0, 80.0],
	"attenuation": [0.0, 2.0],
	# 90 points the beam straight along the ship's up or down.
	"follow_max_deg": [0.0, 90.0],
	"follow_rate_deg_per_s": [1.0, 360.0],
}
## Vertical speed, metres per second, below which the beam rests on the nose:
## drifting is not climbing, and a beam that wandered with every nudge of the
## stick would read as a fault.
const FOLLOW_MIN_SPEED_M_S: float = 0.5
const OFFSET_LIMIT_M: float = 0.5

## Look used when the file is missing or rejected; matches the shipped file.
const FALLBACK: Dictionary = {
	"color": Color(1.0, 0.95, 0.85),
	"energy": 6.0,
	"range_m": 45.0,
	"angle_deg": 32.0,
	"attenuation": 0.8,
	"offset_m": Vector3(0.0, -0.25, -0.3),
	"follow_max_deg": 60.0,
	"follow_rate_deg_per_s": 90.0,
}

## Set when the last look file was rejected; empty otherwise.
var look_error: String = ""
## True while the beam may follow the direction of travel; off, it eases back
## to the nose.
var follow_travel: bool = false
## The ship's velocity in its own axes (x right, y up, -z ahead), m/s.
var travel: Vector3 = Vector3.ZERO
## Present tilt above (+) or below (-) the nose, degrees.
var tilt_deg: float = 0.0
## Highest and lowest tilt reached since built, degrees; read by the
## `steep_headlight` acceptance check.
var tilt_seen: Vector2 = Vector2.ZERO
## The ship's switch as last shown; the light is visible only while it is true.
var switched_on: bool = true
## How many times the shown switch changed since built; read by the
## `headlight_switch` acceptance check.
var switch_changes: int = 0

var _look: Dictionary = FALLBACK


func _init() -> void:
	name = NODE_NAME
	load_look()


## Parses the text of a look file. Returns the look with the colour as
## `Color`, the offset as `Vector3` and numbers as floats, or a dictionary
## holding only `"error"`, which names the field.
static func parse_look(text: String) -> Dictionary:
	var json: JSON = JSON.new()
	if json.parse(text) != OK:
		return _rejected("invalid JSON at line %d: %s" % [json.get_error_line(), json.get_error_message()])
	if typeof(json.data) != TYPE_DICTIONARY:
		return _rejected("top level must be a JSON object")
	var data: Dictionary = json.data
	for key: Variant in data:
		if typeof(key) != TYPE_STRING or not KEYS.has(key):
			return _rejected("unknown key \"%s\"" % str(key))
	for key: String in KEYS:
		if not data.has(key):
			return _rejected("missing key \"%s\"" % key)
	var look: Dictionary = {}
	var color: Variant = _triple(data, "color", 0.0, 1.0)
	if color is String:
		return _rejected(color)
	look["color"] = Color((color as Vector3).x, (color as Vector3).y, (color as Vector3).z)
	var offset: Variant = _triple(data, "offset_m", -OFFSET_LIMIT_M, OFFSET_LIMIT_M)
	if offset is String:
		return _rejected(offset)
	look["offset_m"] = offset
	for key: String in RANGES:
		var value: Variant = data[key]
		# A bool must not pass as 0 or 1.
		if typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_INT:
			return _rejected("\"%s\" must be a number" % key)
		var bounds: Array = RANGES[key]
		if float(value) < float(bounds[0]) or float(value) > float(bounds[1]):
			return _rejected("\"%s\" is %s, must be within %s..%s" % [key, value, bounds[0], bounds[1]])
		look[key] = float(value)
	return look


## Applies the look file at `path` to this light. A missing or rejected file
## leaves the fallback look, sets `look_error` and pushes a warning naming the
## field. Returns `look_error`.
func load_look(path: String = DEFAULT_FILE) -> String:
	var values: Dictionary = {}
	if FileAccess.file_exists(path):
		values = parse_look(FileAccess.get_file_as_string(path))
	else:
		values = _rejected("file not found")
	_look = FALLBACK
	look_error = ""
	if values.has("error"):
		look_error = "%s: %s" % [path, values["error"]]
		push_warning("Headlight uses the fallback look; %s" % look_error)
	else:
		_look = values
	_apply()
	return look_error


## The look in use.
func look() -> Dictionary:
	return _look


## Shows the ship's headlight switch, `on` being its `ShipState.headlight_on`.
## Reads only: the switch itself belongs to the simulation (MP-2).
func show_switch(on: bool) -> void:
	if on != switched_on:
		switch_changes += 1
	switched_on = on
	visible = on


## Puts the lamp on the ship whose centre and axes, in the parent's space,
## are `ship_frame`: at the look's offset, shining along the ship's nose
## tilted by `tilt_deg` about the ship's right axis.
func place(ship_frame: Transform3D) -> void:
	var tilt: Basis = Basis(Vector3.RIGHT, deg_to_rad(tilt_deg))
	transform = ship_frame * Transform3D(tilt, _look["offset_m"])


## Turns the tilt towards where it should be for `travel`, by at most the
## look's rate over `delta` seconds.
func ease_tilt(delta: float) -> void:
	var wanted: float = target_tilt_deg(travel, float(_look["follow_max_deg"])) if follow_travel else 0.0
	tilt_deg = move_toward(tilt_deg, wanted, float(_look["follow_rate_deg_per_s"]) * maxf(delta, 0.0))
	tilt_seen = Vector2(minf(tilt_seen.x, tilt_deg), maxf(tilt_seen.y, tilt_deg))


## The tilt, degrees above (+) or below (-) the nose, that points the beam as
## near the ship-space `velocity` as `max_deg` allows: zero while the vertical
## speed is under `FOLLOW_MIN_SPEED_M_S`. Moving backwards counts as no
## forward speed, so a climb while backing up still lights the shaft.
static func target_tilt_deg(velocity: Vector3, max_deg: float) -> float:
	if absf(velocity.y) < FOLLOW_MIN_SPEED_M_S:
		return 0.0
	var angle: float = rad_to_deg(atan2(velocity.y, maxf(-velocity.z, 0.0)))
	return clampf(angle, -max_deg, max_deg)


func _apply() -> void:
	light_color = _look["color"]
	light_energy = float(_look["energy"])
	spot_range = float(_look["range_m"])
	spot_angle = float(_look["angle_deg"])
	spot_attenuation = float(_look["attenuation"])
	shadow_enabled = true
	visible = switched_on


## `data[key]` as a Vector3 when it is three numbers within `low..high`, or a
## message naming `key`.
static func _triple(data: Dictionary, key: String, low: float, high: float) -> Variant:
	var parts: Variant = data[key]
	if typeof(parts) != TYPE_ARRAY or (parts as Array).size() != 3:
		return "\"%s\" must be three numbers" % key
	for part: Variant in parts:
		if typeof(part) != TYPE_FLOAT and typeof(part) != TYPE_INT:
			return "\"%s\" must hold numbers" % key
		if float(part) < low or float(part) > high:
			return "\"%s\" has %s, must be within %s..%s" % [key, part, low, high]
	return Vector3(float(parts[0]), float(parts[1]), float(parts[2]))


static func _rejected(message: String) -> Dictionary:
	return {"error": message}
