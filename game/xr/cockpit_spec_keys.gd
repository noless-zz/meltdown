class_name CockpitSpecKeys
extends RefCounted

## The keys of a cockpit data file (`CockpitSpec`), their allowed ranges and
## the checks on a number or colour value. Fixed tables and stateless checks,
## so they live apart from the fields and the parser and keep `cockpit_spec.gd`
## under 260 lines (#2080, DEV-1). `CockpitSpec` extends it, so
## `CockpitSpec.KEYS`, `CockpitSpec.RANGES`, `CockpitSpec._is_number` and the
## other names still work for every caller.

## Every number key of the data file, with the same name as the field it sets.
const KEYS: Array[String] = [
	"window_half_angle_h_deg", "window_half_angle_v_deg", "frame_distance_m",
	"glass_transmission", "ledge_top_deg", "ledge_height_deg", "ledge_half_width_deg",
	"ledge_distance_m", "pillar_width_deg", "pillar_distance_m", "rim_height_deg",
	"rim_distance_m", "part_depth_m", "guard_margin_deg", "guard_after_s", "guard_distance_m",
]

## Every colour key: an array of three numbers, red, green and blue, 0..1.
const COLOR_KEYS: Array[String] = ["interior_color", "structure_color"]
## The glass's colour key; a colour too, but not a surface, so the surfaces'
## brightness floor does not apply to it.
const GLASS_TINT_KEY: String = "glass_tint"
## The owner found the mine too dark through the glass (#1459): no file may
## let through less than this.
const MIN_GLASS_TRANSMISSION: float = 0.8

## Allowed range of each number key, inclusive: [minimum, maximum]. Keep these
## in step with the ranges written on the fields above.
const RANGES: Dictionary[String, Array] = {
	"window_half_angle_h_deg": [10.0, 90.0],
	"window_half_angle_v_deg": [10.0, 90.0],
	"frame_distance_m": [0.32, 0.95],
	"glass_transmission": [MIN_GLASS_TRANSMISSION, 1.0],
	"ledge_top_deg": [10.0, 90.0],
	"ledge_height_deg": [0.0, 30.0],
	"ledge_half_width_deg": [10.0, 90.0],
	"ledge_distance_m": [0.3, 0.85],
	"pillar_width_deg": [0.0, 20.0],
	"pillar_distance_m": [0.3, 0.85],
	"rim_height_deg": [0.0, 30.0],
	"rim_distance_m": [0.3, 0.85],
	"part_depth_m": [0.01, 0.08],
	"guard_margin_deg": [10.0, 90.0],
	"guard_after_s": [0.5, 10.0],
	"guard_distance_m": [0.2, 0.9],
}

## The key of the surfaces' look object (`CockpitLook`).
const LOOK_KEY: String = "look"
## The key of the surfaces' finish object (`CockpitFinish`), optional.
const FINISH_KEY: String = "finish"

## The shapes' distance keys: each shape must lie wholly in front of the shell.
const SHAPE_DISTANCE_KEYS: Array[String] = ["ledge_distance_m", "pillar_distance_m", "rim_distance_m"]


static func _is_number(value: Variant) -> bool:
	return typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT


## Why `value` is not a colour, or empty when it is one.
static func _color_error(value: Variant) -> String:
	if typeof(value) != TYPE_ARRAY or (value as Array).size() != 3:
		return "must be an array of three numbers"
	for part: Variant in value:
		if not _is_number(part):
			return "must be an array of three numbers"
		if float(part) < 0.0 or float(part) > 1.0:
			return "has %s, each part must be within 0..1" % part
	return ""
