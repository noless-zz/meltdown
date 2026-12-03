class_name HubRoomSide
extends RefCounted

## The side rooms off the home base's main room (#1767, CRW-2 as widened by
## #1756: a main room with at most a side room or two), the `side_rooms` list
## of `data/hub/room.json`:
##
##     {"id": one of IDS, "wall": one of WALLS, "along_m": centre along that
##      wall, "size_m": [x, y, z], "doorway": the id of a "frame" prop}
##
## A side room stands outside the main room against one of its walls, sharing
## that wall, so its span along the wall must lie within the main room's. The
## doorway is a prop of shape "frame" standing on the floor in the shared
## wall, turned to face across it; the wall is opened where the frame's inside
## is (`opening`). Every size is data (ARC-4); this file only checks and
## measures. Plan rectangles are Rect2 in (x, z), in metres from the eye point.

const IDS: Array[String] = ["tavern"]
const WALLS: Array[String] = ["left", "right", "front", "back"]
## CRW-2: at most a side room or two.
const MAX_ROOMS: int = 2
## The bar width of a "frame" prop: its posts and head.
const FRAME_BAR_M: float = 0.1
## The narrowest way a pilot is asked to walk through (also `HubRoomFloor`'s).
const MIN_PASSAGE_M: float = 0.6
const MIN_DOOR_HEIGHT_M: float = 1.9
## How far a doorway may sit off the wall's middle, or off the floor.
const PLACE_SLACK_M: float = 0.05


## The side rooms in `raw` against `spec`'s main room and props, each as
## {"id", "wall", "along": float, "size": Vector3, "doorway": prop id,
##  "rect": Rect2, "opening": {"wall", "from", "to", "height"}}, or a String
## naming the field at fault.
static func parse(raw: Variant, spec: HubRoomSpec) -> Variant:
	if typeof(raw) != TYPE_ARRAY or (raw as Array).size() > MAX_ROOMS:
		return "\"side_rooms\" must be a list of at most %d rooms" % MAX_ROOMS
	var rooms: Array[Dictionary] = []
	for i: int in (raw as Array).size():
		var read: Variant = _room(raw[i], "side_rooms[%d]" % i, spec)
		if typeof(read) == TYPE_STRING:
			return read
		for other: Dictionary in rooms:
			if other["id"] == read["id"] or other["rect"].intersects(read["rect"]):
				return "side_rooms[%d]: \"%s\" overlaps or repeats \"%s\"" % [i, read["id"], other["id"]]
		rooms.append(read)
	return rooms


## The main room's inside in plan.
static func main_rect(spec: HubRoomSpec) -> Rect2:
	return Rect2(spec.centre.x - spec.size.x * 0.5, spec.centre.y - spec.size.z * 0.5, spec.size.x, spec.size.z)


## The plan axis that runs along `wall`: 0 for x, 1 for z.
static func along_axis(wall: String) -> int:
	return 1 if wall == "left" or wall == "right" else 0


## Where the middle of `wall` (thickness `HubRoomParts.WALL_THICKNESS_M`) is, across it.
static func wall_plane(spec: HubRoomSpec, wall: String) -> float:
	var main: Rect2 = main_rect(spec)
	var half: float = HubRoomParts.WALL_THICKNESS_M * 0.5
	match wall:
		"left":
			return main.position.x - half
		"right":
			return main.end.x + half
		"front":
			return main.position.y - half
	return main.end.y + half


## The opening's footprint across the wall's thickness, in plan.
static func opening_rect(spec: HubRoomSpec, opening: Dictionary) -> Rect2:
	var plane: float = wall_plane(spec, opening["wall"])
	var half: float = HubRoomParts.WALL_THICKNESS_M * 0.5
	var width: float = float(opening["to"]) - float(opening["from"])
	if along_axis(opening["wall"]) == 1:
		return Rect2(plane - half, opening["from"], half * 2.0, width)
	return Rect2(opening["from"], plane - half, width, half * 2.0)


static func _room(raw: Variant, field: String, spec: HubRoomSpec) -> Variant:
	if typeof(raw) != TYPE_DICTIONARY:
		return "%s must be an object" % field
	for key: Variant in raw:
		if not ["id", "wall", "along_m", "size_m", "doorway"].has(key):
			return "%s: unknown key \"%s\"" % [field, str(key)]
	var id: String = str(raw.get("id", ""))
	if not IDS.has(id):
		return "%s: \"id\" must be one of %s" % [field, ", ".join(IDS)]
	var wall: String = str(raw.get("wall", ""))
	if not WALLS.has(wall):
		return "%s: \"wall\" must be one of %s" % [field, ", ".join(WALLS)]
	if not HubRoomValues.is_number(raw.get("along_m"), -30.0, 30.0):
		return "%s: \"along_m\" must be a number of metres" % field
	if not HubRoomValues.is_vector(raw.get("size_m"), 3, 1.0, 30.0):
		return "%s: \"size_m\" must be [x, y, z], each 1..30" % field
	var size: Vector3 = HubRoomValues.vector3(raw["size_m"])
	if size.y > spec.size.y + 0.0001:
		return "%s: \"size_m\" is taller than the main room" % field
	var rect: Rect2 = _rect(spec, wall, float(raw["along_m"]), size)
	var axis: int = along_axis(wall)
	var main: Rect2 = main_rect(spec)
	if rect.position[axis] < main.position[axis] - 0.0001 or rect.end[axis] > main.end[axis] + 0.0001:
		return "%s: \"along_m\" and \"size_m\" run past the main room's %s wall" % [field, wall]
	var room: Dictionary = {"id": id, "wall": wall, "along": float(raw["along_m"]), "size": size, "rect": rect}
	var door: Variant = _doorway(raw.get("doorway"), "%s.doorway" % field, room, spec)
	if typeof(door) == TYPE_STRING:
		return door
	room["doorway"] = str(raw["doorway"])
	room["opening"] = door
	return room


## The side room's inside in plan, outside the main room's `wall`.
static func _rect(spec: HubRoomSpec, wall: String, along: float, size: Vector3) -> Rect2:
	var main: Rect2 = main_rect(spec)
	var t: float = HubRoomParts.WALL_THICKNESS_M
	match wall:
		"left":
			return Rect2(main.position.x - t - size.x, along - size.z * 0.5, size.x, size.z)
		"right":
			return Rect2(main.end.x + t, along - size.z * 0.5, size.x, size.z)
		"front":
			return Rect2(along - size.x * 0.5, main.position.y - t - size.z, size.x, size.z)
	return Rect2(along - size.x * 0.5, main.end.y + t, size.x, size.z)


## The wall opening the doorway prop `id` makes, or a String naming the fault.
static func _doorway(id: Variant, field: String, room: Dictionary, spec: HubRoomSpec) -> Variant:
	var prop: Dictionary = {}
	for each: Dictionary in spec.props:
		if each["id"] == str(id):
			prop = each
	if typeof(id) != TYPE_STRING or prop.is_empty():
		return "%s: \"%s\" is not a prop in \"props\"" % [field, str(id)]
	if prop["shape"] != "frame":
		return "%s: the prop \"%s\" must have shape \"frame\"" % [field, id]
	var wall: String = room["wall"]
	var axis: int = along_axis(wall)
	var turn: Vector3 = prop["rotation"]
	var yaw: float = absf(fmod(turn.y, 180.0))
	if not is_zero_approx(turn.x) or not is_zero_approx(turn.z) or not is_equal_approx(yaw, 90.0 if axis == 1 else 0.0):
		return "%s: \"%s\" must face across the %s wall (rotation_deg [0, %d, 0])" % [field, id, wall,
			90 if axis == 1 else 0]
	var at: Vector3 = prop["position"]
	var size: Vector3 = prop["size"]
	var across: float = at.x if axis == 1 else at.z
	var along: float = at.z if axis == 1 else at.x
	if absf(across - wall_plane(spec, wall)) > PLACE_SLACK_M:
		return "%s: \"%s\" does not stand in the %s wall" % [field, id, wall]
	if absf(at.y - size.y * 0.5 + spec.eye_height) > PLACE_SLACK_M:
		return "%s: \"%s\" does not stand on the floor" % [field, id]
	var rect: Rect2 = room["rect"]
	if along - size.x * 0.5 < rect.position[axis] - 0.0001 or along + size.x * 0.5 > rect.end[axis] + 0.0001:
		return "%s: \"%s\" runs past the side room's wall" % [field, id]
	var opening: Dictionary = {"wall": wall, "from": along - size.x * 0.5 + FRAME_BAR_M,
		"to": along + size.x * 0.5 - FRAME_BAR_M, "height": size.y - FRAME_BAR_M}
	if float(opening["to"]) - float(opening["from"]) < MIN_PASSAGE_M or float(opening["height"]) < MIN_DOOR_HEIGHT_M:
		return "%s: \"%s\" opens less than %.1f m wide by %.1f m high" % [field, id, MIN_PASSAGE_M, MIN_DOOR_HEIGHT_M]
	return opening
