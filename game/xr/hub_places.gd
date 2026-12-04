class_name HubPlaces
extends RefCounted

## Where each home base station stands in the room and where the pilot stands
## to use it (#1772, part 5 of #1757; CMF-8, CRW-2, ARC-4), read from
## `DEFAULT_FILE`:
##
##     {"places": [{"station": a station id of the room, "at": the room prop it
##       stands by, "spot_m": [x, z] where the pilot stands, "facing_deg": the
##       way the pilot faces there (0 is the seat's straight ahead, -z; positive
##       turns left), "console_m": [x, z] where the station's console stands}]}
##
## Room space, as `HubRoom`: the seated eye is the origin. Every station of the
## room has one place, in the order the stick hops through them. A spot must
## lie on the room's walkable floor (`HubRoomFloor`), and the console within
## reach in front of it, so the station there is the one the pilot faces. The
## pilot's eye at a place keeps the seat's height: only the plan moves.
##
## Presentation only (ARC-3, MP-2): placing moves the room's station nodes and
## the hop moves the room around the rig; no simulation, profile or fitting
## state is read or written.

const DEFAULT_FILE: String = "res://xr/hub_places.json"
const PLACE_KEYS: Array[String] = ["station", "at", "spot_m", "facing_deg", "console_m"]
## How far in front of the spot a console may stand, metres.
const REACH_M: Vector2 = Vector2(0.3, 1.2)
## How far off the facing a console may stand, degrees.
const MAX_OFF_FACING_DEG: float = 30.0
## Stations at places no longer come towards the eye (#1772): the pilot stands
## at the console instead. They still grow in place as the look file says.
const SCREEN_FORWARD_M: float = 0.0

## [{"station", "at", "spot": Vector2, "facing_deg": float, "console": Vector2}], in hop order.
var places: Array[Dictionary] = []
## "" when the file was read; otherwise the first fault, naming the field.
var error: String = ""


## Reads `path` for the room `spec`; check `error`.
static func load_for(spec: HubRoomSpec, path: String = DEFAULT_FILE) -> HubPlaces:
	var text: String = FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""
	return parse(text, spec) if text != "" else _failed("%s not found" % path)


## The places in `text` for room `spec`; check `error`.
static func parse(text: String, spec: HubRoomSpec) -> HubPlaces:
	if spec == null or spec.error != "":
		return _failed("the room was not read")
	var data: Variant = JSON.parse_string(text)
	if typeof(data) != TYPE_DICTIONARY or (data as Dictionary).keys() != ["places"] \
			or typeof(data["places"]) != TYPE_ARRAY:
		return _failed("the file must be {\"places\": [...]}")
	var props: Array[String] = []
	for prop: Dictionary in spec.props:
		props.append(str(prop["id"]))
	var read: HubPlaces = HubPlaces.new()
	for i: int in (data["places"] as Array).size():
		var place: Variant = _place(data["places"][i], "places[%d]" % i, spec, props, read.places)
		if typeof(place) == TYPE_STRING:
			return _failed(place)
		read.places.append(place)
	for station: Dictionary in spec.stations:
		if read.index_of(station["id"]) < 0:
			return _failed("station \"%s\" has no place" % station["id"])
	return read


## The station ids in hop order.
func order() -> Array[String]:
	var ids: Array[String] = []
	for place: Dictionary in places:
		ids.append(place["station"])
	return ids


## The place of station `id` in hop order, or -1.
func index_of(id: String) -> int:
	for i: int in places.size():
		if places[i]["station"] == id:
			return i
	return -1


## The pilot's eye at place `index` in room space: on the spot at the seat's
## eye height (the room's origin plane), turned to the place's facing.
func eye(index: int) -> Transform3D:
	if index < 0 or index >= places.size():
		return Transform3D.IDENTITY
	var spot: Vector2 = places[index]["spot"]
	return Transform3D(Basis(Vector3.UP, deg_to_rad(float(places[index]["facing_deg"]))), Vector3(spot.x, 0.0, spot.y))


## Stands each station of `room` at its console, its screen's height kept and
## its face turned to the place's spot, as `HubRoomParts.station` turns it to
## the seat. Call before the stations hang their screens on the room.
func place_stations(room: HubRoom) -> void:
	for place: Dictionary in places:
		var node: Node3D = room.get_node_or_null("Station_%s" % place["station"]) as Node3D
		if node == null:
			continue
		var console: Vector2 = place["console"]
		var spot: Vector2 = place["spot"]
		node.position = Vector3(console.x, node.position.y, console.y)
		var to_spot: Vector3 = Vector3(spot.x - console.x, 0.0, spot.y - console.y)
		node.basis = Basis.looking_at(-to_spot)  # Its back to the spot, so +z faces the pilot.


## The screen look `looks` with no station coming towards the eye.
static func screen_look(looks: Dictionary = HubScreenLook.load_file()) -> Dictionary:
	var kept: Dictionary = looks.duplicate()
	kept["focus_forward_m"] = SCREEN_FORWARD_M
	return kept


static func _place(raw: Variant, field: String, spec: HubRoomSpec, props: Array[String],
		seen: Array[Dictionary]) -> Variant:
	if typeof(raw) != TYPE_DICTIONARY:
		return "%s must be an object" % field
	for key: Variant in raw:
		if not PLACE_KEYS.has(key):
			return "%s: unknown key \"%s\"" % [field, str(key)]
	var station: String = str(raw.get("station", ""))
	if not spec.stations.any(func(each: Dictionary) -> bool: return each["id"] == station) \
			or seen.any(func(each: Dictionary) -> bool: return each["station"] == station):
		return "%s: \"station\" must be one of the room's stations, each once" % field
	if not props.has(str(raw.get("at", ""))):
		return "%s: \"at\" must be one of the room's props" % field
	if not HubRoomValues.is_vector(raw.get("spot_m"), 2, -60.0, 60.0) \
			or not HubRoomValues.is_vector(raw.get("console_m"), 2, -60.0, 60.0):
		return "%s: \"spot_m\" and \"console_m\" must be [x, z]" % field
	var facing: Variant = raw.get("facing_deg")
	if (typeof(facing) != TYPE_FLOAT and typeof(facing) != TYPE_INT) or absf(float(facing)) > 180.0:
		return "%s: \"facing_deg\" must be a number within -180..180" % field
	var spot: Vector2 = Vector2(float(raw["spot_m"][0]), float(raw["spot_m"][1]))
	var console: Vector2 = Vector2(float(raw["console_m"][0]), float(raw["console_m"][1]))
	if not on_floor(spot, spec):
		return "%s: \"spot_m\" is not on the room's walkable floor" % field
	var reach: float = spot.distance_to(console)
	if reach < REACH_M.x or reach > REACH_M.y:
		return "%s: the console is %.2f m from the spot, not %.1f..%.1f" % [field, reach, REACH_M.x, REACH_M.y]
	var ahead: Vector3 = Basis(Vector3.UP, deg_to_rad(float(facing))) * Vector3.FORWARD
	var off: float = rad_to_deg(Vector2(ahead.x, ahead.z).angle_to(console - spot))
	if absf(off) > MAX_OFF_FACING_DEG:
		return "%s: the console is %.0f degrees off the facing" % [field, off]
	return {"station": station, "at": str(raw["at"]), "spot": spot, "facing_deg": float(facing), "console": console}


## True when `at` (plan x, z) lies on one of `spec`'s floor areas.
static func on_floor(at: Vector2, spec: HubRoomSpec) -> bool:
	for area: Dictionary in spec.floor_areas:
		if (area["rect"] as Rect2).has_point(at):
			return true
	return false


static func _failed(problem: String) -> HubPlaces:
	var failed: HubPlaces = HubPlaces.new()
	failed.error = problem
	return failed
