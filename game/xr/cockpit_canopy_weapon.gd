class_name CockpitCanopyWeapon
extends RefCounted

## One small weapon panel a cockpit file puts on its canopy frame beside the
## aim point (#2450, CMB-1, CMB-2, CMF-8, ARC-4): the weapon a trigger fires
## now, as its picture and its rounds in the weapon's colour, so the pilot
## sees what is armed without looking down at the console. `CanopyWeapons`
## draws them as part of the cockpit model, fixed to the frame and never to
## the head. View only: a panel reads the frame's `ConsoleReadoutValues` and
## writes nothing (ARC-3, MP-2).
##
## Each entry of a cockpit file's optional `canopy_weapons` list:
##   {"id": "primary", "trigger": "primary", "yaw_deg": 24, "pitch_deg": 13,
##    "distance_m": 0.4, "size_m": [0.032, 0.018], "digit_m": 0.01}
## `yaw_deg` is degrees right of straight ahead and `pitch_deg` above it, from
## the eye point. Every key is required, so the four files say where and how
## big each panel is.

const LIST_KEY: String = "canopy_weapons"
const KEYS: Array[String] = ["id", "trigger", "yaw_deg", "pitch_deg", "distance_m", "size_m", "digit_m"]
const PRIMARY: String = "primary"
const SECONDARY: String = "secondary"
## The right trigger fires the primaries, the left the secondaries (decision record 0011).
const TRIGGERS: Array[String] = [PRIMARY, SECONDARY]
## Allowed range of each number key, inclusive.
const RANGES: Dictionary[String, Vector2] = {
	"yaw_deg": Vector2(-60.0, 60.0),
	"pitch_deg": Vector2(-45.0, 45.0),
	"distance_m": Vector2(0.3, 0.8),
	"digit_m": Vector2(0.004, 0.03),
}
const WIDTH_RANGE_M: Vector2 = Vector2(0.015, 0.08)
const HEIGHT_RANGE_M: Vector2 = Vector2(0.01, 0.05)
## Points taken along each edge when measuring how near the panel comes to straight ahead.
const EDGE_SAMPLES: int = 16

var id: String = ""
## One of `TRIGGERS`.
var trigger: String = ""
var yaw_deg: float = 0.0
var pitch_deg: float = 0.0
var distance_m: float = 0.4
## Width and height of the panel, metres.
var size_m: Vector2 = Vector2(0.032, 0.018)
## Height of the rounds' digits, metres.
var digit_m: float = 0.01


## Parses the `canopy_weapons` value of a cockpit file whose shell is
## `frame_distance_m` from the eye: an `Array[CockpitCanopyWeapon]`, or a
## message naming the field at fault. A panel that comes nearer straight ahead
## than `clear_deg` is refused, so the middle of the window stays clear (CMF-1).
static func parse_list(value: Variant, frame_distance_m: float, clear_deg: float) -> Variant:
	if typeof(value) != TYPE_ARRAY:
		return "\"%s\" must be a list" % LIST_KEY
	var list: Array[CockpitCanopyWeapon] = []
	var ids: Array[String] = []
	for index: int in (value as Array).size():
		var field: String = "%s[%d]" % [LIST_KEY, index]
		var parsed: Variant = parse_entry(value[index], field)
		if parsed is String:
			return parsed
		var panel: CockpitCanopyWeapon = parsed
		if ids.has(panel.id):
			return "%s.id \"%s\" is used twice" % [field, panel.id]
		if panel.distance_m >= frame_distance_m:
			return "%s.distance_m is %s, not nearer than frame_distance_m %s" % [
				field, panel.distance_m, frame_distance_m]
		if panel.nearest_angle_deg() < clear_deg:
			return "%s comes %.1f degrees from straight ahead, inside the clear %s" % [
				field, panel.nearest_angle_deg(), clear_deg]
		ids.append(panel.id)
		list.append(panel)
	return list


## Parses one entry; `field` names it in messages.
static func parse_entry(entry: Variant, field: String) -> Variant:
	if typeof(entry) != TYPE_DICTIONARY:
		return "%s must be an object" % field
	var data: Dictionary = entry
	for key: Variant in data:
		if typeof(key) != TYPE_STRING or not KEYS.has(key):
			return "%s has unknown key \"%s\"" % [field, str(key)]
	for key: String in KEYS:
		if not data.has(key):
			return "%s.%s is missing" % [field, key]
	var panel: CockpitCanopyWeapon = CockpitCanopyWeapon.new()
	if typeof(data["id"]) != TYPE_STRING or String(data["id"]).strip_edges().is_empty():
		return "%s.id must be a non-empty text" % field
	panel.id = String(data["id"])
	if typeof(data["trigger"]) != TYPE_STRING or not TRIGGERS.has(data["trigger"]):
		return "%s.trigger \"%s\" is not one of %s" % [field, str(data["trigger"]), ", ".join(TRIGGERS)]
	panel.trigger = String(data["trigger"])
	for key: String in RANGES:
		if not CockpitSpec._is_number(data[key]):  # A bool must not pass as 0 or 1.
			return "%s.%s must be a number" % [field, key]
		var bounds: Vector2 = RANGES[key]
		if float(data[key]) < bounds.x or float(data[key]) > bounds.y:
			return "%s.%s is %s, must be within %s..%s" % [field, key, data[key], bounds.x, bounds.y]
		panel.set(key, float(data[key]))
	var size: Variant = data["size_m"]
	if typeof(size) != TYPE_ARRAY or (size as Array).size() != 2 or not CockpitSpec._is_number(size[0]) \
			or not CockpitSpec._is_number(size[1]):
		return "%s.size_m must be two numbers" % field
	panel.size_m = Vector2(float(size[0]), float(size[1]))
	if panel.size_m.x < WIDTH_RANGE_M.x or panel.size_m.x > WIDTH_RANGE_M.y:
		return "%s.size_m width is %s, must be within %s..%s" % [field, panel.size_m.x, WIDTH_RANGE_M.x,
			WIDTH_RANGE_M.y]
	if panel.size_m.y < HEIGHT_RANGE_M.x or panel.size_m.y > HEIGHT_RANGE_M.y:
		return "%s.size_m height is %s, must be within %s..%s" % [field, panel.size_m.y, HEIGHT_RANGE_M.x,
			HEIGHT_RANGE_M.y]
	if panel.digit_m > panel.size_m.y:
		return "%s.digit_m %s is taller than the panel" % [field, panel.digit_m]
	return panel


## Where the panel's face sits in the frame's space: at its yaw and pitch, facing the eye.
func place() -> Transform3D:
	return Transform3D(CockpitGeometry.facing_basis(yaw_deg, pitch_deg),
		CockpitGeometry.direction(yaw_deg, pitch_deg) * distance_m)


## The smallest angle from straight ahead, degrees, at which the eye sees any part of the panel.
func nearest_angle_deg() -> float:
	var nearest: float = 180.0
	var face: Transform3D = place()
	var half: Vector2 = size_m * 0.5
	var corners: Array[Vector2] = [Vector2(-half.x, -half.y), Vector2(half.x, -half.y), Vector2(half.x, half.y),
		Vector2(-half.x, half.y)]
	for k: int in corners.size():
		var a: Vector2 = corners[k]
		var b: Vector2 = corners[(k + 1) % corners.size()]
		for step: int in EDGE_SAMPLES + 1:
			var point: Vector2 = a.lerp(b, float(step) / EDGE_SAMPLES)
			var seen: Vector3 = face * Vector3(point.x, point.y, 0.0)
			nearest = minf(nearest, rad_to_deg(seen.angle_to(Vector3.FORWARD)))
	return nearest
