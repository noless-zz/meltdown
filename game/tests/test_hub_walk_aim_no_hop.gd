extends RefCounted

## Walking at the home base on presets 2 to 4 is never covered by a hop
## (#1862, CMF-8, CMF-3, ARC-3). On the headset the m6 `base_walk` step failed
## with "a hop covered the view" on the way to the seat: the pilot's resting
## hand aimed across the stations, each station the aim reached was chosen,
## and choosing a station hopped. Pointing now only chooses; taking the
## station into use is what brings the pilot to its place, under a full cover.
## Here the aim sweeps every station while the sticks walk the same path
## `base_walk` walks to the seat, on each walking preset.

const PLACES_TEST: GDScript = preload("res://tests/test_hub_places.gd")
const WALKING_TEST: GDScript = preload("res://tests/test_hub_walking.gd")
const WALK_CHECK: GDScript = preload("res://acceptance/checks/base_walk_check.gd")
const FRAME: float = 1.0 / 72.0
const WALKING_PRESETS: Array[int] = [2, 3, 4]
## The place the walk starts from: the one furthest from the seat, as the
## headset's walk began where the previous step left the pilot.
const START: String = "launch"
## Frames the aim stays on one station before it sweeps to the next.
const AIM_FRAMES: int = 4


## Walks from `START`'s place to the seat as `base_walk` steers, moving the
## aim's choice every `AIM_FRAMES`; "" or the first frame a hop showed.
static func _walk_to_seat(preset: int) -> String:
	var opened: Array = PLACES_TEST._open_placed()
	var room: HubRoom = opened[0]
	var stations: HubStations = opened[1]
	var hop: HubHop = opened[2]
	var walking: HubWalking = WALKING_TEST._walking(preset)
	var problem: String = "" if hop.walk != null else "the base has no walk"
	if problem == "":
		hop.open_at(START)
		stations.highlighted = stations.ids.find(START)
	var target: Vector2 = WALK_CHECK.ROUTE[0][1]
	var swept: Dictionary = {}
	for frame: int in WALK_CHECK.LEG_FRAMES_MAX:
		if problem != "":
			break
		var to: Vector2 = target - hop.walk.position
		if to.length() <= WALK_CHECK.REACHED_M:
			break
		stations.highlighted = (frame / AIM_FRAMES) % stations.ids.size()  # As the aim's pick does.
		swept[stations.highlighted_id()] = true
		walking.take({"left_stick": WALK_CHECK._walk_stick(hop.walk, to),
			"right_stick": Vector2(WALK_CHECK._turn_stick(hop.walk, to), 0.0)})
		walking.step(hop, stations, FRAME, false)
		var cover: float = hop.follow(stations, FRAME)
		if not hop.walking:
			problem = "preset %d does not walk" % preset
		elif cover > 0.0 or hop.hopping():
			problem = "preset %d: a hop covered the view at %s with %s chosen" % [preset, hop.walk.position,
				stations.highlighted_id()]
		elif not hop.eye().is_equal_approx(hop.walk.eye()):
			problem = "preset %d: the eye left the walk at %s" % [preset, hop.walk.position]
	if problem == "" and hop.walk.position.distance_to(target) > WALK_CHECK.REACHED_M:
		problem = "preset %d: still %.2f m from the seat" % [preset, hop.walk.position.distance_to(target)]
	if problem == "" and swept.size() < stations.ids.size():
		problem = "preset %d: the aim reached only %s" % [preset, swept.keys()]
	room.free()
	return problem


func test_walking_to_the_seat_while_the_aim_sweeps_the_stations_never_hops() -> String:
	for preset: int in WALKING_PRESETS:
		var problem: String = _walk_to_seat(preset)
		if problem != "":
			return problem
	return ""


func test_taking_a_station_into_use_away_from_its_spot_hops_there_under_a_full_cover() -> String:
	for preset: int in WALKING_PRESETS:
		for id: String in ["craft", START]:  # Another place, and the one the view was last at.
			var problem: String = _use_from_the_seat(preset, id)
			if problem != "":
				return problem
	return ""


## Stands the pilot at `START`'s place, walks him to the seat, then takes
## station `id` into use: the view must reach its place, moving only under a
## full cover.
static func _use_from_the_seat(preset: int, id: String) -> String:
	var opened: Array = PLACES_TEST._open_placed()
	var room: HubRoom = opened[0]
	var stations: HubStations = opened[1]
	var hop: HubHop = opened[2]
	var walking: HubWalking = WALKING_TEST._walking(preset)
	hop.open_at(START)
	stations.highlighted = stations.ids.find(START)
	walking.step(hop, stations, FRAME, false)
	hop.walk.stand_at(Transform3D.IDENTITY)  # As if walked back to the seat.
	stations.highlighted = stations.ids.find(id)
	stations.in_use = id
	var most_cover: float = 0.0
	var last_eye: Transform3D = hop.eye()
	var problem: String = ""
	for frame: int in 200:
		walking.step(hop, stations, FRAME, false)
		var cover: float = hop.follow(stations, FRAME)
		most_cover = maxf(most_cover, cover)
		if not hop.eye().is_equal_approx(last_eye) and cover < 1.0:
			problem = "preset %d, %s: the view moved under a cover of %.2f" % [preset, id, cover]
			break
		last_eye = hop.eye()
	var spot: Vector2 = hop.places.places[hop.places.index_of(id)]["spot"]
	if problem == "" and (most_cover < 1.0 or hop.hopping()):
		problem = "preset %d, %s: no full hop (most cover %.2f, hopping %s)" % [preset, id, most_cover, hop.hopping()]
	elif problem == "" and hop.walk.position.distance_to(spot) > 0.01:
		problem = "preset %d, %s: the pilot stands at %s, not the spot %s" % [preset, id, hop.walk.position, spot]
	room.free()
	return problem


func test_using_the_station_the_pilot_stands_at_does_not_hop() -> String:
	var opened: Array = PLACES_TEST._open_placed()
	var room: HubRoom = opened[0]
	var stations: HubStations = opened[1]
	var hop: HubHop = opened[2]
	var walking: HubWalking = WALKING_TEST._walking(3)
	hop.open_at("craft")
	stations.highlighted = stations.ids.find("craft")
	stations.in_use = "craft"
	var most_cover: float = 0.0
	for frame: int in 60:
		walking.step(hop, stations, FRAME, false)
		most_cover = maxf(most_cover, hop.follow(stations, FRAME))
	var problem: String = "" if most_cover == 0.0 and not hop.hopping() else \
			"using the station at the pilot's own spot covered the view (%.2f)" % most_cover
	room.free()
	return problem


func test_preset_1_still_hops_to_the_chosen_station() -> String:
	var opened: Array = PLACES_TEST._open_placed()
	var room: HubRoom = opened[0]
	var stations: HubStations = opened[1]
	var hop: HubHop = opened[2]
	var walking: HubWalking = WALKING_TEST._walking(1)
	stations.highlighted = (stations.highlighted + 1) % stations.ids.size()
	var most_cover: float = 0.0
	for frame: int in 200:
		walking.step(hop, stations, FRAME, false)
		most_cover = maxf(most_cover, hop.follow(stations, FRAME))
	var problem: String = "" if most_cover >= 1.0 and hop.places.places[hop.at]["station"] == stations.highlighted_id() \
			else "preset 1 did not hop to the chosen station (most cover %.2f)" % most_cover
	room.free()
	return problem
