class_name CockpitCanopyBar
extends RefCounted

## One short slanted bar a cockpit file puts on its canopy frame beside the aim
## point (#2449, CMB-2, FLT-2, CMF-8, ARC-4): shield or energy, with its value
## as a small number above it, so the pilot reads both without looking down
## at the console. `CanopyBars` draws them as part of the cockpit model, fixed
## to the frame and never to the head. View only: a bar reads the frame's
## `ShipGauges` snapshot and writes nothing (ARC-3, MP-2).
##
## Each entry of a cockpit file's optional `canopy_bars` list:
##   {"id": "shield", "gauge": "shield", "yaw_deg": -24, "pitch_deg": 3,
##    "distance_m": 0.4, "size_m": [0.008, 0.055], "slant_deg": 10,
##    "digit_m": 0.011, "color": [0.35, 0.7, 1.0]}
## `yaw_deg` is degrees right of straight ahead and `pitch_deg` above it, from
## the eye point; `slant_deg` turns the bar anticlockwise as the pilot sees it.
## Every key is required, so the four files say where and how big each bar is.

const LIST_KEY: String = "canopy_bars"
const KEYS: Array[String] = ["id", "gauge", "yaw_deg", "pitch_deg", "distance_m", "size_m", "slant_deg",
	"digit_m", "color"]
## The gauges a canopy bar may show: the two a fight spends.
const GAUGES: Array[String] = [ShipGauges.SHIELD, ShipGauges.ENERGY]
## Allowed range of each number key, inclusive.
const RANGES: Dictionary[String, Vector2] = {
	"yaw_deg": Vector2(-60.0, 60.0),
	"pitch_deg": Vector2(-45.0, 45.0),
	"distance_m": Vector2(0.3, 0.8),
	"slant_deg": Vector2(-30.0, 30.0),
	"digit_m": Vector2(0.004, 0.03),
}
const WIDTH_RANGE_M: Vector2 = Vector2(0.003, 0.04)
const HEIGHT_RANGE_M: Vector2 = Vector2(0.02, 0.12)
## The number's gap above the bar, as a share of its digit height.
const NUMBER_GAP_SHARE: float = 0.5
## A digit's width as a share of its height; the number has three.
const DIGIT_WIDTH_SHARE: float = 0.6
const DIGIT_GAP_SHARE: float = 0.25
const DIGITS: int = 3
## Points taken along each edge when measuring how near the bar comes to
## straight ahead: the nearest point of a slanted box may lie mid-edge.
const EDGE_SAMPLES: int = 16

var id: String = ""
## One of `GAUGES`.
var gauge: String = ""
var yaw_deg: float = 0.0
var pitch_deg: float = 0.0
var distance_m: float = 0.4
## Width and height of the bar, metres, before its slant.
var size_m: Vector2 = Vector2(0.008, 0.055)
var slant_deg: float = 0.0
## Height of the number's digits, metres.
var digit_m: float = 0.011
var color: Color = Color.WHITE


## Parses the `canopy_bars` value of a cockpit file whose shell is
## `frame_distance_m` from the eye: an `Array[CockpitCanopyBar]`, or a message
## naming the field at fault. A bar that comes nearer straight ahead than
## `clear_deg` is refused, so the middle of the window stays clear (CMF-1).
static func parse_list(value: Variant, frame_distance_m: float, clear_deg: float) -> Variant:
	if typeof(value) != TYPE_ARRAY:
		return "\"%s\" must be a list" % LIST_KEY
	var list: Array[CockpitCanopyBar] = []
	var ids: Array[String] = []
	for index: int in (value as Array).size():
		var field: String = "%s[%d]" % [LIST_KEY, index]
		var parsed: Variant = parse_entry(value[index], field)
		if parsed is String:
			return parsed
		var bar: CockpitCanopyBar = parsed
		if ids.has(bar.id):
			return "%s.id \"%s\" is used twice" % [field, bar.id]
		if bar.distance_m >= frame_distance_m:
			return "%s.distance_m is %s, not nearer than frame_distance_m %s" % [
				field, bar.distance_m, frame_distance_m]
		if bar.nearest_angle_deg() < clear_deg:
			return "%s comes %.1f degrees from straight ahead, inside the clear %s" % [
				field, bar.nearest_angle_deg(), clear_deg]
		ids.append(bar.id)
		list.append(bar)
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
	var bar: CockpitCanopyBar = CockpitCanopyBar.new()
	if typeof(data["id"]) != TYPE_STRING or String(data["id"]).strip_edges().is_empty():
		return "%s.id must be a non-empty text" % field
	bar.id = String(data["id"])
	if typeof(data["gauge"]) != TYPE_STRING or not GAUGES.has(data["gauge"]):
		return "%s.gauge \"%s\" is not one of %s" % [field, str(data["gauge"]), ", ".join(GAUGES)]
	bar.gauge = String(data["gauge"])
	for key: String in RANGES:
		if not CockpitSpec._is_number(data[key]):  # A bool must not pass as 0 or 1.
			return "%s.%s must be a number" % [field, key]
		var bounds: Vector2 = RANGES[key]
		if float(data[key]) < bounds.x or float(data[key]) > bounds.y:
			return "%s.%s is %s, must be within %s..%s" % [field, key, data[key], bounds.x, bounds.y]
		bar.set(key, float(data[key]))
	var size: Variant = data["size_m"]
	if typeof(size) != TYPE_ARRAY or (size as Array).size() != 2 or not CockpitSpec._is_number(size[0]) \
			or not CockpitSpec._is_number(size[1]):
		return "%s.size_m must be two numbers" % field
	bar.size_m = Vector2(float(size[0]), float(size[1]))
	if bar.size_m.x < WIDTH_RANGE_M.x or bar.size_m.x > WIDTH_RANGE_M.y:
		return "%s.size_m width is %s, must be within %s..%s" % [field, bar.size_m.x, WIDTH_RANGE_M.x, WIDTH_RANGE_M.y]
	if bar.size_m.y < HEIGHT_RANGE_M.x or bar.size_m.y > HEIGHT_RANGE_M.y:
		return "%s.size_m height is %s, must be within %s..%s" % [field, bar.size_m.y, HEIGHT_RANGE_M.x,
			HEIGHT_RANGE_M.y]
	var color_error: String = CockpitSpec._color_error(data["color"])
	if color_error != "":
		return "%s.color %s" % [field, color_error]
	bar.color = Color(float(data["color"][0]), float(data["color"][1]), float(data["color"][2]))
	return bar


## Where the bar's face sits in the frame's space: at its yaw and pitch, facing
## the eye, not yet slanted.
func place() -> Transform3D:
	return Transform3D(CockpitGeometry.facing_basis(yaw_deg, pitch_deg),
		CockpitGeometry.direction(yaw_deg, pitch_deg) * distance_m)


## The bar's slant as a rotation in its face.
func slant() -> Basis:
	return Basis(Vector3.BACK, deg_to_rad(slant_deg))


## The number's centre in the bar's face, metres: above the slanted bar's top.
func number_centre() -> Vector2:
	var up: Vector3 = slant() * Vector3(0.0, size_m.y * 0.5 + digit_m * (NUMBER_GAP_SHARE + 0.5), 0.0)
	return Vector2(up.x, up.y)


## Size of the number's box in the face, metres: three digits and their gaps.
func number_size() -> Vector2:
	var digit_w: float = digit_m * DIGIT_WIDTH_SHARE
	return Vector2(digit_w * DIGITS + digit_m * DIGIT_GAP_SHARE * (DIGITS - 1), digit_m)


## The smallest angle from straight ahead, degrees, at which the eye sees any
## part of the bar or its number.
func nearest_angle_deg() -> float:
	var nearest: float = 180.0
	var face: Transform3D = place()
	var bar_corners: Array[Vector2] = _corners(Vector2.ZERO, size_m)
	var turned: Array[Vector2] = []
	for corner: Vector2 in bar_corners:
		var at: Vector3 = slant() * Vector3(corner.x, corner.y, 0.0)
		turned.append(Vector2(at.x, at.y))
	for outline: Array[Vector2] in [turned, _corners(number_centre(), number_size())]:
		for k: int in outline.size():
			var a: Vector2 = outline[k]
			var b: Vector2 = outline[(k + 1) % outline.size()]
			for step: int in EDGE_SAMPLES + 1:
				var point: Vector2 = a.lerp(b, float(step) / EDGE_SAMPLES)
				var seen: Vector3 = face * Vector3(point.x, point.y, 0.0)
				nearest = minf(nearest, rad_to_deg(seen.angle_to(Vector3.FORWARD)))
	return nearest


## How full the bar is drawn for `value`: 0..1, empty for a value that is not
## a finite number, as the console draws it (`CockpitInstrument.fill`).
func fill(value: float) -> float:
	return clampf(value, 0.0, 1.0) if is_finite(value) else 0.0


static func _corners(centre: Vector2, size: Vector2) -> Array[Vector2]:
	var half: Vector2 = size * 0.5
	return [centre + Vector2(-half.x, -half.y), centre + Vector2(half.x, -half.y),
		centre + Vector2(half.x, half.y), centre + Vector2(-half.x, half.y)]
