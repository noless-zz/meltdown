class_name RobotBurstLook
extends RefCounted

## Parses `res://view/robot_burst_look.json`, how a robot's blast is sized to
## the robot (#2443, CMB-3, ARC-4). The look benchmark found blasts small next
## to their target, and a big robot went up no bigger than a small one would
## after its collision radius. Kept as data so the curve is tuned without code.
##
##     {"reference_m": 0.05..5, "reference_radius_m": 0.1..10,
##      "size_power": 0.5..3, "max_shell_m": 0.5..30,
##      "min_sparks": 0..64, "max_sparks": 0..64}
##
## A robot's drawn size (its collision radius times its look's `scale`) of
## `reference_m` gives a blast radius of `reference_radius_m`; other sizes
## scale by (size / reference_m) ^ `size_power`, so with a power above 1 a big
## robot's blast grows faster than its body. The shell swells to `burst_radii`
## of that radius (`RobotLook` effects) but never past `max_shell_m`, nor
## past the keep-short-of-the-eye rule in `RobotBursts`. Sparks number
## `RobotBursts.SPARK_COUNT` at the reference, scaled with the blast radius
## within `min_sparks..max_sparks`; a burst of sparks is one draw call
## whatever its count (`BoltSparks`).

const DEFAULT_FILE: String = "res://view/robot_burst_look.json"
const RANGES: Dictionary[String, Array] = {
	"reference_m": [0.05, 5.0],
	"reference_radius_m": [0.1, 10.0],
	"size_power": [0.5, 3.0],
	"max_shell_m": [0.5, 30.0],
	"min_sparks": [0.0, 64.0],
	"max_sparks": [0.0, 64.0],
}
const INT_KEYS: Array[String] = ["min_sparks", "max_sparks"]
## Used when the file is missing or rejected: the shipped values.
const FALLBACK: Dictionary = {
	"reference_m": 0.5, "reference_radius_m": 1.2, "size_power": 1.3, "max_shell_m": 9.0,
	"min_sparks": 12, "max_sparks": 40,
}


## The values with counts as int and the rest as float, or a dictionary
## holding only `"error"`, which names the key.
static func parse(text: String) -> Dictionary:
	var json: JSON = JSON.new()
	if json.parse(text) != OK:
		return {"error": "invalid JSON at line %d: %s" % [json.get_error_line(), json.get_error_message()]}
	if typeof(json.data) != TYPE_DICTIONARY:
		return {"error": "top level must be a JSON object"}
	var data: Dictionary = json.data
	for key: Variant in data:
		if typeof(key) != TYPE_STRING or not RANGES.has(key):
			return {"error": "unknown key \"%s\"" % str(key)}
	var look: Dictionary = {}
	for key: String in RANGES:
		var value: Variant = data.get(key)
		# A bool must not pass as 0 or 1.
		if typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_INT:
			return {"error": "\"%s\" must be a number" % key}
		var bounds: Array = RANGES[key]
		if float(value) < float(bounds[0]) or float(value) > float(bounds[1]):
			return {"error": "\"%s\" is %s, must be within %s..%s" % [key, value, bounds[0], bounds[1]]}
		if INT_KEYS.has(key):
			if float(value) != floorf(float(value)):
				return {"error": "\"%s\" must be a whole number" % key}
			look[key] = int(value)
		else:
			look[key] = float(value)
	if int(look["min_sparks"]) > int(look["max_sparks"]):
		return {"error": "\"min_sparks\" is above \"max_sparks\""}
	return look


## The look in the file at `path`, or `FALLBACK` after a warning naming the
## key when the file is missing or rejected.
static func load_or_fallback(path: String = DEFAULT_FILE) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_warning("robot blasts use the fallback size curve; %s: file not found" % path)
		return FALLBACK
	var look: Dictionary = parse(FileAccess.get_file_as_string(path))
	if look.has("error"):
		push_warning("robot blasts use the fallback size curve; %s: %s" % [path, look["error"]])
		return FALLBACK
	return look


## The blast radius, metres, of a robot drawn `size_m` across its radius.
static func blast_radius(look: Dictionary, size_m: float) -> float:
	var reference: float = look["reference_m"]
	return float(look["reference_radius_m"]) * pow(maxf(size_m, 0.0) / reference, float(look["size_power"]))


## The largest the shell may swell to: `burst_radii` of `radius`, capped.
static func shell_limit(look: Dictionary, radius: float, burst_radii: float) -> float:
	return minf(radius * burst_radii, float(look["max_shell_m"]))


## How many sparks a blast of `radius` throws, around `at_reference` for the
## reference blast.
static func spark_count(look: Dictionary, radius: float, at_reference: int) -> int:
	var scaled: int = roundi(float(at_reference) * radius / float(look["reference_radius_m"]))
	return clampi(scaled, int(look["min_sparks"]), int(look["max_sparks"]))
