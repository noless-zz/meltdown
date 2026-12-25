extends RefCounted

## The home base stations' places and the hops between them (#1772, part 5 of
## #1757; CMF-3, CMF-8, CRW-2, ARC-3, MP-2): every station has one place by
## the prop the issue names, its spot on the room's walkable floor and its
## console in front of it; a faulty places file is refused with the field
## named; a hop never moves the view without a full cover and never turns it
## smoothly; the stick hops in the places' order; the station at the pilot's
## spot does not come towards the eye, and its words read from the spot.
## The Logbook has no station since #2529: no place is its, and the billboard
## keeps a reading spot of its own on the floor.

const STATIONS_TEST: GDScript = preload("res://tests/test_hub_stations.gd")
const FRAME: float = 1.0 / 72.0
## The prop each station stands by, as #1772 names them.
const BY: Dictionary[String, String] = {"craft": "workbench_bench",
	"launch": "hangar_door", "fit": "cradle_pad", "crew": "tavern_bar"}
## The anchor no station stands by since the Logbook's station went (#2529).
const BILLBOARD_ANCHOR: String = "log_billboard"
## The way into the tavern: the Crew's place is inside, at the bar (#3065).
const DOORWAY_ANCHOR: String = "tavern_doorway"


static func _shipped() -> HubPlaces:
	return HubPlaces.load_for(HubRoomSpec.load_shipped())


static func _file() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(HubPlaces.DEFAULT_FILE))


## The room with its stations at their places and the stations opened in hop order.
static func _open_placed() -> Array:
	var room: HubRoom = HubRoom.new()
	var hop: HubHop = HubHop.for_room(room)
	var stations: HubStations = HubStations.new(room, HubPanelLook.load_file(), HubPlaces.screen_look())
	room.add_child(stations)
	stations.open(STATIONS_TEST._hub(STATIONS_TEST._rich_profile()))
	hop.open(stations)
	stations.update({})
	return [room, stations, hop]


func test_every_station_has_one_place_by_its_prop_on_the_floor() -> String:
	var spec: HubRoomSpec = HubRoomSpec.load_shipped()
	var places: HubPlaces = _shipped()
	if places.error != "":
		return "the shipped places are refused: %s" % places.error
	if places.places.size() != spec.stations.size():
		return "%d places for %d stations" % [places.places.size(), spec.stations.size()]
	for place: Dictionary in places.places:
		if BY.has(place["station"]) and place["at"] != BY[place["station"]]:
			return "%s stands by %s, not %s" % [place["station"], place["at"], BY[place["station"]]]
		if not HubPlaces.on_floor(place["spot"], spec):
			return "%s's spot %s is off the floor" % [place["station"], place["spot"]]
	for id: String in HubRoomPlaces.ANCHOR_IDS:
		if not id in [BILLBOARD_ANCHOR, DOORWAY_ANCHOR] and not places.places.any(func(place: Dictionary) -> bool: return place["at"] == id):
			return "no station stands by %s" % id
	if places.order().has("logbook") or places.places.any(func(place: Dictionary) -> bool: return place["at"] == BILLBOARD_ANCHOR):
		return "a station still stands by the Logbook billboard: %s" % [places.order()]
	if not places.has_billboard_spot or not HubPlaces.on_floor(places.billboard_spot, spec):
		return "the billboard has no reading spot on the floor"
	return ""


func test_a_faulty_billboard_spot_is_refused_and_none_is_allowed() -> String:
	var spec: HubRoomSpec = HubRoomSpec.load_shipped()
	for bad: Variant in [[0.0, 3.0], [1.0], "here"]:
		var data: Dictionary = _file()
		data[HubPlaces.BILLBOARD_KEY] = bad
		var read: HubPlaces = HubPlaces.parse(JSON.stringify(data), spec)
		if not read.error.begins_with("\"%s\"" % HubPlaces.BILLBOARD_KEY):
			return "%s = %s: \"%s\"" % [HubPlaces.BILLBOARD_KEY, bad, read.error]
	var without: Dictionary = _file()
	without.erase(HubPlaces.BILLBOARD_KEY)
	var plain: HubPlaces = HubPlaces.parse(JSON.stringify(without), spec)
	if plain.error != "" or plain.has_billboard_spot:
		return "a file without a reading spot gave \"%s\", spot %s" % [plain.error, plain.has_billboard_spot]
	return ""


func test_a_faulty_place_is_refused_with_its_field() -> String:
	var spec: HubRoomSpec = HubRoomSpec.load_shipped()
	var cases: Array[Array] = [
		["spot_m", [0.0, 3.0], "places[0]: \"spot_m\" is not on"],
		["console_m", [-1.8, 0.7], "places[0]: the console is"],
		["at", "workbench_benhc", "places[0]: \"at\""],
		["station", "hangar", "places[0]: \"station\""],
		["facing_deg", 270.0, "places[0]: \"facing_deg\""],
		["height_m", 1.0, "places[0]: unknown key \"height_m\""],
	]
	for case: Array in cases:
		var data: Dictionary = _file()
		data["places"][0][case[0]] = case[1]
		var read: HubPlaces = HubPlaces.parse(JSON.stringify(data), spec)
		if not read.error.begins_with(case[2]):
			return "%s = %s: \"%s\", expected \"%s...\"" % [case[0], case[1], read.error, case[2]]
	var short: Dictionary = _file()
	(short["places"] as Array).pop_back()
	if not HubPlaces.parse(JSON.stringify(short), spec).error.contains("has no place"):
		return "a station without a place was not refused"
	return ""


func test_a_rejected_file_leaves_the_stations_at_the_seat() -> String:
	var room: HubRoom = HubRoom.new()
	var before: Dictionary[String, Vector3] = room.station_points()
	var read: HubPlaces = HubPlaces.parse("{\"places\": []}", room.spec)
	var problem: String = "" if read.error != "" else "an empty places list was read"
	if problem == "" and room.station_points() != before:
		problem = "a rejected file moved the stations"
	room.free()
	return problem


func test_each_console_faces_its_spot_within_reach() -> String:
	var room: HubRoom = HubRoom.new()
	var hop: HubHop = HubHop.for_room(room)
	var problem: String = "" if hop != null else "the shipped places were refused"
	for i: int in (hop.places.places.size() if hop != null else 0):
		var id: String = hop.places.places[i]["station"]
		var node: Node3D = room.get_node("Station_%s" % id) as Node3D
		var eye: Transform3D = hop.places.eye(i)
		var at_eye: Vector3 = eye.affine_inverse() * node.position
		var faces: Vector3 = node.basis.z  # The face is the station's +z.
		var to_eye: Vector3 = (eye.origin - node.position) * Vector3(1.0, 0.0, 1.0)
		if problem == "" and (at_eye.z >= 0.0 or faces.angle_to(to_eye.normalized()) > deg_to_rad(1.0)):
			problem = "%s's console is not in front of its spot, face to it (%s)" % [id, at_eye]
		if problem == "" and not is_equal_approx(node.position.y, room.spec.stations.filter(
				func(each: Dictionary) -> bool: return each["id"] == id)[0]["position"].y):
			problem = "%s's screen changed height" % id
	room.free()
	return problem


func test_a_hop_moves_the_view_only_under_a_full_cover() -> String:
	var hop: HubHop = HubHop.new(_shipped())
	hop.open_at("crew")
	var seen: Transform3D = hop.eye()
	var covers: Array[float] = []
	for id: String in ["craft", "launch", "crew"]:
		hop.go_to(id)
		for frame: int in 200:
			var cover: float = hop.advance(FRAME)
			covers.append(cover)
			if hop.eye() != seen and cover < 1.0:
				return "the view moved to %s under a cover of %.2f" % [id, cover]
			if hop.eye() != seen and hop.eye().basis != seen.basis and cover < 1.0:
				return "the view turned without a full cover"
			seen = hop.eye()
		if hop.hopping() or hop.places.places[hop.at]["station"] != id or hop.cover() != 0.0:
			return "the hop to %s did not end there clear" % id
	if covers.max() != 1.0 or covers.min() != 0.0:
		return "the cover never went full and clear: %.2f..%.2f" % [covers.min(), covers.max()]
	return ""


func test_a_choice_during_a_hop_is_the_next_hop() -> String:
	var hop: HubHop = HubHop.new(_shipped())
	hop.open_at("crew")
	hop.go_to("craft")
	hop.advance(FRAME)
	hop.go_to("fit")
	for frame: int in 300:
		hop.advance(FRAME)
	return "" if hop.places.places[hop.at]["station"] == "fit" and not hop.hopping() else \
		"after choosing the bay mid-hop the view is at %s" % hop.places.places[hop.at]["station"]


func test_the_stick_hops_in_the_order_of_the_places() -> String:
	var opened: Array = _open_placed()
	var stations: HubStations = opened[1]
	var hop: HubHop = opened[2]
	var order: Array[String] = hop.places.order()
	var problem: String = "" if stations.ids == order else "the stick steps %s, the places are %s" % [stations.ids, order]
	for i: int in order.size():
		if problem != "":
			break
		STATIONS_TEST._tap(stations, DevMenuModel.RIGHT)
		for frame: int in 200:
			hop.follow(stations, FRAME)
		var wanted: String = order[(i + 1) % order.size()]
		if hop.places.places[hop.at]["station"] != wanted or stations.highlighted_id() != wanted:
			problem = "hop %d is at %s, expected %s" % [i + 1, hop.places.places[hop.at]["station"], wanted]
	(opened[0] as HubRoom).free()
	return problem


func test_the_station_at_the_spot_stays_put_and_reads_from_it() -> String:
	var opened: Array = _open_placed()
	var room: HubRoom = opened[0]
	var stations: HubStations = opened[1]
	var hop: HubHop = opened[2]
	var look: Dictionary = HubScreenLook.load_file()
	var eye_frame: Node3D = Node3D.new()  # The pilot's eye at the place is this node's origin.
	eye_frame.add_child(room)
	var problem: String = ""
	for id: String in stations.ids:
		if stations.screen(id) == null:
			continue  # The hangar door's wall: `test_hub_door_wall.gd` reads it from its place.
		STATIONS_TEST._use(stations, id)
		hop.open_at(id)
		room.transform = hop.eye().affine_inverse()
		var screen: HubStationScreen = stations.screen(id)
		var rest: Vector3 = screen.position
		stations.advance(HubStations.SETTLE_SECONDS)
		if screen.position != rest:
			problem = "the %s screen came %.2f m towards the eye" % [id, screen.position.distance_to(rest)]
		for sized: Dictionary in HubScreenMeasure.label_sizes(screen, eye_frame, look["cap_height_ratio"],
				look["vertical_fov_deg"], look["eye_height_px"]):
			if problem == "" and (float(sized["deg"]) < float(look["min_text_deg"]) or float(sized["px"]) < float(look["min_text_px"])):
				problem = "\"%s\" on %s is %.2f deg, %.1f px from the spot" % [sized["text"], id, sized["deg"], sized["px"]]
		if problem != "":
			break
	eye_frame.free()
	return problem


func test_hopping_writes_no_simulation_state() -> String:
	var opened: Array = _open_placed()
	var stations: HubStations = opened[1]
	var hop: HubHop = opened[2]
	var before: String = JSON.stringify(stations.hub.call("lines"))
	STATIONS_TEST._tap(stations, DevMenuModel.RIGHT)
	for frame: int in 200:
		hop.follow(stations, FRAME)
	var problem: String = "" if stations.in_use == "" else "hopping took %s into use" % stations.in_use
	if problem == "" and JSON.stringify(stations.hub.call("lines")) != before:
		problem = "hopping changed the hub's pages"
	(opened[0] as HubRoom).free()
	return problem
