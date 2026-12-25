extends RefCounted

## Station screens at a comfortable distance (#2232; CMF-8, CMF-1, CMF-11,
## ARC-3, CMF-6). The owner: "lower screen in terminal is to close to body
## need option to free move in and out of screen for free moving comforts and
## move further back for anchored movement". On presets 2 to 4 the pilot steps
## towards and away from a station's screens while he uses it, the station
## stays in use and nothing hops; his place is kept, so taking the station
## into use again does not pull him back. On preset 1 every station's place
## stands his eye at least the places file's distance from its lower screen.

const PLACES_TEST: GDScript = preload("res://tests/test_hub_places.gd")
const WALKING_TEST: GDScript = preload("res://tests/test_hub_walking.gd")
const FRAME: float = 1.0 / 72.0
const WALKING_PRESETS: Array[int] = [2, 3, 4]
const STATION: String = "launch"
const BACK: Dictionary = {"left_stick": Vector2(0.0, -1.0)}
const AHEAD: Dictionary = {"left_stick": Vector2(0.0, 1.0)}


## The room opened with `STATION` in use at its place, on preset `number`.
static func _using(number: int) -> Array:
	var opened: Array = PLACES_TEST._open_placed()
	var stations: HubStations = opened[1]
	var hop: HubHop = opened[2]
	hop.open_at(STATION)
	stations.highlighted = stations.ids.find(STATION)
	stations.in_use = STATION
	var walking: HubWalking = WALKING_TEST._walking(number)
	WALKING_TEST._frames(walking, hop, stations, {}, 2)
	return opened + [walking]


static func _spot(hop: HubHop, id: String) -> Vector2:
	return hop.places.places[hop.places.index_of(id)]["spot"]


func test_stepping_back_and_in_keeps_the_station_in_use_without_a_hop() -> String:
	for number: int in WALKING_PRESETS:
		var opened: Array = _using(number)
		var room: HubRoom = opened[0]
		var stations: HubStations = opened[1]
		var hop: HubHop = opened[2]
		var walking: HubWalking = opened[3]
		var spot: Vector2 = _spot(hop, STATION)
		var problem: String = ""
		var cover: float = WALKING_TEST._frames(walking, hop, stations, BACK, 15)
		var back_m: float = hop.walk.position.distance_to(spot)
		if back_m < 0.2:
			problem = "preset %d: stepping back moved %.2f m" % [number, back_m]
		cover = maxf(cover, WALKING_TEST._frames(walking, hop, stations, AHEAD, 8))
		var in_m: float = hop.walk.position.distance_to(spot)
		if problem == "" and in_m >= back_m - 0.1:
			problem = "preset %d: stepping in moved from %.2f m to %.2f m" % [number, back_m, in_m]
		elif problem == "" and stations.in_use != STATION:
			problem = "preset %d: stepping left the station (in use: \"%s\")" % [number, stations.in_use]
		elif problem == "" and (cover > 0.0 or hop.hopping()):
			problem = "preset %d: stepping hopped (cover %.2f)" % [number, cover]
		elif problem == "" and not hop.eye().is_equal_approx(hop.walk.eye()):
			problem = "preset %d: the eye is not where the pilot stepped" % number
		elif problem == "" and absf(angle_difference(deg_to_rad(hop.walk.facing_deg),
				deg_to_rad(float(hop.places.places[hop.at]["facing_deg"])))) > 0.001:
			problem = "preset %d: stepping turned the pilot to %.1f degrees" % [number, hop.walk.facing_deg]
		room.free()
		if problem != "":
			return problem
	return ""


func test_the_place_he_chose_is_kept_when_he_takes_the_station_again() -> String:
	var opened: Array = _using(3)
	var room: HubRoom = opened[0]
	var stations: HubStations = opened[1]
	var hop: HubHop = opened[2]
	var walking: HubWalking = opened[3]
	WALKING_TEST._frames(walking, hop, stations, BACK, 15)
	var chosen: Vector2 = hop.walk.position
	stations.in_use = ""  # He leaves the station, then takes it again where he stands.
	var cover: float = WALKING_TEST._frames(walking, hop, stations, {}, 5)
	stations.in_use = STATION
	cover = maxf(cover, WALKING_TEST._frames(walking, hop, stations, {}, 120))
	var problem: String = ""
	if cover > 0.0 or hop.hopping():
		problem = "taking it again hopped (cover %.2f)" % cover
	elif not hop.walk.position.is_equal_approx(chosen):
		problem = "taking it again moved him from %s to %s" % [chosen, hop.walk.position]
	if problem == "":
		# From another station's place, a hop to it stands him where he chose.
		stations.in_use = ""
		hop.open_at("crew")
		WALKING_TEST._frames(walking, hop, stations, {}, 2)
		stations.in_use = STATION
		cover = WALKING_TEST._frames(walking, hop, stations, {}, 200)
		if cover < 1.0 or hop.hopping():
			problem = "from the Crew place no full hop (most cover %.2f)" % cover
		elif hop.walk.position.distance_to(chosen) > 0.01:
			problem = "the hop stood him at %s, not where he chose %s" % [hop.walk.position, chosen]
	room.free()
	return problem


func test_stepping_back_stops_at_the_reach() -> String:
	var opened: Array = _using(4)
	var room: HubRoom = opened[0]
	var stations: HubStations = opened[1]
	var hop: HubHop = opened[2]
	var walking: HubWalking = opened[3]
	WALKING_TEST._frames(walking, hop, stations, BACK, 300)
	var out_m: float = hop.walk.position.distance_to(_spot(hop, STATION))
	var problem: String = "" if out_m <= hop.walk.settings.use_reach + 0.001 and stations.in_use == STATION \
			else "after a long step back he is %.2f m from the spot, the reach is %.2f" % [out_m, hop.walk.settings.use_reach]
	room.free()
	return problem


func test_a_hop_on_preset_1_ignores_the_walk_stick_while_in_use() -> String:
	var opened: Array = _using(1)
	var room: HubRoom = opened[0]
	var stations: HubStations = opened[1]
	var hop: HubHop = opened[2]
	var walking: HubWalking = opened[3]
	var before: Transform3D = hop.eye()
	WALKING_TEST._frames(walking, hop, stations, BACK, 30)
	var problem: String = "" if hop.eye().is_equal_approx(before) and not hop.walking \
			else "preset 1 moved the view while a station was in use"
	room.free()
	return problem


func test_every_place_stands_the_eye_back_from_the_lower_screen() -> String:
	var places: HubPlaces = PLACES_TEST._shipped()
	if places.error != "":
		return places.error
	if places.lower_screen_min < 0.9:
		return "the places file asks only %.2f m from the lower screen" % places.lower_screen_min
	var opened: Array = PLACES_TEST._open_placed()
	var room: HubRoom = opened[0]
	var hop: HubHop = opened[2]
	var problem: String = ""
	for i: int in places.places.size():
		var id: String = places.places[i]["station"]
		var screen: Node3D = room.get_node_or_null("Station_%s/Screen" % id) as Node3D
		if screen == null and not id in [HubDoorPanel.STATION, HubFitBay.STATION]:
			problem = "%s has no screen" % id
			break
		# The launch station's point is on the hangar door's wall itself (#2753).
		var at_screen: Vector3 = room.get_node("Station_%s" % id).transform * (screen.position if screen != null else Vector3.ZERO)
		var distance: float = hop.places.eye(i).origin.distance_to(at_screen)
		if distance < places.lower_screen_min - 0.001:
			problem = "at %s's place the lower screen is %.2f m from the eye, under %.2f" % [
				id, distance, places.lower_screen_min]
			break
		if not is_equal_approx(distance, places.screen_distance(i)):
			problem = "%s: the room's screen is %.3f m away, the places say %.3f" % [id, distance, places.screen_distance(i)]
			break
	room.free()
	return problem


func test_a_place_too_near_its_screen_or_a_bad_distance_is_refused() -> String:
	var spec: HubRoomSpec = HubRoomSpec.load_shipped()
	var near: Dictionary = PLACES_TEST._file()
	near["places"][0]["spot_m"] = [2.5, -0.9]  # 0.45 m in plan from the Workbench's console.
	var read: HubPlaces = HubPlaces.parse(JSON.stringify(near), spec)
	if not read.error.begins_with("places[0]: the screen is"):
		return "a place too near its screen was read: \"%s\"" % read.error
	for bad: Variant in [0.1, 3.0, "far"]:
		var data: Dictionary = PLACES_TEST._file()
		data["lower_screen_min_m"] = bad
		read = HubPlaces.parse(JSON.stringify(data), spec)
		if not read.error.begins_with("\"lower_screen_min_m\" must be"):
			return "lower_screen_min_m %s was read: \"%s\"" % [bad, read.error]
	var reach: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(BaseWalkSettings.DEFAULT_FILE))
	reach["use_reach_m"] = 0.2
	var settings: BaseWalkSettings = BaseWalkSettings.parse(JSON.stringify(reach))
	if settings.error == "":
		return "a use reach under the near distance was read"
	return ""
