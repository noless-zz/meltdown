extends RefCounted

## The tavern's standing miners in small groups over the whole hall (#2751,
## part of #2520; CRW-2, CRW-4, ARC-4, DEV-7). The owner: "clumped together too
## much". Nobody overlaps a neighbour at any crew size, a crew of 60 uses at
## least half of the hall in groups of at most 5, one more miner moves nobody,
## and from inside the doorway most of the nearest chests can be read.

const CREWS: Array[int] = [20, 60, 200, 1000]
const MAX_GROUP: int = 5
const SQUARE_M: float = 4.0
## A standing pilot's eye above the floor, as `base_layout` has it.
const STANDING_EYE_M: float = 1.6
const NEAREST: int = 40
const SHOWN_SHARE: float = 0.6
const RANKS_CHECK: GDScript = preload("res://acceptance/checks/crew_ranks_check.gd")


func _places() -> Array:
	var planned: Variant = HubTavernPlaces.plan(HubTavernCrowdSpec.load_shipped(), HubRoomSpec.load_shipped())
	return planned if planned is Array else []


func _at(place: Dictionary) -> Vector2:
	return Vector2(place["position"].x, place["position"].z)


## The widest figure: the pieces' reach to either side, arms and hands
## included, on the tallest miner the height jitter makes.
func _figure_width(spec: HubTavernCrowdSpec) -> float:
	var half: float = 0.0
	for piece: Dictionary in spec.pieces:
		half = maxf(half, absf((piece["centre"] as Vector3).x) + (piece["size"] as Vector3).x * 0.5)
	return 2.0 * half * (1.0 + float(spec.standing["height_jitter"]))


func test_no_two_miners_are_closer_than_a_figure_is_wide() -> String:
	var spec: HubTavernCrowdSpec = HubTavernCrowdSpec.load_shipped()
	var width: float = _figure_width(spec)
	if width < 0.5:
		return "the figure is only %.2f m wide; the arms are missing" % width
	var places: Array = _places()
	# The places do not depend on the crew, so the largest crew covers the others.
	if places.size() < CREWS.max():
		return "%d places for a crew of %d" % [places.size(), CREWS.max()]
	for i: int in CREWS.max():
		for j: int in i:
			if float(places[i]["seat"]) > 0.0 and float(places[j]["seat"]) > 0.0:
				continue  # The seats are the furniture's.
			var gap: float = _at(places[i]).distance_to(_at(places[j]))
			if gap < width:
				return "places %d and %d are %.3f m apart, under a figure's %.3f m" % [j, i, gap, width]
	return ""


func test_no_crew_has_a_group_over_five() -> String:
	var places: Array = _places()
	for crew: int in CREWS:
		var sizes: Dictionary[int, int] = {}
		for place: Dictionary in places.slice(0, crew):
			if float(place["seat"]) == 0.0:
				sizes[int(place["group"])] = sizes.get(int(place["group"]), 0) + 1
		if sizes.is_empty():
			return "nobody stands in a crew of %d" % crew
		var alone: int = 0
		for group: int in sizes:
			if sizes[group] > MAX_GROUP:
				return "group %d of a crew of %d has %d miners" % [group, crew, sizes[group]]
			alone += 1 if sizes[group] == 1 else 0
		if alone > 1:  # Only the newest miner may still wait for the next.
			return "%d miners of a crew of %d stand alone" % [alone, crew]
	return ""


## Groups are groups: every miner stands near the others of his own, and while
## the hall has room there is clear floor to the next group.
func test_sixty_miners_stand_in_groups_with_clear_floor_between() -> String:
	var spec: HubTavernCrowdSpec = HubTavernCrowdSpec.load_shipped()
	var across: float = 2.0 * float(spec.standing["group_radius_m"])
	var places: Array = _places().slice(0, 60)
	for i: int in places.size():
		for j: int in i:
			if float(places[i]["seat"]) > 0.0 or float(places[j]["seat"]) > 0.0:
				continue
			var gap: float = _at(places[i]).distance_to(_at(places[j]))
			if places[i]["group"] == places[j]["group"] and gap > across + 0.01:
				return "places %d and %d of group %d are %.2f m apart" % [j, i, places[i]["group"], gap]
			if places[i]["group"] != places[j]["group"] and gap < 2.0:
				return "groups %d and %d have only %.2f m between them" % [places[j]["group"], places[i]["group"], gap]
	return ""


func test_sixty_miners_use_at_least_half_of_the_hall() -> String:
	var hall: Rect2 = Rect2()
	for area: Dictionary in HubRoomSpec.load_shipped().floor_areas:
		if area["id"] == "tavern_hall":
			hall = area["rect"]
	var squares: int = ceili(hall.size.x / SQUARE_M) * ceili(hall.size.y / SQUARE_M)
	if squares < 20:
		return "the hall is only %d squares" % squares
	var used: Dictionary[Vector2i, bool] = {}
	for place: Dictionary in _places().slice(0, 60):
		used[Vector2i(((_at(place) - hall.position) / SQUARE_M).floor())] = true
	return "" if used.size() * 2 >= squares else "60 miners stand in %d of the hall's %d squares" % [used.size(), squares]


func test_one_more_miner_moves_nobody() -> String:
	var roles: Array[String] = []
	for i: int in 61:
		roles.append(["surveyor", "shield_tech", "cargo_rigger", "reactor_hand"][i % 4])
	var room: HubRoom = HubRoom.new()
	var problem: String = ""
	for crew: int in [11, 20, 37, 60]:
		room.seat_crew(roles.slice(0, crew))
		var before: Array[Transform3D] = []
		for i: int in crew:
			before.append(room.crowd.placed(i))
		room.seat_crew(roles.slice(0, crew + 1))
		for i: int in crew:
			if problem == "" and room.crowd.placed(i) != before[i]:
				problem = "miner %d moved when miner %d came" % [i, crew]
	room.free()
	return problem


func test_a_group_half_turns_to_each_other_and_to_the_doorway() -> String:
	var spec: HubTavernCrowdSpec = HubTavernCrowdSpec.load_shipped()
	var open_to: Vector2 = spec.standing["open_to"]
	var first: Dictionary[int, Dictionary] = {}
	var pairs: int = 0
	for place: Dictionary in _places().slice(spec.seats.size(), 60):
		if _facing(place).dot((open_to - _at(place)).normalized()) < 0.0:
			return "a miner at %s faces %s, away from the doorway" % [_at(place), _facing(place)]
		var group: int = place["group"]
		if not first.has(group):
			first[group] = place
			continue
		# Each turned towards the other: their lines of sight draw together.
		pairs += 1
		if (_facing(place) - _facing(first[group])).dot(_at(place) - _at(first[group])) >= 0.0:
			return "the miners at %s and %s of one group turn away from each other" % [_at(first[group]), _at(place)]
	return "" if pairs >= 20 else "only %d miners stand with another" % pairs


func _facing(place: Dictionary) -> Vector2:
	var forward: Vector3 = Basis(Vector3.UP, float(place["yaw"])) * Vector3.FORWARD
	return Vector2(forward.x, forward.z)


## The nearest 40 of 60 to a standing eye inside the doorway: at least 60% show
## their bars, with the chest towards the eye and no miner, prop or detail
## between. A line passes over a seated miner's helmet, so heights count.
func test_most_of_the_nearest_chests_show_from_the_doorway() -> String:
	var spec: HubTavernCrowdSpec = HubTavernCrowdSpec.load_shipped()
	var room: HubRoomSpec = HubRoomSpec.load_shipped()
	var places: Array = _places().slice(0, 60)
	var door: Vector2 = spec.standing["open_to"]
	var eye: Vector3 = Vector3(door.x, STANDING_EYE_M - room.eye_height, door.y)
	var nearest: Array = places.duplicate()
	nearest.sort_custom(func(p: Dictionary, q: Dictionary) -> bool:
		return (p["position"] as Vector3).distance_squared_to(eye) < (q["position"] as Vector3).distance_squared_to(eye))
	var shown: int = 0
	for place: Dictionary in nearest.slice(0, NEAREST):
		shown += 1 if _bars_show(place, places, eye, spec, room) else 0
	var needed: int = ceili(SHOWN_SHARE * NEAREST)
	return "" if shown >= needed else "%d of the nearest %d miners show their bars; %d needed" % [shown, NEAREST, needed]


func _bars_show(place: Dictionary, places: Array, eye: Vector3, spec: HubTavernCrowdSpec, room: HubRoomSpec) -> bool:
	var turned: Basis = Basis(Vector3.UP, float(place["yaw"]))
	var bars: Vector3 = place["position"] + turned * (spec.ranks.plate["centre"] as Vector3) - Vector3.UP * _lowered(place, spec)
	var to_eye: Vector3 = turned.inverse() * (eye - bars)
	var round_right: float = rad_to_deg(atan2(to_eye.x, -to_eye.z))
	if round_right > RANKS_CHECK.RIGHT_DEG or round_right < -RANKS_CHECK.LEFT_DEG:
		return false
	var from: Vector2 = Vector2(eye.x, eye.z)
	var to: Vector2 = Vector2(bars.x, bars.z)
	for other: Dictionary in places:
		var near: Vector2 = Geometry2D.get_closest_point_to_segment(_at(other), from, to)
		if other == place or near.distance_to(_at(other)) >= RANKS_CHECK.BODY_M:
			continue
		var line_y: float = lerpf(eye.y, bars.y, from.distance_to(near) / from.distance_to(to))
		if line_y < other["position"].y + _top(spec) * float(other["scale"]) - _lowered(other, spec):
			return false
	for piece: Dictionary in room.props + room.details:
		var into: Transform3D = HubRoomDetails.placed(piece).affine_inverse()
		if piece["id"] != "tavern_doorway" and HubRoomSight.segment_hits_box(into * eye, into * bars, (piece["size"] as Vector3) * 0.5):
			return false
	return true


## How far a seated miner's upper body sits below a standing one's.
func _lowered(place: Dictionary, spec: HubTavernCrowdSpec) -> float:
	return spec.hip - float(place["seat"]) - spec.sit_lift if float(place["seat"]) > 0.0 else 0.0


func _top(spec: HubTavernCrowdSpec) -> float:
	var top: float = 0.0
	for piece: Dictionary in spec.pieces:
		top = maxf(top, (piece["centre"] as Vector3).y + (piece["size"] as Vector3).y * 0.5)
	return top


func test_the_group_numbers_are_data_and_bad_ones_are_refused() -> String:
	var cases: Dictionary[String, Variant] = {"group_sizes": [3, 6], "group_spacing_m": 0.1, "group_radius_m": "wide",
		"apart_m": 0.0, "turn": 2.0, "lane_m": -1.0, "open_to_m": [1.0], "floor_areas": []}
	for key: String in cases:
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(HubTavernCrowdSpec.DEFAULT_FILE))
		data["standing"][key] = cases[key]
		var error: String = HubTavernCrowdSpec.parse(JSON.stringify(data)).error
		if not error.contains("standing.%s" % key):
			return "%s %s gave \"%s\"" % [key, cases[key], error]
	var pairs: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(HubTavernCrowdSpec.DEFAULT_FILE))
	pairs["standing"]["group_sizes"] = [2]
	var places: Array = HubTavernPlaces.plan(HubTavernCrowdSpec.parse(JSON.stringify(pairs)), HubRoomSpec.load_shipped())
	var standing: Array = places.filter(func(place: Dictionary) -> bool: return float(place["seat"]) == 0.0)
	for i: int in 40:
		@warning_ignore("integer_division")
		if int(standing[i]["group"]) != i / 2:
			return "with sizes of 2, standing miner %d is in group %d" % [i, standing[i]["group"]]
	return ""


## A ring too small for five holds fewer, never two in one place.
func test_a_small_ring_holds_fewer_but_nobody_overlaps() -> String:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(HubTavernCrowdSpec.DEFAULT_FILE))
	data["standing"]["group_radius_m"] = 0.4
	var places: Array = HubTavernPlaces.plan(HubTavernCrowdSpec.parse(JSON.stringify(data)), HubRoomSpec.load_shipped())
	var apart: float = float(data["standing"]["apart_m"])
	for i: int in places.size():
		for j: int in i:
			if places[i]["group"] == places[j]["group"] and int(places[i]["group"]) >= 0 \
					and _at(places[i]).distance_to(_at(places[j])) < apart - 0.002:
				return "places %d and %d of group %d are %.3f m apart" % [j, i, places[i]["group"], _at(places[i]).distance_to(_at(places[j]))]
	return ""
