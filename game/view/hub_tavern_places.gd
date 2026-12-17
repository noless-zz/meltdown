class_name HubTavernPlaces
extends RefCounted

## Where the rescued miners sit and stand in the home base (#1769, part 2 of
## #1757; CRW-1, CRW-2, ARC-4): every place in fill order, from a tavern crowd
## spec (`HubTavernCrowdSpec`) and the room (`HubRoomSpec`). The seats come
## first, as the file lists them, each facing the nearest edge of the prop it
## names. Then the free floor: each of the spec's standing areas is one of the
## room's walkable floor areas (#1767), filled on a staggered grid, keeping
## clear of the walls, of the props the miners gather around, of the seats and
## of the pilot's seat, the stations' spots and the way in through the doorway
## (`HubTavernKeepClear`, #2537: a seat that falls in one is left empty). A `far_first` area fills from the point
## farthest from `from_m` (the tavern's doorway), so the room fills towards
## the door; a `near_first` area from the nearest, so a large crew spills out
## through it. Each standing miner faces the area's `face_m`, or else the
## nearest prop gathered around, turned and moved a little by a jitter hashed
## from its place number: the same files always give the same places, so the
## same crew always gets the same seating.
##
## Plan positions are (x, z) in metres from the seated eye point, like the
## room's; the places stand on the room's floor.

const JITTER_SALT: String = "tavern_place"


## The places as [{"position": Vector3 on the floor, "yaw": radians, "seat":
## seat height in metres or 0 when standing, "scale"}], or a String naming
## what in the files does not fit the room. `stations` replaces the stations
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
			"seat": float(seat["seat"]), "scale": 1.0})
		taken.append(at)
	var standing: Dictionary = spec.standing
	var gather: Array[Rect2] = []
	for id: String in standing["gather_around"]:
		if not footprints.has(id):
			return "standing.gather_around: the room has no prop \"%s\"" % id
		gather.append(footprints[id])
	# The hall's barrels and pillars: kept clear like the props gathered round,
	# but nobody turns to face them.
	var avoid: Array[Rect2] = gather.duplicate()
	# A prefix may match nothing: the snug layout has no barrels or pillars.
	for prefix: String in standing["keep_off"]:
		for piece: Dictionary in room.props + room.details:
			if str(piece["id"]).begins_with(prefix):
				avoid.append(footprint(piece))
	var seats_end: int = taken.size()
	for a: int in (standing["areas"] as Array).size():
		var area: Dictionary = standing["areas"][a]
		var rect: Variant = _floor_area(room, area["floor_area"])
		if rect == null and area["optional"]:
			continue
		if rect == null:
			return "standing.areas[%d].floor_area: the room has no floor area \"%s\"" % [a, area["floor_area"]]
		var spacing: float = float(area.get("spacing", standing["spacing_m"]))
		var spots: Array[Vector2] = _grid(rect, spacing, standing, avoid, taken, seats_end, kept)
		var from: Vector2 = standing["from"]
		var far_first: bool = area["fill"] == "far_first"
		spots.sort_custom(func(p: Vector2, q: Vector2) -> bool:
			var dp: float = p.distance_squared_to(from)
			var dq: float = q.distance_squared_to(from)
			if not is_equal_approx(dp, dq):
				return dp > dq if far_first else dp < dq
			return p.x < q.x if not is_equal_approx(p.x, q.x) else p.y < q.y)
		for spot: Vector2 in spots:
			var number: int = places.size()
			var face: Vector2 = area["face"] if area.has("face") else _nearest_of(gather, spot)
			var moved: Vector2 = spot + Vector2(_jitter(number, 1), _jitter(number, 2)) * float(standing["place_jitter_m"])
			var yaw: float = yaw_towards(spot, face) + deg_to_rad(_jitter(number, 3) * float(standing["yaw_jitter_deg"]))
			places.append({"position": Vector3(moved.x, floor_y, moved.y), "yaw": yaw, "seat": 0.0,
				"scale": 1.0 + _jitter(number, 4) * float(standing["height_jitter"])})
			taken.append(spot)
	if places.size() < spec.min_places:
		return "the tavern offers %d places, fewer than min_places %d" % [places.size(), spec.min_places]
	return places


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


## The grid points in `rect` (shrunk by the edge) clear of everything in the way.
static func _grid(rect: Rect2, spacing: float, standing: Dictionary, avoid: Array[Rect2], taken: Array[Vector2], seats_end: int,
		kept: Dictionary) -> Array[Vector2]:
	var inner: Rect2 = rect.grow(-float(standing["edge_m"]))
	var spots: Array[Vector2] = []
	var row: int = 0
	var z: float = inner.position.y
	while z <= inner.end.y + 0.0001:
		var x: float = inner.position.x + (spacing * 0.5 if row % 2 == 1 else 0.0)
		while x <= inner.end.x + 0.0001:
			var spot: Vector2 = Vector2(x, z)
			if _clear(spot, standing, avoid, taken, seats_end, kept):
				spots.append(spot)
			x += spacing
		z += spacing * sqrt(3.0) * 0.5
		row += 1
	return spots


static func _clear(spot: Vector2, standing: Dictionary, avoid: Array[Rect2], taken: Array[Vector2], seats_end: int,
		kept: Dictionary) -> bool:
	# A standing place moves by up to its jitter on each axis after this test,
	# so the kept-clear areas are grown by the most it can move as well as by
	# the clearance a body keeps from a prop.
	var margin: float = float(standing["prop_clear_m"]) + float(standing["place_jitter_m"]) * sqrt(2.0) + 0.001
	if HubTavernKeepClear.blocks(kept, spot, margin):
		return false
	for rect: Rect2 in avoid:
		if nearest(rect, spot).distance_to(spot) < float(standing["prop_clear_m"]):
			return false
	for i: int in taken.size():
		# A seat keeps its own clearance; a spot of an earlier area keeps a grid step.
		var clear: float = float(standing["seat_clear_m"]) if i < seats_end else float(standing["spacing_m"]) * 0.9
		if taken[i].distance_to(spot) < clear:
			return false
	return true


static func _nearest_of(rects: Array[Rect2], at: Vector2) -> Vector2:
	var best: Vector2 = nearest(rects[0], at)
	for rect: Rect2 in rects:
		var point: Vector2 = nearest(rect, at)
		if point.distance_squared_to(at) < best.distance_squared_to(at):
			best = point
	return best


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


## A number in -1..1 fixed by place `number` and `channel`.
static func _jitter(number: int, channel: int) -> float:
	return float(hash([JITTER_SALT, number, channel]) & 0xFFFF) / 65535.0 * 2.0 - 1.0
