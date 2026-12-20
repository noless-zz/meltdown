class_name HubTavernPlaces
extends RefCounted

## Where the rescued miners sit and stand in the home base (#1769, part 2 of
## #1757; CRW-1, CRW-2, ARC-4): every place in fill order, from a tavern crowd
## spec (`HubTavernCrowdSpec`) and the room (`HubRoomSpec`). The seats come
## first, as the file lists them, each facing the nearest edge of the prop it
## names. Then the free floor: the first of the spec's floor areas (#1767) the
## room has, in small groups over all of it (`HubTavernGroups`, #2751), clear of
## the walls, the furniture, the seats and of the pilot's seat, the stations'
## spots and the way in through the doorway (`HubTavernKeepClear`, #2537: a seat
## that falls in one is left empty). The same files always give the same places,
## so the same crew always gets the same seating.
##
## Plan positions are (x, z) in metres from the seated eye point, like the
## room's; the places stand on the room's floor.


## The places as [{"position": Vector3 on the floor, "yaw": radians, "seat":
## seat height in metres or 0 when standing, "scale", "group": the standing
## miner's group or -1 in a seat}], or a String naming what in the files does not
## fit the room. `stations` replaces the stations
## file's spots when given (a list of Vector2 in plan).
static func plan(spec: HubTavernCrowdSpec, room: HubRoomSpec, stations: Variant = null) -> Variant:
	if spec.error != "":
		return spec.error
	if room.error != "":
		return room.error
	var kept: Variant = HubTavernKeepClear.areas(spec, room, stations)
	if kept is String:
		return kept
	var footprints: Dictionary[String, Rect2] = {}
	for prop: Dictionary in room.props:
		footprints[str(prop["id"])] = footprint(prop)
	var floor_y: float = -room.eye_height
	var places: Array[Dictionary] = []
	var taken: Array[Vector2] = []
	for i: int in spec.seats.size():
		var seat: Dictionary = spec.seats[i]
		if not footprints.has(seat["face"]):
			return "seats[%d].face: the room has no prop \"%s\"" % [i, seat["face"]]
		if not _on_floor(seat["position"], room):
			return "seats[%d] at %s is not on the room's walkable floor" % [i, seat["position"]]
		var at: Vector2 = seat["position"]
		if HubTavernKeepClear.blocks(kept, at, float(spec.standing["prop_clear_m"])):
			continue
		places.append({"position": Vector3(at.x, floor_y, at.y), "yaw": yaw_towards(at, nearest(footprints[seat["face"]], at)),
			"seat": float(seat["seat"]), "scale": 1.0, "group": -1})
		taken.append(at)
	var standing: Dictionary = spec.standing
	var rect: Variant = standing_rect(spec, room)
	if rect is String:
		return rect
	for spot: Dictionary in HubTavernGroups.plan(rect, standing, kept_off(spec, room), taken, kept):
		var at: Vector2 = spot["position"]
		places.append({"position": Vector3(at.x, floor_y, at.y), "yaw": spot["yaw"], "seat": 0.0,
			"scale": 1.0 + HubTavernGroups.jitter(places.size(), 3) * float(standing["height_jitter"]), "group": spot["group"]})
	if places.size() < spec.min_places:
		return "the tavern offers %d places, fewer than min_places %d" % [places.size(), spec.min_places]
	return places


## The floor area the miners without a seat stand on, or a String when the room has none of the spec's.
static func standing_rect(spec: HubTavernCrowdSpec, room: HubRoomSpec) -> Variant:
	for id: String in spec.standing["floor_areas"]:
		var rect: Variant = _floor_area(room, id)
		if rect != null:
			return rect
	return "standing.floor_areas: the room has no floor area of %s" % [spec.standing["floor_areas"]]


## The plan rectangles of the pieces nobody stands in. A prefix may match
## nothing: the snug layout has no barrels or pillars.
static func kept_off(spec: HubTavernCrowdSpec, room: HubRoomSpec) -> Array[Rect2]:
	var avoid: Array[Rect2] = []
	for prefix: String in spec.standing["keep_off"]:
		for piece: Dictionary in room.props + room.details:
			if str(piece["id"]).begins_with(prefix):
				avoid.append(footprint(piece))
	return avoid


## A prop's plan rectangle: its size turned by its rotation about y, round
## shapes as wide as deep.
static func footprint(prop: Dictionary) -> Rect2:
	var size: Vector3 = prop["size"]
	var depth: float = size.x if ["cylinder", "sphere", "capsule"].has(prop["shape"]) else size.z
	var turn: float = deg_to_rad((prop["rotation"] as Vector3).y)
	var half: Vector2 = Vector2(
		absf(cos(turn)) * size.x + absf(sin(turn)) * depth,
		absf(sin(turn)) * size.x + absf(cos(turn)) * depth) * 0.5
	var centre: Vector2 = Vector2((prop["position"] as Vector3).x, (prop["position"] as Vector3).z)
	return Rect2(centre - half, half * 2.0)


## The point of `rect` nearest `at`.
static func nearest(rect: Rect2, at: Vector2) -> Vector2:
	return Vector2(clampf(at.x, rect.position.x, rect.end.x), clampf(at.y, rect.position.y, rect.end.y))


## The turn about y that faces a figure at `from` (forward -z) towards `to`.
static func yaw_towards(from: Vector2, to: Vector2) -> float:
	var d: Vector2 = to - from
	return atan2(-d.x, -d.y) if d.length_squared() > 0.000001 else 0.0


static func _floor_area(room: HubRoomSpec, id: String) -> Variant:
	for area: Dictionary in room.floor_areas:
		if area["id"] == id:
			return area["rect"]
	return null


static func _on_floor(at: Vector2, room: HubRoomSpec) -> bool:
	for area: Dictionary in room.floor_areas:
		if (area["rect"] as Rect2).has_point(at):
			return true
	return false
