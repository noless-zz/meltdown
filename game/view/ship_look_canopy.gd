class_name ShipLookCanopy
extends RefCounted

## The canopy of `ShipLook`, one per cockpit style (#1770, GFX-2, CRW-2,
## ARC-4): the optional `canopies` object of `view/ship_look.json`,
##
##     "canopies": {"eye_m": [x, y, z], "default": "<style>",
##                  "glass": "<material>", "frame": "<material>",
##                  "styles": {"<style>": {"window_deg": [h, v], "distance_m": d,
##                                         "windows": n, "frame_deg": f}}}
##
## A style is named as the cockpit file it matches (`xr/cockpits/<style>.json`),
## and its numbers repeat that file's window half-angles, frame distance and
## pillar width, so the ship seen from outside has the canopy the pilot sits in.
## The view may not read the cockpit files (`xr/`), so the numbers are copied
## here and `test_ship_canopy` holds them to the cockpit files.
##
## The window outline is the edge of the cockpit's window seen from the eye at
## `eye_m`: `window_deg` half-angles across and up, `distance_m` away. It is
## drawn as pieces like the look's own:
## - the glass, an ellipsoid whose rim is that outline and whose front is
##   `distance_m` ahead of the eye;
## - one frame piece of the frame material: a standing arch along the window's
##   edge when the cockpit has pillars and a rim (`frame_deg` above 0), else a
##   flat sill where the glass meets the hull, the bare edge of an open canopy;
## - `windows - 1` bars of the frame material dividing the glass into panes.
## Every style must fit the look's `MAX_PIECES` together with its pieces; the
## shipped ones draw two, so the ship costs what it did with its old canopy
## and the base room keeps its draw calls (PRF-4).

const KEYS: Array[String] = ["eye_m", "default", "glass", "frame", "styles"]
const STYLE_KEYS: Array[String] = ["window_deg", "distance_m", "windows", "frame_deg"]
## The cockpit files' own limits (`CockpitSpec`).
const WINDOW_RANGE: Array[float] = [10.0, 90.0]
const DISTANCE_RANGE: Array[float] = [0.32, 0.95]
const FRAME_RANGE: Array[float] = [0.0, 20.0]
const WINDOWS_RANGE: Array[int] = [1, 4]
const EYE_RANGE: Array[float] = [-3.0, 3.0]
## `RobotMeshes`' torus: the ring's centre line lies at this unit radius, its
## tube this unit radius about it.
const TORUS_MIDDLE: float = 0.85
const TORUS_TUBE: float = 0.15
## Height of the sill and depth of the arch, metres: a thin band, not a tyre.
const RING_THICKNESS_M: float = 0.03
## Half the width of a bar between panes, metres.
const BAR_HALF_WIDTH_M: float = 0.012
## The glass is never thinner than this front to back, metres, so a narrow
## window still bulges.
const MIN_GLASS_DEPTH_M: float = 0.06


## The canopy in `raw` with styles as {"window_deg": Vector2, "distance_m",
## "windows": int, "frame_deg"} and "eye_m" a Vector3, or a String naming the
## bad field. `materials` are the look's; `base_pieces` how many it has.
static func parse(raw: Variant, materials: Dictionary, base_pieces: int, max_pieces: int) -> Variant:
	if typeof(raw) != TYPE_DICTIONARY:
		return "\"canopies\" must be an object"
	var data: Dictionary = raw
	var problem: String = PickupModel._keys("canopies", data, KEYS, [])
	if problem != "":
		return problem
	var eye: Variant = PickupModel._vector("canopies.eye_m", data["eye_m"], EYE_RANGE)
	if typeof(eye) == TYPE_STRING:
		return eye
	for key: String in ["glass", "frame"]:
		if typeof(data[key]) != TYPE_STRING or not materials.has(data[key]):
			return "\"canopies.%s\" must be a name under \"materials\"" % key
	if typeof(data["styles"]) != TYPE_DICTIONARY or (data["styles"] as Dictionary).is_empty():
		return "\"canopies.styles\" must be an object with at least one style"
	var styles: Dictionary = {}
	for name: Variant in data["styles"]:
		var field: String = "canopies.styles.%s" % name
		var style: Variant = _parse_style(field, data["styles"][name])
		if typeof(style) == TYPE_STRING:
			return style
		if base_pieces + piece_count(style) > max_pieces:
			return "\"%s\" makes the ship more than %d pieces" % [field, max_pieces]
		styles[str(name)] = style
	if typeof(data["default"]) != TYPE_STRING or not styles.has(data["default"]):
		return "\"canopies.default\" must name one of \"canopies.styles\""
	return {"eye_m": eye, "default": data["default"], "glass": data["glass"], "frame": data["frame"], "styles": styles}


## How many pieces `style` draws.
static func piece_count(style: Dictionary) -> int:
	return 2 + int(style["windows"]) - 1


## The style of `canopy` named `style`, or its default style for a name it
## does not hold ("" included). Empty when there is no canopy.
static func style_named(canopy: Dictionary, style: String) -> String:
	if canopy.is_empty():
		return ""
	return style if (canopy["styles"] as Dictionary).has(style) else String(canopy["default"])


## The glass's half-sizes (across, up, front to back) and its centre, ship
## space, for `style` seen from `eye`: [Vector3 half-size, Vector3 centre]. Its
## rim, `window_deg` from the eye, lies in the plane through the centre; its
## front is `distance_m` ahead of the eye.
static func glass_shape(style: Dictionary, eye: Vector3) -> Array[Vector3]:
	var angles: Vector2 = style["window_deg"]
	var distance: float = style["distance_m"]
	var across: float = deg_to_rad(angles.x)
	var half: Vector3 = Vector3(distance * sin(across), distance * sin(deg_to_rad(angles.y)),
		maxf(distance * (1.0 - cos(across)), MIN_GLASS_DEPTH_M))
	var centre: Vector3 = eye + Vector3(0.0, 0.0, -(distance - half.z))
	return [half, centre]


## The pieces of the style named `style` (the default for an unknown name), in
## `ShipLook`'s piece form; empty when `canopy` is empty.
static func pieces(canopy: Dictionary, style: String) -> Array[Dictionary]:
	var made: Array[Dictionary] = []
	var named: String = style_named(canopy, style)
	if named == "":
		return made
	var spec: Dictionary = canopy["styles"][named]
	var shape: Array[Vector3] = glass_shape(spec, canopy["eye_m"])
	var half: Vector3 = shape[0]
	var centre: Vector3 = shape[1]
	var frame: String = canopy["frame"]
	made.append(_piece("sphere", half, centre, Vector3.ZERO, canopy["glass"]))
	var ring: float = RING_THICKNESS_M / TORUS_TUBE
	if float(spec["frame_deg"]) > 0.0:
		# Stood up about X, the ring's flat side faces forward along the outline.
		made.append(_piece("torus", Vector3(half.x / TORUS_MIDDLE, ring, half.y / TORUS_MIDDLE), centre,
			Vector3(90.0, 0.0, 0.0), frame))
	else:
		made.append(_piece("torus", Vector3(half.x / TORUS_MIDDLE, ring, half.z / TORUS_MIDDLE), centre, Vector3.ZERO, frame))
	var windows: int = spec["windows"]
	for bar: int in range(1, windows):
		var across: float = -half.x + 2.0 * half.x * float(bar) / float(windows)
		made.append(_piece("box", Vector3(BAR_HALF_WIDTH_M, half.y, half.z), centre + Vector3(across, 0.0, 0.0),
			Vector3.ZERO, frame))
	return made


static func _piece(shape: String, size: Vector3, offset: Vector3, turn: Vector3, material: String) -> Dictionary:
	return {"shape": shape, "size": size, "offset": offset, "turn": turn, "material": material}


static func _parse_style(field: String, value: Variant) -> Variant:
	if typeof(value) != TYPE_DICTIONARY:
		return "\"%s\" must be an object" % field
	var data: Dictionary = value
	var problem: String = PickupModel._keys(field, data, STYLE_KEYS, [])
	if problem != "":
		return problem
	var angles: Variant = data["window_deg"]
	if typeof(angles) != TYPE_ARRAY or (angles as Array).size() != 2:
		return "\"%s.window_deg\" must be [across, up]" % field
	for part: Variant in angles:
		problem = MinerLook.check_number(field + ".window_deg", part, WINDOW_RANGE)
		if problem != "":
			return problem
	problem = MinerLook.check_number(field + ".distance_m", data["distance_m"], DISTANCE_RANGE)
	if problem == "":
		problem = MinerLook.check_number(field + ".frame_deg", data["frame_deg"], FRAME_RANGE)
	if problem == "":
		problem = MinerLook.check_number(field + ".windows", data["windows"], WINDOWS_RANGE)
	if problem == "" and float(data["windows"]) != floorf(float(data["windows"])):
		problem = "\"%s.windows\" must be a whole number" % field
	if problem != "":
		return problem
	return {"window_deg": Vector2(float(angles[0]), float(angles[1])), "distance_m": float(data["distance_m"]),
		"windows": int(data["windows"]), "frame_deg": float(data["frame_deg"])}
