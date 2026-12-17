class_name HubTavernCrowdSpec
extends RefCounted

## Parses `res://view/hub_tavern_crowd.json`, the rescued miners in the home
## base's tavern (#1769, part 2 of #1757; CRW-1, CRW-2, ARC-4). Presentation
## only: nothing here reads or writes the simulation (ARC-3, MP-2).
##
##     {"figure": {"hip_m", "thigh_m", "sit_lift_m", "paints": {name: [r, g, b]},
##                 "role_dark_share", "pieces": [{"shape", "size_m", "centre_m", "part", "paint"}]},
##      "roles": {role id: [r, g, b]}, "other_role": [r, g, b], "badges": {role id: [piece, ...]},
##      "seats": [{"position_m": [x, z], "face": prop id, "seat_m"}],
##      "standing": {...}, "min_places", "hall": {...}}
##
## A figure stands on its own origin facing -z. Its pieces are the primitives of
## `SHAPES`, each on one of `PARTS`: a seated figure (`HubTavernFigureMesh`'s
## shader) lowers the `upper` body onto the seat, swings the `thigh`s forward
## about the hip, puts the `shin`s under the knees and shows the `stool`, which
## is modelled one metre tall and scaled to the seat. A piece's `paint` is one
## of `paints` or `ROLE_PAINT`, the colour of the miner's crew role from
## `roles` (`other_role` for a role the file does not name), or `ROLE_DARK_PAINT`,
## that colour at `role_dark_share` of its brightness, so the jacket and the
## trousers are one uniform in the role's colour (#2539). Each role also wears a
## chest badge of its own shape (`badges`, `HubTavernBadges`). A role's look is
## data and later variety per miner is too.
##
## `seats` are filled first, in the order given; `standing` (`HubTavernPlaces`)
## gives the free floor the rest stand on: a standing area may set its own
## `spacing_m`, and an `optional` one is skipped when the room's layout has no
## such floor (the snug has no hall); `keep_off` names prop or detail id
## prefixes nobody stands in. Nobody sits or stands within `keep_clear_m` of
## the pilot's seat or of a station's spot in `stations_file` (the hop's places,
## read as data), nor on a `path_width_m` way `path_length_m` in from each side
## room's doorway (#2537): the areas are worked out from where those are, so
## they follow when the seat, a spot or the doorway moves. `min_places` is the
## fewest places the room must offer, so a crew that large is shown whole. `hall` is how a full hall is
## drawn (`HubTavernHallSpec`, #2536).

const DEFAULT_FILE: String = "res://view/hub_tavern_crowd.json"
const KEYS: Array[String] = ["figure", "roles", "other_role", "badges", "seats", "standing", "min_places", "hall"]
const FIGURE_KEYS: Array[String] = ["hip_m", "thigh_m", "sit_lift_m", "role_dark_share", "paints", "pieces"]
const PIECE_KEYS: Array[String] = ["shape", "size_m", "centre_m", "part", "paint"]
const SEAT_KEYS: Array[String] = ["position_m", "face", "seat_m"]
const STANDING_KEYS: Array[String] = ["areas", "from_m", "spacing_m", "edge_m", "prop_clear_m", "seat_clear_m",
	"gather_around", "keep_clear_m", "path_width_m", "path_length_m", "stations_file", "keep_off", "yaw_jitter_deg",
	"place_jitter_m", "height_jitter"]
const AREA_KEYS: Array[String] = ["floor_area", "fill", "face_m", "spacing_m", "optional"]
const FILLS: Array[String] = ["far_first", "near_first"]
const SHAPES: Array[String] = ["box", "cylinder", "sphere", "capsule"]
## In this order; the shader is told a vertex's part by its index.
const PARTS: Array[String] = ["upper", "thigh", "shin", "stool"]
const ROLE_PAINT: String = "role"
const ROLE_DARK_PAINT: String = "role_dark"
## The shader holds this many named paints beside the role's two.
const MAX_PAINTS: int = 7
## A piece's paint index for `ROLE_DARK_PAINT`; `ROLE_PAINT`'s is `MAX_PAINTS`.
const ROLE_DARK: int = MAX_PAINTS + 1
const MAX_PIECES: int = 24
const MAX_SEATS: int = 40
const RANGES: Dictionary = {
	"hip_m": [0.4, 1.2], "thigh_m": [0.2, 0.8], "sit_lift_m": [0.0, 0.3], "role_dark_share": [0.1, 1.0], "seat_m": [0.2, 1.0],
	"size_m": [0.01, 2.0], "centre_m": [-1.0, 2.0], "spacing_m": [0.3, 2.0], "edge_m": [0.0, 1.0],
	"prop_clear_m": [0.0, 1.0], "seat_clear_m": [0.0, 1.0], "yaw_jitter_deg": [0.0, 90.0],
	"place_jitter_m": [0.0, 0.2], "height_jitter": [0.0, 0.2], "min_places": [0.0, 2000.0],
	"keep_clear_m": [0.0, 5.0], "path_width_m": [0.0, 3.0], "path_length_m": [0.0, 30.0],
}

## Why the file was refused, naming the field, or "".
var error: String = ""
var hip: float = 0.9
var thigh: float = 0.45
var sit_lift: float = 0.0
var role_dark_share: float = 1.0
## Paint names in file order; a piece's paint is its index here, `ROLE_PAINT` is `MAX_PAINTS`.
var paint_names: Array[String] = []
var paints: Array[Color] = []
## Each {"shape", "size": Vector3, "centre": Vector3, "part": index in PARTS, "paint": index}.
var pieces: Array[Dictionary] = []
var roles: Dictionary[String, Color] = {}
var other_role: Color = Color.GRAY
## Each role's chest badge (#2539).
var badges: HubTavernBadges = HubTavernBadges.new()
## Each {"position": Vector2 (x, z), "face": prop id, "seat": metres}.
var seats: Array[Dictionary] = []
## `standing` as read, numbers as floats, points as Vector2 and rects as Rect2.
var standing: Dictionary = {}
var min_places: int = 0
## How the full hall is drawn: the cap, the draw calls and the far stand-in.
var hall: HubTavernHallSpec = null


static func load_shipped(path: String = DEFAULT_FILE) -> HubTavernCrowdSpec:
	if not FileAccess.file_exists(path):
		var missing: HubTavernCrowdSpec = HubTavernCrowdSpec.new()
		missing.error = "no tavern crowd file at %s" % path
		return missing
	return parse(FileAccess.get_file_as_string(path))


static func parse(text: String) -> HubTavernCrowdSpec:
	var spec: HubTavernCrowdSpec = HubTavernCrowdSpec.new()
	var data: Variant = JSON.parse_string(text)
	if typeof(data) != TYPE_DICTIONARY:
		spec.error = "the tavern crowd file is not a JSON object"
		return spec
	spec.error = _unknown_or_missing(data, KEYS, "")
	if spec.error == "":
		spec.error = spec._read_figure(data["figure"])
	if spec.error == "":
		spec.error = spec._read_roles(data["roles"], data["other_role"])
	if spec.error == "":
		spec.error = spec.badges.read(data["badges"], spec)
	if spec.error == "":
		spec.error = spec._read_seats(data["seats"])
	if spec.error == "":
		spec.error = spec._read_standing(data["standing"])
	if spec.error == "":
		spec.error = MinerLook.check_number("min_places", data["min_places"], RANGES["min_places"])
		spec.min_places = int(data["min_places"]) if spec.error == "" else 0
	if spec.error == "":
		spec.hall = HubTavernHallSpec.new()
		spec.error = spec.hall.read(data["hall"], spec)
	return spec


## The colour a miner of `role` wears.
func role_color(role: String) -> Color:
	return roles.get(role, other_role)


## A figure's instance custom data for a miner of `role` on a seat `seat`
## metres high (0 standing): its role colour, and its seat with its badge's
## number (`HubTavernBadges.pack`).
func custom(role: String, seat: float) -> Color:
	return Color(role_color(role), HubTavernBadges.pack(seat, badges.number(role)))


func _read_figure(raw: Variant) -> String:
	var problem: String = _unknown_or_missing(raw, FIGURE_KEYS, "figure.")
	for key: String in ["hip_m", "thigh_m", "sit_lift_m", "role_dark_share"]:
		problem = problem if problem != "" else MinerLook.check_number("figure." + key, raw[key], RANGES[key])
	if problem != "":
		return problem
	hip = float(raw["hip_m"])
	thigh = float(raw["thigh_m"])
	sit_lift = float(raw["sit_lift_m"])
	role_dark_share = float(raw["role_dark_share"])
	if thigh >= hip:
		return "\"figure.thigh_m\" must be shorter than figure.hip_m, or the figure has no shins"
	if typeof(raw["paints"]) != TYPE_DICTIONARY or (raw["paints"] as Dictionary).size() > MAX_PAINTS:
		return "\"figure.paints\" must be an object of at most %d colours" % MAX_PAINTS
	for paint: Variant in raw["paints"]:
		var color: Variant = MinerLook.parse_color("figure.paints.%s" % paint, raw["paints"][paint])
		if color is String:
			return color
		if str(paint) == ROLE_PAINT or str(paint) == ROLE_DARK_PAINT:
			return "\"figure.paints\" may not name \"%s\": it is the miner's role colour" % paint
		paint_names.append(str(paint))
		paints.append(color)
	if typeof(raw["pieces"]) != TYPE_ARRAY or (raw["pieces"] as Array).is_empty() or (raw["pieces"] as Array).size() > MAX_PIECES:
		return "\"figure.pieces\" must be a list of 1 to %d pieces" % MAX_PIECES
	for i: int in (raw["pieces"] as Array).size():
		var read: Variant = piece(raw["pieces"][i], "figure.pieces[%d]." % i)
		if read is String:
			return read
		pieces.append(read)
	return ""


## One figure piece read from `raw`, or a String naming the field at fault.
func piece(raw: Variant, field: String) -> Variant:
	var problem: String = _unknown_or_missing(raw, PIECE_KEYS, field)
	if problem != "":
		return problem
	if not SHAPES.has(str(raw["shape"])):
		return "\"%sshape\" must be one of %s" % [field, SHAPES]
	if not PARTS.has(str(raw["part"])):
		return "\"%spart\" must be one of %s" % [field, PARTS]
	var paint: String = str(raw["paint"])
	if paint != ROLE_PAINT and paint != ROLE_DARK_PAINT and not paint_names.has(paint):
		return "\"%spaint\" is \"%s\", not one of figure.paints, \"%s\" or \"%s\"" % [field, paint, ROLE_PAINT,
			ROLE_DARK_PAINT]
	var size: Variant = _vector3(raw["size_m"], field + "size_m")
	if size is String:
		return size
	var centre: Variant = _vector3(raw["centre_m"], field + "centre_m")
	if centre is String:
		return centre
	return {"shape": str(raw["shape"]), "size": size, "centre": centre, "part": PARTS.find(str(raw["part"])),
		"paint": MAX_PAINTS if paint == ROLE_PAINT else ROLE_DARK if paint == ROLE_DARK_PAINT else paint_names.find(paint)}


func _read_roles(raw: Variant, other: Variant) -> String:
	if typeof(raw) != TYPE_DICTIONARY:
		return "\"roles\" must be an object of role id to colour"
	for role: Variant in raw:
		var color: Variant = MinerLook.parse_color("roles.%s" % role, raw[role])
		if color is String:
			return color
		roles[str(role)] = color
	var fallback: Variant = MinerLook.parse_color("other_role", other)
	if fallback is String:
		return fallback
	other_role = fallback
	return ""


func _read_seats(raw: Variant) -> String:
	if typeof(raw) != TYPE_ARRAY or (raw as Array).size() > MAX_SEATS:
		return "\"seats\" must be a list of at most %d seats" % MAX_SEATS
	for i: int in (raw as Array).size():
		var field: String = "seats[%d]." % i
		var problem: String = _unknown_or_missing(raw[i], SEAT_KEYS, field)
		problem = problem if problem != "" else MinerLook.check_number(field + "seat_m", raw[i]["seat_m"], RANGES["seat_m"])
		if problem != "":
			return problem
		var at: Variant = _point(raw[i]["position_m"], field + "position_m")
		if at is String:
			return at
		seats.append({"position": at, "face": str(raw[i]["face"]), "seat": float(raw[i]["seat_m"])})
	return ""


func _read_standing(raw: Variant) -> String:
	var problem: String = _unknown_or_missing(raw, STANDING_KEYS, "standing.")
	if problem != "":
		return problem
	for key: String in ["spacing_m", "edge_m", "prop_clear_m", "seat_clear_m", "yaw_jitter_deg", "place_jitter_m", "height_jitter",
			"keep_clear_m", "path_width_m", "path_length_m"]:
		problem = MinerLook.check_number("standing." + key, raw[key], RANGES[key])
		if problem != "":
			return problem
		standing[key] = float(raw[key])
	var from: Variant = _point(raw["from_m"], "standing.from_m")
	if from is String:
		return from
	standing["from"] = from
	if typeof(raw["gather_around"]) != TYPE_ARRAY or (raw["gather_around"] as Array).is_empty():
		return "\"standing.gather_around\" must be a list of prop ids"
	standing["gather_around"] = (raw["gather_around"] as Array).map(func(id: Variant) -> String: return str(id))
	if typeof(raw["stations_file"]) != TYPE_STRING or not str(raw["stations_file"]).begins_with("res://"):
		return "\"standing.stations_file\" must be a res:// path to the stations' places"
	standing["stations_file"] = str(raw["stations_file"])
	if typeof(raw["keep_off"]) != TYPE_ARRAY:
		return "\"standing.keep_off\" must be a list of prop or detail id prefixes"
	standing["keep_off"] = (raw["keep_off"] as Array).map(func(id: Variant) -> String: return str(id))
	if typeof(raw["areas"]) != TYPE_ARRAY or (raw["areas"] as Array).is_empty():
		return "\"standing.areas\" must be a list of floor areas"
	var areas: Array[Dictionary] = []
	for i: int in (raw["areas"] as Array).size():
		var field: String = "standing.areas[%d]." % i
		var entry: Variant = raw["areas"][i]
		if typeof(entry) != TYPE_DICTIONARY or not entry.has("floor_area") or not entry.has("fill"):
			return "\"%s\" must be {\"floor_area\", \"fill\"}" % field.trim_suffix(".")
		for key: Variant in entry:
			if not AREA_KEYS.has(str(key)):
				return "\"%s%s\" is not a key it knows" % [field, key]
		if not FILLS.has(str(entry["fill"])):
			return "\"%sfill\" must be one of %s" % [field, FILLS]
		var area: Dictionary = {"floor_area": str(entry["floor_area"]), "fill": str(entry["fill"]),
			"optional": entry.get("optional", false) == true}
		if entry.has("face_m"):
			var face: Variant = _point(entry["face_m"], field + "face_m")
			if face is String:
				return face
			area["face"] = face
		if entry.has("spacing_m"):
			problem = MinerLook.check_number(field + "spacing_m", entry["spacing_m"], RANGES["spacing_m"])
			if problem != "":
				return problem
			area["spacing"] = float(entry["spacing_m"])
		areas.append(area)
	standing["areas"] = areas
	return ""


static func _unknown_or_missing(raw: Variant, keys: Array[String], field: String) -> String:
	if typeof(raw) != TYPE_DICTIONARY:
		return "\"%s\" must be an object" % (field.trim_suffix(".") if field != "" else "top level")
	for key: Variant in raw:
		if not keys.has(str(key)):
			return "\"%s%s\" is not a key it knows" % [field, key]
	for key: String in keys:
		if not (raw as Dictionary).has(key):
			return "\"%s%s\" is missing" % [field, key]
	return ""


static func _vector3(raw: Variant, field: String) -> Variant:
	if typeof(raw) != TYPE_ARRAY or (raw as Array).size() != 3:
		return "\"%s\" must be [x, y, z]" % field
	var limits: Array = RANGES[field.get_slice(".", field.get_slice_count(".") - 1)]
	for value: Variant in raw:
		if MinerLook.check_number(field, value, limits) != "":
			return MinerLook.check_number(field, value, limits)
	return Vector3(float(raw[0]), float(raw[1]), float(raw[2]))


static func _point(raw: Variant, field: String) -> Variant:
	if typeof(raw) != TYPE_ARRAY or (raw as Array).size() != 2:
		return "\"%s\" must be [x, z]" % field
	for value: Variant in raw:
		if MinerLook.check_number(field, value, [-50.0, 50.0]) != "":
			return MinerLook.check_number(field, value, [-50.0, 50.0])
	return Vector2(float(raw[0]), float(raw[1]))
