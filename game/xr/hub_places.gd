class_name HubPlaces
extends RefCounted

## Where each home base station stands in the room and where the pilot stands
## to use it (#1772, part 5 of #1757; CMF-8, CRW-2, ARC-4), read from
## `DEFAULT_FILE`:
##
##     {"places": [{"station": a station id of the room, "at": the room prop it
##       stands by, "spot_m": [x, z] where the pilot stands, "facing_deg": the
##       way the pilot faces there (0 is the seat's straight ahead, -z; positive
##       turns left), "console_m": [x, z] where the station's console stands; a
##       station on a prop (`HubRoomWallStation`, #2753) has none}],
##      "lower_screen_min_m": the least distance from the pilot's eye at a
##       place to its station's screen (#2232), optional,
##      "log_billboard_spot_m": [x, z] where the Logbook billboard is read from
##       (#2529), optional,
##      "stand": the place without a station (`HubStand`, #3004), optional,
##      "arrival": {"station": whose place the pilot comes to from another base,
##       "facing_deg": the way he faces then} (#3294), optional}
##
## Room space, as `HubRoom`: the seated eye is the origin. Every station of the
## room has one place, in the order the stick hops through them. A spot must
## lie on the room's walkable floor (`HubRoomFloor`), and the console within
## reach in front of it, so the station there is the one the pilot faces. The
## pilot's eye at a place keeps the seat's height: only the plan moves.
##
## The station's screen sits low, under the eye (the owner on #2215: "lower
## screen in terminal is to close to body"), so every place must stand its eye
## at least `lower_screen_min_m` from the screen's centre, or the file is
## refused. On preset 1 the place is where a hop leaves the pilot for good, so
## this is the distance he reads the screen from (#2232, CMF-1).
##
## Presentation only (ARC-3, MP-2): placing moves the room's station nodes and
## the hop moves the room around the rig; no simulation, profile or fitting
## state is read or written.

const DEFAULT_FILE: String = "res://xr/hub_places.json"
const PLACE_KEYS: Array[String] = ["station", "at", "spot_m", "facing_deg", "console_m"]
const FILE_KEYS: Array[String] = ["places", "lower_screen_min_m", "log_billboard_spot_m", "stand", "arrival"]
const BILLBOARD_KEY: String = "log_billboard_spot_m"
## The range `lower_screen_min_m` must lie in, metres.
const LOWER_SCREEN_RANGE_M: Vector2 = Vector2(0.3, 1.5)
## How far in front of the spot a console may stand, metres.
const REACH_M: Vector2 = Vector2(0.3, 1.2)
## How far off the facing a console may stand, degrees.
const MAX_OFF_FACING_DEG: float = 30.0
## Stations at places no longer come towards the eye (#1772): the pilot stands
## at the console instead. They still grow in place as the look file says.
const SCREEN_FORWARD_M: float = 0.0
## How large the station in use grows at its place. The places stand the eye
## about a metre from the screen (`lower_screen_min_m`, #2232), a fifth further
## than before, so the screen grows more than the look's 1.8 for the seat and
## its rows still read at the look's `min_text_deg`.
const SCREEN_FOCUS_SCALE: float = 2.1

## [{"station", "at", "spot": Vector2, "facing_deg": float, "console": Vector2,
## "screen_y": the screen's height from the room spec, "on_wall": whether the
## station is on a prop and so has no console, "room": the floor area's room
## the spot is in}], in hop order.
var places: Array[Dictionary] = []
## The least eye-to-screen distance at a place, metres; 0 when the file sets none.
var lower_screen_min: float = 0.0
## Where the Logbook billboard is read from, on the floor but at no station's
## place: the Logbook lost its station (#2529) and the billboard's letters are
## still judged from where its console's place stood. A walking preset can
## stand there; preset 1 cannot. `has_billboard_spot` is false without it.
var billboard_spot: Vector2 = Vector2.ZERO
var has_billboard_spot: bool = false
## The place without a station, or null. Its index is the one after `places`.
var stand: HubStand = null
## The place the pilot comes to from another base and the way he faces there, his
## back to the hatch (#3294); -1 without one.
var arrival: int = -1
var arrival_facing_deg: float = 0.0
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
	if typeof(data) != TYPE_DICTIONARY or not (data as Dictionary).has("places") \
			or typeof(data["places"]) != TYPE_ARRAY \
			or (data as Dictionary).keys().any(func(key: Variant) -> bool: return not FILE_KEYS.has(key)):
		return _failed("the file must be {\"places\": [...]}, with \"lower_screen_min_m\", \"%s\", \"stand\" and \"arrival\" at most" % BILLBOARD_KEY)
	var props: Array[String] = []
	for prop: Dictionary in spec.props:
		props.append(str(prop["id"]))
	var read: HubPlaces = HubPlaces.new()
	if (data as Dictionary).has("lower_screen_min_m"):
		var least: Variant = data["lower_screen_min_m"]
		if (typeof(least) != TYPE_FLOAT and typeof(least) != TYPE_INT) \
				or float(least) < LOWER_SCREEN_RANGE_M.x or float(least) > LOWER_SCREEN_RANGE_M.y:
			return _failed("\"lower_screen_min_m\" must be a number within %.1f..%.1f" % [
				LOWER_SCREEN_RANGE_M.x, LOWER_SCREEN_RANGE_M.y])
		read.lower_screen_min = float(least)
	if (data as Dictionary).has(BILLBOARD_KEY):
		if not HubRoomValues.is_vector(data[BILLBOARD_KEY], 2, -60.0, 60.0) \
				or not on_floor(Vector2(float(data[BILLBOARD_KEY][0]), float(data[BILLBOARD_KEY][1])), spec):
			return _failed("\"%s\" must be [x, z] on the room's walkable floor" % BILLBOARD_KEY)
		read.billboard_spot = Vector2(float(data[BILLBOARD_KEY][0]), float(data[BILLBOARD_KEY][1]))
		read.has_billboard_spot = true
	if (data as Dictionary).has("stand"):
		read.stand = HubStand.read(data["stand"], spec)
		if read.stand.error != "":
			return _failed(read.stand.error)
	for i: int in (data["places"] as Array).size():
		var place: Variant = _place(data["places"][i], "places[%d]" % i, spec, props, read.places)
		if typeof(place) == TYPE_STRING:
			return _failed(place)
		read.places.append(place)
		var distance: float = read.screen_distance(i)
		if distance < read.lower_screen_min:
			return _failed("places[%d]: the screen is %.2f m from the eye, under \"lower_screen_min_m\" %.2f" % [
				i, distance, read.lower_screen_min])
	for station: Dictionary in spec.stations:
		if read.index_of(station["id"]) < 0:
			return _failed("station \"%s\" has no place" % station["id"])
	if (data as Dictionary).has("arrival"):
		var comes: Variant = data["arrival"]
		if typeof(comes) != TYPE_DICTIONARY or read.order().find(str(comes.get("station", ""))) < 0 \
				or not typeof(comes.get("facing_deg")) in [TYPE_FLOAT, TYPE_INT] or absf(float(comes["facing_deg"])) > 180.0:
			return _failed("\"arrival\" must be {\"station\": one with a place, \"facing_deg\": within -180..180}")
		read.arrival = read.order().find(str(comes["station"]))
		read.arrival_facing_deg = float(comes["facing_deg"])
	return read


## The station ids in hop order.
func order() -> Array[String]:
	var ids: Array[String] = []
	for place: Dictionary in places:
		ids.append(place["station"])
	return ids


## The eye where the Logbook billboard is read (room space, the seat's eye
## height); the seat's eye when the file names no spot.
func billboard_eye() -> Vector3:
	return Vector3(billboard_spot.x, 0.0, billboard_spot.y)


## The place of station `id`, or of the stand, in hop order; or -1.
func index_of(id: String) -> int:
	for i: int in places.size():
		if places[i]["station"] == id:
			return i
	return places.size() if stand != null and stand.id == id else -1


## The pilot's eye at place `index` in room space: on the spot at the seat's
## eye height (the room's origin plane), turned to the place's facing.
func eye(index: int) -> Transform3D:
	if stand != null and index == places.size():
		return stand.eye()
	if index < 0 or index >= places.size():
		return Transform3D.IDENTITY
	var spot: Vector2 = places[index]["spot"]
	return Transform3D(Basis(Vector3.UP, deg_to_rad(float(places[index]["facing_deg"]))), Vector3(spot.x, 0.0, spot.y))


## The pilot's eye as he comes from another base: on the arrival's spot, facing in.
func arrival_eye() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, deg_to_rad(arrival_facing_deg)), eye(arrival).origin)


## The distance from the pilot's eye at place `index` to the centre of its
## station's screen, metres; 0 for an unknown index.
func screen_distance(index: int) -> float:
	if index < 0 or index >= places.size():
		return 0.0
	var console: Vector2 = places[index]["console"]
	return eye(index).origin.distance_to(Vector3(console.x, float(places[index]["screen_y"]), console.y))


## Stands each station of `room` at its console, its screen's height kept and
## its face turned to the place's spot, as `HubRoomParts.station` turns it to
## the seat. Call before the stations hang their screens on the room.
func place_stations(room: HubRoom) -> void:
	for place: Dictionary in places:
		var node: Node3D = room.get_node_or_null("Station_%s" % place["station"]) as Node3D
		if node == null or place["on_wall"]:
			continue
		var console: Vector2 = place["console"]
		var spot: Vector2 = place["spot"]
		node.position = Vector3(console.x, node.position.y, console.y)
		var to_spot: Vector3 = Vector3(spot.x - console.x, 0.0, spot.y - console.y)
		node.basis = Basis.looking_at(-to_spot)  # Its back to the spot, so +z faces the pilot.


## The screen look `looks` with no station coming towards the eye, and the
## one in use growing to `SCREEN_FOCUS_SCALE`.
static func screen_look(looks: Dictionary = HubScreenLook.load_file()) -> Dictionary:
	var kept: Dictionary = looks.duplicate()
	kept["focus_forward_m"] = SCREEN_FORWARD_M
	kept["focus_scale"] = maxf(SCREEN_FOCUS_SCALE, float(looks.get("focus_scale", 1.0)))
	return kept


static func _place(raw: Variant, field: String, spec: HubRoomSpec, props: Array[String],
		seen: Array[Dictionary]) -> Variant:
	if typeof(raw) != TYPE_DICTIONARY:
		return "%s must be an object" % field
	for key: Variant in raw:
		if not PLACE_KEYS.has(key):
			return "%s: unknown key \"%s\"" % [field, str(key)]
	var station: String = str(raw.get("station", ""))
	var screen_y: float = 0.0
	var on_wall: bool = false
	var console: Vector2 = Vector2.ZERO
	for each: Dictionary in spec.stations:
		if each["id"] == station:
			var stands: Vector3 = each["position"]
			screen_y = stands.y
			on_wall = HubRoomWallStation.is_on(each)
			console = Vector2(stands.x, stands.z)
	if not spec.stations.any(func(each: Dictionary) -> bool: return each["id"] == station) \
			or seen.any(func(each: Dictionary) -> bool: return each["station"] == station):
		return "%s: \"station\" must be one of the room's stations, each once" % field
	if not props.has(str(raw.get("at", ""))):
		return "%s: \"at\" must be one of the room's props" % field
	if on_wall and raw.has("console_m"):
		return "%s: \"console_m\" is for a station with a console; %s is on a prop" % [field, station]
	if not HubRoomValues.is_vector(raw.get("spot_m"), 2, -60.0, 60.0) \
			or (not on_wall and not HubRoomValues.is_vector(raw.get("console_m"), 2, -60.0, 60.0)):
		return "%s: \"spot_m\" and \"console_m\" must be [x, z]" % field
	var facing: Variant = raw.get("facing_deg")
	if (typeof(facing) != TYPE_FLOAT and typeof(facing) != TYPE_INT) or absf(float(facing)) > 180.0:
		return "%s: \"facing_deg\" must be a number within -180..180" % field
	var spot: Vector2 = Vector2(float(raw["spot_m"][0]), float(raw["spot_m"][1]))
	if not on_wall:
		console = Vector2(float(raw["console_m"][0]), float(raw["console_m"][1]))
	if not on_floor(spot, spec):
		return "%s: \"spot_m\" is not on the room's walkable floor" % field
	var reach: float = spot.distance_to(console)
	if reach < REACH_M.x or reach > REACH_M.y:
		return "%s: the console is %.2f m from the spot, not %.1f..%.1f" % [field, reach, REACH_M.x, REACH_M.y]
	var ahead: Vector3 = Basis(Vector3.UP, deg_to_rad(float(facing))) * Vector3.FORWARD
	var off: float = rad_to_deg(Vector2(ahead.x, ahead.z).angle_to(console - spot))
	if absf(off) > MAX_OFF_FACING_DEG:
		return "%s: the console is %.0f degrees off the facing" % [field, off]
	return {"station": station, "at": str(raw["at"]), "spot": spot, "facing_deg": float(facing), "console": console,
		"screen_y": screen_y, "on_wall": on_wall, "room": room_of(spot, spec)}


## True when `at` (plan x, z) lies on one of `spec`'s floor areas.
static func on_floor(at: Vector2, spec: HubRoomSpec) -> bool:
	return room_of(at, spec) != ""


## The room (`HubRoomFloor`) whose floor `at` (plan x, z) lies on, or "".
static func room_of(at: Vector2, spec: HubRoomSpec) -> String:
	for area: Dictionary in spec.floor_areas:
		if (area["rect"] as Rect2).has_point(at):
			return str(area["room"])
	return ""


static func _failed(problem: String) -> HubPlaces:
	var failed: HubPlaces = HubPlaces.new()
	failed.error = problem
	return failed
