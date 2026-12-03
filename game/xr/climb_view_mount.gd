class_name ClimbViewMount
extends RefCounted

## Where a cockpit shows the climb view (#1777, ARC-4): the cockpit file's
## optional `climb_view` object,
##
##     "climb_view": {"yaw_deg": 0, "pitch_deg": -17, "distance_m": 0.42, "size_m": 0.11, "pixels": 256}
##
## seen from the eye point like `CockpitMapMount` (yaw right of straight
## ahead, pitch above it). `size_m` is the edge of the square picture and
## `pixels` the edge it is drawn at: the picture is a second camera, so its
## size is what it costs on the headset (`m6/steep`'s frame budget step). A
## file without the object, or with a bad one, gets `FALLBACK`, and `error`
## names the field; the cockpit itself is read by `CockpitSpec`, which only
## lets the key through. View only: nothing here reaches the simulation (ARC-3).

const KEY: String = "climb_view"
const KEYS: Array[String] = ["yaw_deg", "pitch_deg", "distance_m", "size_m", "pixels"]
## Allowed range of each key, inclusive: [minimum, maximum]. The distance keeps
## the picture nearer than any frame shell and beyond the camera's near plane.
const RANGES: Dictionary[String, Array] = {
	"yaw_deg": [-80.0, 80.0],
	"pitch_deg": [-80.0, 80.0],
	"distance_m": [0.3, 0.85],
	"size_m": [0.04, 0.3],
	"pixels": [64.0, 1024.0],
}
## Low and centred, above the dash and below the line of sight, where the
## anchored cockpit's window still shows it.
const FALLBACK: Dictionary = {"yaw_deg": 0.0, "pitch_deg": -17.0, "distance_m": 0.42, "size_m": 0.11,
	"pixels": 256}

var yaw_deg: float = FALLBACK["yaw_deg"]
var pitch_deg: float = FALLBACK["pitch_deg"]
var distance_m: float = FALLBACK["distance_m"]
var size_m: float = FALLBACK["size_m"]
var pixels: int = FALLBACK["pixels"]
## Why the file's object was not used, naming the field; empty when it was.
var error: String = ""


## Parses a `climb_view` value: every key in `KEYS` as a number in its range
## and nothing else. Returns the mount or a message naming the field at fault.
static func parse(value: Variant) -> Variant:
	if typeof(value) != TYPE_DICTIONARY:
		return "\"%s\" must be an object" % KEY
	var data: Dictionary = value
	for key: Variant in data:
		if typeof(key) != TYPE_STRING or not KEYS.has(key):
			return "%s has unknown key \"%s\"" % [KEY, str(key)]
	var mount: ClimbViewMount = ClimbViewMount.new()
	for key: String in KEYS:
		if not data.has(key):
			return "%s.%s is missing" % [KEY, key]
		var number: Variant = data[key]
		# A bool must not pass as 0 or 1.
		if typeof(number) != TYPE_FLOAT and typeof(number) != TYPE_INT:
			return "%s.%s must be a number" % [KEY, key]
		var low: float = RANGES[key][0]
		var high: float = RANGES[key][1]
		if float(number) < low or float(number) > high:
			return "%s.%s is %s, must be within %s..%s" % [KEY, key, number, low, high]
	if float(data["pixels"]) != floorf(float(data["pixels"])):
		return "%s.pixels must be a whole number" % KEY
	for key: String in KEYS:
		if key == "pixels":
			mount.pixels = int(data[key])
		else:
			mount.set(key, float(data[key]))
	return mount


## The mount named in the cockpit file at `path`; `FALLBACK` with `error` set
## when the file cannot be read or its object is wrong, and with no error when
## the file simply has none.
static func for_file(path: String) -> ClimbViewMount:
	var json: JSON = JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK or typeof(json.data) != TYPE_DICTIONARY:
		return _fallback("%s could not be read as a JSON object" % path)
	var data: Dictionary = json.data
	if not data.has(KEY):
		return ClimbViewMount.new()
	var parsed: Variant = parse(data[KEY])
	if parsed is String:
		return _fallback("%s: %s" % [path, parsed])
	return parsed


## The picture's centre in the cockpit frame's space (eye at the origin, -z ahead).
func spot() -> Vector3:
	var yaw: float = deg_to_rad(yaw_deg)
	var pitch: float = deg_to_rad(pitch_deg)
	return Vector3(sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch)) * distance_m


## The picture's placement in the cockpit frame's space: at `spot`, its face
## (a quad's +Z) turned to the eye.
func placement() -> Transform3D:
	var at: Vector3 = spot()
	return Transform3D(Basis.looking_at(at.normalized(), Vector3.UP), at)


static func _fallback(reason: String) -> ClimbViewMount:
	var mount: ClimbViewMount = ClimbViewMount.new()
	mount.error = reason
	return mount
