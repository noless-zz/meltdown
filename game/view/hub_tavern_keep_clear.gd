class_name HubTavernKeepClear
extends RefCounted

## Where no rescued miner may sit or stand in the home base (#2537, part of
## #2520 and #2519; CRW-2, DEV-7, ARC-4). The owner in the headset: "it's
## actually a little bit too much, they're already around my seat". The areas
## are worked out from the files every time, never typed in by hand, so they
## follow when the seat, a station's spot or a doorway moves:
##
## - a circle of the crowd file's `standing.keep_clear_m` round the pilot's
##   seat, the plan origin (the seated eye, as `HubRoom`'s space has it);
## - the same circle round each station's `spot_m` in `standing.stations_file`
##   (the hop's places, `xr/hub_places.json`), read here as plain data so the
##   view layer calls no `xr/` code, and round its `stand`'s (#3004);
## - a `path_width_m` wide way from the middle of each side room's doorway
##   opening, straight in through it for `path_length_m`.
##
## Presentation only: nothing here reads or writes the simulation (ARC-3, MP-2).

## The seat in plan: the room's space has the seated eye at its origin.
const SEAT: Vector2 = Vector2.ZERO


## {"points": Array[Vector2], "radius": float, "paths": Array[Rect2]} for the
## crowd `spec` in `room`, or a String naming what does not fit. `stations`
## replaces the stations file's spots when given (a list of Vector2).
static func areas(spec: HubTavernCrowdSpec, room: HubRoomSpec, stations: Variant = null) -> Variant:
	var spots: Variant = stations if stations != null else station_spots(spec.standing["stations_file"])
	if spots is String:
		return spots
	var points: Array[Vector2] = [SEAT]
	points.append_array(spots)
	var paths: Array[Rect2] = []
	for side: Dictionary in room.side_rooms:
		paths.append(doorway_path(room, side["opening"], float(spec.standing["path_width_m"]),
			float(spec.standing["path_length_m"])))
	return {"points": points, "radius": float(spec.standing["keep_clear_m"]), "paths": paths}


## The stations' spots in `path` in plan, or a String naming the fault.
static func station_spots(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return "standing.stations_file: no file at %s" % path
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(data) != TYPE_DICTIONARY or typeof(data.get("places")) != TYPE_ARRAY:
		return "standing.stations_file: %s has no \"places\" list" % path
	var spots: Array[Vector2] = []
	for i: int in (data["places"] as Array).size():
		var place: Variant = data["places"][i]
		if typeof(place) != TYPE_DICTIONARY or not HubRoomValues.is_vector(place.get("spot_m"), 2, -50.0, 50.0):
			return "standing.stations_file: %s places[%d].spot_m is not [x, z]" % [path, i]
		spots.append(Vector2(float(place["spot_m"][0]), float(place["spot_m"][1])))
	if data.has("stand"):  # The place without a station (#3004), where the pilot stands all the same.
		var stand: Variant = data["stand"]
		if typeof(stand) != TYPE_DICTIONARY or not HubRoomValues.is_vector(stand.get("spot_m"), 2, -50.0, 50.0):
			return "standing.stations_file: %s stand.spot_m is not [x, z]" % path
		spots.append(Vector2(float(stand["spot_m"][0]), float(stand["spot_m"][1])))
	return spots


## The way in through a side room's doorway `opening` (`HubRoomSide`): `width`
## wide about the opening's middle, from the wall's middle `length` into the
## side room.
static func doorway_path(room: HubRoomSpec, opening: Dictionary, width: float, length: float) -> Rect2:
	var plane: float = HubRoomSide.wall_plane(room, opening["wall"])
	var middle: float = (float(opening["from"]) + float(opening["to"])) * 0.5
	var low: float = middle - width * 0.5
	match str(opening["wall"]):
		"left":
			return Rect2(plane - length, low, length, width)
		"right":
			return Rect2(plane, low, length, width)
		"front":
			return Rect2(low, plane - length, width, length)
	return Rect2(low, plane, width, length)


## True when `at` is within `margin` of the kept-clear `found` (as `areas`
## returns): inside a circle grown by it, or a path grown by it.
static func blocks(found: Dictionary, at: Vector2, margin: float) -> bool:
	for point: Vector2 in found["points"]:
		if point.distance_to(at) < float(found["radius"]) + margin:
			return true
	for rect: Rect2 in found["paths"]:
		if rect.grow(margin).has_point(at):
			return true
	return false
