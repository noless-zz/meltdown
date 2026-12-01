class_name ConsoleGaugeStyle
extends RefCounted

## How one of hull, shield and energy is drawn on the console (#1685, GFX-2,
## ARC-4): its shape, its icon, its colours and the thresholds at which the
## instrument itself changes. One entry of `res://xr/console_gauge_look.json`
## (`ConsoleGaugeLook`):
##
##     "shield": {"shape": "arc", "pieces": 9, "icon": [[x, y, w, h, deg], ...],
##                "color": [r, g, b], "low_color": [r, g, b],
##                "low_below": 0.25, "empty_below": 0.02}
##
## `icon` is a list of rectangles in a unit square centred on 0 (x right, y up,
## each part within -0.5..0.5 of the middle once turned by `deg`). The state is
## `EMPTY` at or under `empty_below`, `LOW` under `low_below`, else `NORMAL`.
## View only (ARC-3).

## The shapes an instrument may take.
const SEGMENTS: String = "segments"
const ARC: String = "arc"
const CELLS: String = "cells"
const SHAPES: Array[String] = [SEGMENTS, ARC, CELLS]
## The states an instrument shows; each draws differently (`ConsoleGaugeShapes`).
const NORMAL: String = "normal"
const LOW: String = "low"
const EMPTY: String = "empty"
const KEYS: Array[String] = ["shape", "pieces", "icon", "color", "low_color", "low_below", "empty_below"]
const PIECES_RANGE: Vector2i = Vector2i(2, 16)
const MAX_ICON_PARTS: int = 6

var gauge: String = ""
var shape: String = SEGMENTS
## Segments, arc pieces or cells.
var pieces: int = 8
## Each part as Rect2 (centre in `position`, size in `size`) in the unit square.
var icon_parts: Array[Rect2] = []
## Each part's turn, degrees, matching `icon_parts`.
var icon_turns: Array[float] = []
var color: Color = Color(0.55, 0.95, 1.0)
var low_color: Color = Color(1.0, 0.3, 0.2)
var low_below: float = 0.25
var empty_below: float = 0.0


## The state `fill` (0..1) shows.
func state_of(fill: float) -> String:
	if fill <= empty_below:
		return EMPTY
	if fill < low_below:
		return LOW
	return NORMAL


## The icon as comparable numbers, so two icons can be told apart.
func icon_key() -> String:
	var parts: PackedStringArray = []
	for index: int in icon_parts.size():
		var part: Rect2 = icon_parts[index]
		parts.append("%.3f,%.3f,%.3f,%.3f,%.1f" % [part.position.x, part.position.y, part.size.x,
			part.size.y, icon_turns[index]])
	return ";".join(parts)


## Parses the entry for `gauge`; the style or a message naming the key at fault.
static func parse(gauge_name: String, entry: Variant) -> Variant:
	if typeof(entry) != TYPE_DICTIONARY:
		return "%s must be an object" % gauge_name
	var data: Dictionary = entry
	for key: Variant in data:
		if not KEYS.has(str(key)):
			return "%s has unknown key \"%s\"" % [gauge_name, str(key)]
	for key: String in KEYS:
		if not data.has(key):
			return "%s.%s is missing" % [gauge_name, key]
	var style: ConsoleGaugeStyle = ConsoleGaugeStyle.new()
	style.gauge = gauge_name
	if not SHAPES.has(str(data["shape"])):
		return "%s.shape \"%s\" is not one of %s" % [gauge_name, str(data["shape"]), ", ".join(SHAPES)]
	style.shape = str(data["shape"])
	if not CockpitSpec._is_number(data["pieces"]) or int(data["pieces"]) != float(data["pieces"]) \
			or int(data["pieces"]) < PIECES_RANGE.x or int(data["pieces"]) > PIECES_RANGE.y:
		return "%s.pieces must be a whole number within %d..%d" % [gauge_name, PIECES_RANGE.x, PIECES_RANGE.y]
	style.pieces = int(data["pieces"])
	for key: String in ["color", "low_color"]:
		var problem: String = CockpitSpec._color_error(data[key])
		if problem != "":
			return "%s.%s %s" % [gauge_name, key, problem]
		var parts: Array = data[key]
		style.set(key, Color(float(parts[0]), float(parts[1]), float(parts[2])))
	for key: String in ["low_below", "empty_below"]:
		if not CockpitSpec._is_number(data[key]) or float(data[key]) < 0.0 or float(data[key]) > 1.0:
			return "%s.%s must be a number within 0..1" % [gauge_name, key]
		style.set(key, float(data[key]))
	if style.empty_below >= style.low_below:
		return "%s.empty_below %s must be under low_below %s" % [gauge_name, style.empty_below, style.low_below]
	var icon_problem: String = _parse_icon(data["icon"], style)
	return style if icon_problem == "" else "%s.icon %s" % [gauge_name, icon_problem]


static func _parse_icon(value: Variant, style: ConsoleGaugeStyle) -> String:
	if typeof(value) != TYPE_ARRAY or (value as Array).is_empty() or (value as Array).size() > MAX_ICON_PARTS:
		return "must be a list of 1..%d parts" % MAX_ICON_PARTS
	for part: Variant in value:
		if typeof(part) != TYPE_ARRAY or (part as Array).size() != 5:
			return "parts must each be [x, y, w, h, deg]"
		for number: Variant in part:
			if not CockpitSpec._is_number(number):
				return "parts must hold numbers only"
		var rect: Rect2 = Rect2(Vector2(float(part[0]), float(part[1])), Vector2(float(part[2]), float(part[3])))
		if rect.size.x <= 0.0 or rect.size.y <= 0.0:
			return "parts must have a width and a height"
		var turn: float = float(part[4])
		for corner: Vector2 in corners(rect, turn):
			if absf(corner.x) > 0.5001 or absf(corner.y) > 0.5001:
				return "part %s turned %s reaches outside the unit square" % [part, turn]
		style.icon_parts.append(rect)
		style.icon_turns.append(turn)
	return ""


## The four corners of a rectangle centred on `rect.position`, `rect.size`
## large, turned `turn_deg` anticlockwise.
static func corners(rect: Rect2, turn_deg: float) -> Array[Vector2]:
	var found: Array[Vector2] = []
	for side: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		found.append(rect.position + (rect.size * 0.5 * side).rotated(deg_to_rad(turn_deg)))
	return found
