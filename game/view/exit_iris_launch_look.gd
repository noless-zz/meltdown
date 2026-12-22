class_name ExitIrisLaunchLook
extends RefCounted

## Reads `res://view/exit_iris_launch.json`, the sizes and colours of the
## launch's hangar iris (#2364, RUN-3, ARC-4), and works out the rock behind its
## opening from them (#2786, #2838, GFX-2). Kept apart from `ExitIrisLaunch`,
## which draws the view, so the file's rules can be checked without a scene, as
## `ExitIrisLook` is for the blades.

const DEFAULT_FILE: String = "res://view/exit_iris_launch.json"
## `skin_light` is how bright a white pack picture is drawn on the wall, under
## the rim and the blades so the opening still reads (SKN-2).
const RANGES: Dictionary[String, Vector2] = {
	"distance_m": Vector2(2.5, 12.0),
	"height_m": Vector2(-1.5, 1.5),
	"wall_radius_m": Vector2(3.0, 20.0),
	"rock_depth_m": Vector2(0.5, 20.0),
	"blade_tint_low": Vector2(0.5, 1.0),
	"skin_light": Vector2(0.0, 1.0),
}
const COLOR_KEYS: Array[String] = ["rock_color", "rock_edge_color", "rim_color"]
const FALLBACK: Dictionary = {"distance_m": 4.6, "height_m": 0.0, "wall_radius_m": 16.0, "rock_depth_m": 3.0,
	"blade_tint_low": 0.78, "skin_light": 0.15, "rock_color": Color(0.11, 0.095, 0.08), "rock_edge_color": Color(0.03, 0.026, 0.022),
	"rim_color": Color(0.45, 0.5, 0.55)}
## The sides of the round pieces: the rock and the wall share their corners' angles.
const SEGMENTS: int = 48
## How far an eye may stand from the head `start` was given, either eye of the
## pair and a little lean, in any direction: the rock is sized for it (#2786).
const EYE_REACH_M: float = 0.1
## How wide the rim round the opening is drawn on the wall.
const RIM_WIDTH_M: float = 0.12


## The look in `path` for an exit ring of `ring` m, colours as Colors;
## `FALLBACK` when it is missing or rejected, with the reason pushed as a warning.
static func load_file(path: String = DEFAULT_FILE, ring: float = exit_ring_radius()) -> Dictionary:
	var parsed: Dictionary = parse(FileAccess.get_file_as_string(path), ring) if FileAccess.file_exists(path) \
		else {"error": "file not found"}
	if parsed.has("error"):
		push_warning("The launch iris uses its built-in look; %s: %s" % [path, parsed["error"]])
		return FALLBACK
	return parsed


## The exit ring's radius the game uses, which is the iris's opening. It lives in
## the escape cues' file, not in this look's.
static func exit_ring_radius() -> float:
	return float(EscapeCueLook.shared()["exit_ring_radius_m"])


## The look in `text` for an exit ring of `ring` m, or a dictionary holding only
## `"error"`, which names the field.
static func parse(text: String, ring: float = exit_ring_radius()) -> Dictionary:
	var data: Variant = JSON.parse_string(text)
	if not data is Dictionary:
		return {"error": "top level must be a JSON object"}
	var values: Dictionary = {}
	for key: Variant in data:
		if not (RANGES.has(key) or COLOR_KEYS.has(key)):
			return {"error": "unknown key \"%s\"" % str(key)}
	for key: String in RANGES:
		var value: Variant = data.get(key)
		if typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_INT:
			return {"error": "\"%s\" must be a number" % key}
		var range_: Vector2 = RANGES[key]
		if float(value) < range_.x or float(value) > range_.y:
			return {"error": "\"%s\" is %s, must be within %s..%s" % [key, value, range_.x, range_.y]}
		values[key] = float(value)
	for key: String in COLOR_KEYS:
		var raw: Variant = data.get(key)
		if not raw is Array or (raw as Array).size() != 3:
			return {"error": "\"%s\" must be [r, g, b]" % key}
		values[key] = Color(float(raw[0]), float(raw[1]), float(raw[2]))
	var problem: String = wall_problem(values, ring)
	return {"error": problem} if problem != "" else values


## "" when the wall of the look `values` has room for an exit ring of `ring` m,
## with its rim and the rock behind it (#2838, #2874), else why not. Each value
## can be in range while together they push the rock out past the wall, where it
## would float outside the hangar; such a file is refused rather than drawn with
## a gap. The two radii live in two files, so the reason names both.
static func wall_problem(values: Dictionary, ring: float = exit_ring_radius()) -> String:
	var needed: float = maxf(ring + RIM_WIDTH_M, rock_radius(ring, values))
	var wall_edge: float = float(values["wall_radius_m"])
	if needed <= wall_edge:
		return ""
	return ("\"wall_radius_m\" in %s is %.2f m, too small for \"exit_ring_radius_m\" %.2f m in %s: the rim and the rock " \
		+ "behind the opening need %.2f m, past the wall's edge; raise \"wall_radius_m\" or \"distance_m\", or lower " \
		+ "\"exit_ring_radius_m\", \"rock_depth_m\" or \"height_m\"") % [DEFAULT_FILE.get_file(), wall_edge, ring,
		EscapeCueLook.DEFAULT_FILE.get_file(), needed]


## The rock disc's radius behind an opening of `opening` m in the look
## `values`: every ray from an eye within `EYE_REACH_M` of the head through the
## opening lands on it, so the covered room never shows round the rim (#2786).
## A ray through the edge from an eye `off` m off the iris's axis and `near` m
## from the wall spreads `(opening + off) * depth / near` beyond the edge by the
## rock; the disc is a polygon, so its sides stand inside its corners by the cosine.
static func rock_radius(opening: float, values: Dictionary) -> float:
	var off: float = absf(float(values["height_m"])) + EYE_REACH_M
	var near: float = float(values["distance_m"]) - EYE_REACH_M
	var reach: float = opening + (opening + off) * float(values["rock_depth_m"]) / near
	return reach / cos(PI / SEGMENTS)


## The rock disc's radius as drawn: `rock_radius`, but never past the wall's
## outer corners (#2838). The disc's corners stand at the wall's corner angles,
## so within that radius it sits inside the wall's polygon, and from any eye
## inside the wall it stays inside the wall's outline, however deep it lies. A
## file is refused before this bites (`wall_problem`); it guards a look handed
## in directly, or the built-in look under an exit ring too large for it as well.
static func rock_size(opening: float, values: Dictionary) -> float:
	return minf(rock_radius(opening, values), float(values["wall_radius_m"]))
