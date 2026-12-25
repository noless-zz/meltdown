extends RefCounted

## The home base's place without a station, inside the tavern (#3004; CRW-5,
## CRW-2, CMF-3, CMF-8): the stick and the aim lead there on preset 1 under a
## full cover and the stick leads back, its spot is clear of furniture, walls and
## walkers, enough miners of a full hall tell their stories from it, and the
## presets that walk never see it.

const STATIONS_TEST: GDScript = preload("res://tests/test_hub_stations.gd")
const PLACES_TEST: GDScript = preload("res://tests/test_hub_places.gd")
const STORIES_TEST: GDScript = preload("res://tests/test_hub_stories.gd")
const WALKING_TEST: GDScript = preload("res://tests/test_hub_walking.gd")
const FRAME: float = 1.0 / 72.0
const FULL_HALL: int = 1000
const LEAST_MINERS: int = 8
## How far to each side of straight ahead a seated pilot looks without turning round.
const AHEAD_DEG: float = 45.0
## Room round the pilot's eye: half a body and an arm's movement.
const BODY_CLEAR_M: float = 0.6


## The base with its stations, hops and the stand offered, as on preset 1.
static func _open() -> Array:
	var opened: Array = PLACES_TEST._open_placed()
	(opened[1] as HubStations).offer_stand((opened[2] as HubHop).places.stand)
	return opened


## Runs the hop until it is in; "" or how the view moved without a full cover.
static func _settle(stations: HubStations, hop: HubHop) -> String:
	var seen: Transform3D = hop.eye()
	for frame: int in 200:
		var cover: float = hop.follow(stations, FRAME)
		if hop.eye() != seen and cover < 1.0:
			return "the view moved under a cover of %.2f" % cover
		seen = hop.eye()
	return "" if not hop.hopping() else "the hop did not end"


func test_a_faulty_stand_is_refused_with_its_field() -> String:
	var spec: HubRoomSpec = HubRoomSpec.load_shipped()
	var cases: Array[Array] = [["id", "crew"], ["id", ""], ["label", ""], ["spot_m", [0.0, 3.0]], ["spot_m", "here"],
		["facing_deg", 270.0], ["sign_m", [0.0, 1.0]], ["sign_pixel_size", 1.0], ["console_m", [0.0, 0.0]]]
	for case: Array in cases:
		var data: Dictionary = PLACES_TEST._file()
		data["stand"][case[0]] = case[1]
		var read: HubPlaces = HubPlaces.parse(JSON.stringify(data), spec)
		if not read.error.begins_with("stand: ") or not read.error.contains(case[0]):
			return "%s = %s: \"%s\"" % [case[0], case[1], read.error]
	var without: Dictionary = PLACES_TEST._file()
	without.erase("stand")
	var plain: HubPlaces = HubPlaces.parse(JSON.stringify(without), spec)
	return "" if plain.error == "" and plain.stand == null else "a file without a stand gave \"%s\"" % plain.error


func test_the_stick_goes_round_through_the_stand_both_ways() -> String:
	var opened: Array = _open()
	var stations: HubStations = opened[1]
	var hop: HubHop = opened[2]
	var stand: HubStand = hop.places.stand
	var problem: String = ""
	STATIONS_TEST._tap(stations, DevMenuModel.LEFT)  # Back from the first station.
	problem = _settle(stations, hop)
	if problem == "" and (stations.chosen_id() != stand.id or stations.highlighted_id() != "" or hop.eye() != stand.eye()):
		problem = "stick left from the first station leads to %s at %s" % [stations.chosen_id(), hop.eye()]
	STATIONS_TEST._tap(stations, DevMenuModel.CONFIRM)
	if problem == "" and stations.in_use != "":
		problem = "A at the stand took %s into use" % stations.in_use
	STATIONS_TEST._tap(stations, DevMenuModel.LEFT)
	if problem == "":
		problem = _settle(stations, hop)
	if problem == "" and (stations.highlighted_id() != stations.ids[-1] or hop.at != stations.ids.size() - 1):
		problem = "stick left from the stand leads to %s" % stations.chosen_id()
	STATIONS_TEST._tap(stations, DevMenuModel.RIGHT)
	STATIONS_TEST._tap(stations, DevMenuModel.RIGHT)
	if problem == "":
		problem = _settle(stations, hop)
	if problem == "" and (stations.highlighted_id() != stations.ids[0] or hop.at != 0):
		problem = "stick right through the stand leads to %s" % stations.chosen_id()
	(opened[0] as HubRoom).free()
	return problem


func test_the_aim_chooses_it_by_its_sign_and_no_station_from_inside() -> String:
	var opened: Array = _open()
	var room: HubRoom = opened[0]
	var stations: HubStations = opened[1]
	var hop: HubHop = opened[2]
	var stand: HubStand = hop.places.stand
	var hand: Vector3 = Vector3(0.2, -0.35, -0.3)
	var problem: String = ""
	if stand.sign == null or stand.sign.text != stand.label or not stand.sign.visible:
		problem = "the stand has no sign to point at"
	elif stations.point(hand, stand.sign_at - hand) != stand.id or not stations.at_stand:
		problem = "pointing at the sign chose %s" % stations.chosen_id()
	if problem == "":
		problem = _settle(stations, hop)
	var inside: Vector3 = hop.eye() * hand
	for id: String in room.station_points():
		if problem == "" and (stations.point(inside, room.station_points()[id] - inside) != "" or not stations.at_stand):
			problem = "from the tavern the hand chose %s through the wall" % id
	room.free()
	return problem


func test_opening_the_base_again_starts_at_the_first_station() -> String:
	var opened: Array = _open()
	var stations: HubStations = opened[1]
	STATIONS_TEST._tap(stations, DevMenuModel.LEFT)
	stations.open(stations.hub)
	var problem: String = "" if stations.chosen_id() == stations.ids[0] else "the base opens at %s" % stations.chosen_id()
	(opened[0] as HubRoom).free()
	return problem


func test_a_walking_preset_has_no_stand_and_leaves_the_one_chosen() -> String:
	var opened: Array = _open()
	var stations: HubStations = opened[1]
	var hop: HubHop = opened[2]
	var stand: HubStand = hop.places.stand
	STATIONS_TEST._tap(stations, DevMenuModel.LEFT)
	var problem: String = _settle(stations, hop)
	var walking: HubWalking = WALKING_TEST._walking(3)
	if problem == "" and not walking.free_for(hop):
		problem = "preset 3 does not walk here; the test proves nothing"
	walking.step(hop, stations, FRAME, false)
	hop.follow(stations, FRAME)
	if problem == "" and (stations.at_stand or stand.offered or stand.sign.visible or stations.highlighted_id() == ""):
		problem = "on preset 3 the stand is still offered or chosen (%s)" % stations.chosen_id()
	if problem == "" and (hop.hopping() or not hop.eye().is_equal_approx(stand.eye())):
		problem = "changing the preset moved the pilot from the stand"
	if problem == "" and stations.point(Vector3.ZERO, stand.sign_at) == stand.id:
		problem = "on preset 3 the hand chooses the stand"
	walking.comfort.set_preset(1)
	walking.step(hop, stations, FRAME, false)
	if problem == "" and not stand.offered:
		problem = "back on preset 1 the stand is not offered"
	(opened[0] as HubRoom).free()
	return problem


func test_its_spot_is_clear_of_furniture_walls_miners_and_walkers() -> String:
	var crowd: HubTavernCrowdSpec = HubTavernCrowdSpec.load_shipped()
	var room: HubRoomSpec = HubRoomSpec.load_shipped()
	var spot: Vector2 = HubPlaces.load_for(room).stand.spot
	var inside: Rect2 = room.side_rooms[0]["rect"]
	if not inside.grow(-BODY_CLEAR_M).has_point(spot):
		return "%s is not %.1f m inside the tavern %s" % [spot, BODY_CLEAR_M, inside]
	for piece: Dictionary in room.props + room.details:
		var away: float = HubTavernPlaces.nearest(HubTavernPlaces.footprint(piece), spot).distance_to(spot)
		if away < BODY_CLEAR_M:
			return "%s is %.2f m from the spot" % [piece["id"], away]
	var kept: Dictionary = HubTavernKeepClear.areas(crowd, room)
	if not (kept["points"] as Array[Vector2]).has(spot):
		return "nothing keeps the miners off the spot"
	var places: Array = HubTavernPlaces.plan(crowd, room)
	if places.size() < FULL_HALL:
		return "the hall holds %d miners with the spot kept clear" % places.size()
	for place: Dictionary in places:
		var at: Vector2 = Vector2(place["position"].x, place["position"].z)
		if at.distance_to(spot) < float(crowd.standing["keep_clear_m"]):
			return "a miner at %s is %.2f m from the pilot" % [at, at.distance_to(spot)]
	var made: HubRoom = HubRoom.new()
	made.crowd.seat(_roles(FULL_HALL))
	var nearest: float = INF
	for i: int in ceili(120.0 / 0.1):
		made.crowd.advance(0.1, Vector3(spot.x, 0.0, spot.y))
		for walker: HubTavernWalker in made.crowd.walkers.list:
			nearest = minf(nearest, made.crowd.spots[walker.home].distance_to(spot))
	made.free()
	return "" if nearest >= BODY_CLEAR_M else "a walker came within %.2f m of the pilot" % nearest


static func _roles(count: int) -> Array[String]:
	var roles: Array[String] = []
	for i: int in count:
		roles.append(STORIES_TEST.ROLES[i % STORIES_TEST.ROLES.size()])
	return roles


func test_enough_miners_of_a_full_hall_tell_their_stories_from_it() -> String:
	var hall: RefCounted = STORIES_TEST.new()
	hall.call("_make", FULL_HALL)
	var room: HubRoom = hall.get("_room")
	var stories: HubStories = hall.get("_stories")
	var eye: Transform3D = HubPlaces.load_for(room.spec).stand.eye()
	var hand: Vector3 = STORIES_TEST._hand(eye)
	var reach: float = HubStoryLook.load_file().point_reach_m
	var told: int = 0
	var problem: String = ""
	for i: int in FULL_HALL:
		var chest: Vector3 = stories.finder.chest(i)
		var aside: float = (-eye.basis.z).angle_to((chest - eye.origin) * Vector3(1.0, 0.0, 1.0))
		if aside > deg_to_rad(AHEAD_DEG) or stories.finder.pointed(hand, chest - hand, eye.origin, reach) != i:
			continue
		stories.hide()  # The hand comes from elsewhere: the miner shown before is held on to.
		hall.call("_rest", eye, STORIES_TEST._look(hand, chest))
		if stories.shown != i or stories.sign.words() != stories.told[i]:
			problem = "miner %d was asked, %d answers \"%s\"" % [i, stories.shown, stories.sign.words()]
		else:
			problem = hall.call("_sign_problem", eye.origin)
		if problem != "":
			problem = "miner %d: %s" % [i, problem]
			break
		told += 1
	print("  miners ahead who tell their stories from the stand: %d" % told)
	room.free()
	if problem == "" and told < LEAST_MINERS:
		problem = "only %d miners ahead can be asked from the stand" % told
	return problem
