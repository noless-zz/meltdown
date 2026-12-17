extends RefCounted

## Tavern miners keep clear of the pilot's seat, the station spots and the way
## through the doorway (#2537, part of #2520 and #2519; CRW-2, DEV-7, ARC-4).
## The owner: "it's actually a little bit too much, they're already around my
## seat". With 1000 crew no miner is within the file's 1.5 m of the seat or of a
## station's spot, or on a 1.2 m path in from the doorway; and the areas follow
## the files, so moving a station moves them.

const PLACES_FILE: String = "res://xr/hub_places.json"
const FULL: int = 1000
const WIDTH_M: float = 1.2
const CLEAR_M: float = 1.5


func _at(place: Dictionary) -> Vector2:
	return Vector2(place["position"].x, place["position"].z)


func _spots() -> Array[Vector2]:
	var spots: Array[Vector2] = []
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PLACES_FILE))
	for place: Dictionary in data["places"]:
		spots.append(Vector2(float(place["spot_m"][0]), float(place["spot_m"][1])))
	return spots


## The way in, worked out here from the doorway's opening rather than through
## the code under test: 1.2 m wide about the opening's middle, from the wall in.
func _path(room: HubRoomSpec, length: float) -> Rect2:
	var opening: Dictionary = room.side_rooms[0]["opening"]
	var middle: float = (float(opening["from"]) + float(opening["to"])) * 0.5
	var wall_x: float = HubRoomSide.main_rect(room).position.x - HubRoomParts.WALL_THICKNESS_M * 0.5
	return Rect2(wall_x - length, middle - WIDTH_M * 0.5, length, WIDTH_M)


func test_the_shipped_file_keeps_a_metre_and_a_half_and_a_path_of_1_2_m() -> String:
	var spec: HubTavernCrowdSpec = HubTavernCrowdSpec.load_shipped()
	if spec.error != "":
		return "the shipped crowd file is refused: %s" % spec.error
	if not is_equal_approx(float(spec.standing["keep_clear_m"]), CLEAR_M):
		return "keep_clear_m is %s, not %s" % [spec.standing["keep_clear_m"], CLEAR_M]
	if not is_equal_approx(float(spec.standing["path_width_m"]), WIDTH_M):
		return "path_width_m is %s, not %s" % [spec.standing["path_width_m"], WIDTH_M]
	if float(spec.standing["path_length_m"]) < 1.0:
		return "the path runs only %s m in" % spec.standing["path_length_m"]
	if spec.standing["stations_file"] != PLACES_FILE:
		return "the stations come from %s, not %s" % [spec.standing["stations_file"], PLACES_FILE]
	return ""


func test_a_thousand_miners_keep_clear_of_the_seat_the_stations_and_the_doorway() -> String:
	var spec: HubTavernCrowdSpec = HubTavernCrowdSpec.load_shipped()
	var room: HubRoomSpec = HubRoomSpec.load_shipped()
	var planned: Variant = HubTavernPlaces.plan(spec, room)
	if planned is String:
		return "the shipped files give no places: %s" % planned
	var places: Array = planned
	if places.size() < FULL:
		return "the hall offers %d places, fewer than %d" % [places.size(), FULL]
	var path: Rect2 = _path(room, float(spec.standing["path_length_m"]))
	var guarded: Array[Vector2] = [Vector2.ZERO]
	guarded.append_array(_spots())
	for i: int in FULL:
		var at: Vector2 = _at(places[i])
		for point: Vector2 in guarded:
			if at.distance_to(point) < CLEAR_M:
				return "miner %d at %s stands %.2f m from %s" % [i, at, at.distance_to(point), point]
		if path.has_point(at):
			return "miner %d at %s stands on the way in, %s" % [i, at, path]
	return ""


func test_the_way_in_runs_from_the_doorway_into_the_tavern() -> String:
	var spec: HubTavernCrowdSpec = HubTavernCrowdSpec.load_shipped()
	var room: HubRoomSpec = HubRoomSpec.load_shipped()
	var found: Variant = HubTavernKeepClear.areas(spec, room)
	if found is String:
		return "no kept-clear areas: %s" % found
	var paths: Array = found["paths"]
	if paths.size() != 1:
		return "%d ways in for one side room" % paths.size()
	var wanted: Rect2 = _path(room, float(spec.standing["path_length_m"]))
	if not (paths[0] as Rect2).is_equal_approx(wanted):
		return "the way in is %s, not %s" % [paths[0], wanted]
	var tavern: Rect2 = room.side_rooms[0]["rect"]
	if not tavern.intersects(paths[0]):
		return "the way in %s does not reach the tavern %s" % [paths[0], tavern]
	var door: Rect2 = HubRoomSide.opening_rect(room, room.side_rooms[0]["opening"])
	if not (paths[0] as Rect2).grow(0.01).has_point(door.get_center()):
		return "the way in %s does not start at the doorway %s" % [paths[0], door]
	return ""


func test_moving_a_station_moves_its_kept_clear_area() -> String:
	var spec: HubTavernCrowdSpec = HubTavernCrowdSpec.load_shipped()
	var room: HubRoomSpec = HubRoomSpec.load_shipped()
	var spots: Array[Vector2] = _spots()
	# Into the tavern by its first tables: miners stand there before the move.
	var moved_to: Vector2 = Vector2(-6.5, -3.5)
	var before: Array = HubTavernPlaces.plan(spec, room)
	if not before.any(func(place: Dictionary) -> bool: return _at(place).distance_to(moved_to) < CLEAR_M):
		return "no miner stood near %s before the station moved there; the test proves nothing" % moved_to
	spots[0] = moved_to
	var after: Variant = HubTavernPlaces.plan(spec, room, spots)
	if after is String:
		return "moving a station gave no places: %s" % after
	for place: Dictionary in after:
		if _at(place).distance_to(moved_to) < CLEAR_M:
			return "a miner at %s stands %.2f m from the moved station" % [_at(place), _at(place).distance_to(moved_to)]
	return ""


func test_a_seat_in_a_kept_clear_area_is_left_empty() -> String:
	var spec: HubTavernCrowdSpec = HubTavernCrowdSpec.load_shipped()
	var room: HubRoomSpec = HubRoomSpec.load_shipped()
	var seat: Vector2 = spec.seats[0]["position"]
	var spots: Array[Vector2] = _spots()
	spots[0] = seat + Vector2(0.5, 0.0)
	var planned: Variant = HubTavernPlaces.plan(spec, room, spots)
	if planned is String:
		return "a station by a seat gave no places: %s" % planned
	for place: Dictionary in planned:
		if _at(place).is_equal_approx(seat):
			return "seat 0 at %s is still taken with a station 0.5 m away" % seat
	var seated: int = (planned as Array).filter(func(place: Dictionary) -> bool: return float(place["seat"]) > 0.0).size()
	if seated >= spec.seats.size():
		return "%d of %d seats are taken; the one by the station should be empty" % [seated, spec.seats.size()]
	return ""


func test_a_stations_file_without_places_is_refused_by_name() -> String:
	var found: Variant = HubTavernKeepClear.station_spots("res://view/hub_tavern_crowd.json")
	if not found is String or not (found as String).contains("standing.stations_file"):
		return "a file with no places gave %s" % [found]
	return ""
