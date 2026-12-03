class_name HubRoomFloor
extends RefCounted

## The home base's walkable floor (#1767, CRW-2, ARC-4): the `floor_areas`
## list of `data/hub/room.json`, which the parts that let the pilot walk read.
##
##     {"id", "room": "main", a side room's id or a side room's doorway prop
##      id, "rect_m": [x_min, z_min, x_max, z_max]}
##
## Each area must lie inside its room: the main room's floor, the side room's
## floor, or a doorway's opening across the wall. Two areas join when they
## overlap or touch along at least `HubRoomSide.MIN_PASSAGE_M`; every area must
## be joined to every other through such joins, so the main room reaches each
## side room through its doorway. Rects are Rect2 in plan (x, z).

const MAIN: String = "main"
const KEYS: Array[String] = ["id", "room", "rect_m"]
const SLACK_M: float = 0.001


## The areas as [{"id", "room", "rect": Rect2}], or a String naming the field
## at fault. `rooms` is `HubRoomSide.parse`'s list.
static func parse(raw: Variant, spec: HubRoomSpec, rooms: Array[Dictionary]) -> Variant:
	if typeof(raw) != TYPE_ARRAY:
		return "\"floor_areas\" must be a list"
	var bounds: Dictionary[String, Rect2] = {MAIN: HubRoomSide.main_rect(spec)}
	for room: Dictionary in rooms:
		bounds[room["id"]] = room["rect"]
		bounds[room["doorway"]] = HubRoomSide.opening_rect(spec, room["opening"])
	var areas: Array[Dictionary] = []
	for i: int in (raw as Array).size():
		var read: Variant = _area(raw[i], "floor_areas[%d]" % i, bounds, areas)
		if typeof(read) == TYPE_STRING:
			return read
		areas.append(read)
	if areas.is_empty():
		return areas
	for room: String in bounds:
		if not areas.any(func(area: Dictionary) -> bool: return area["room"] == room):
			return "\"floor_areas\" has no area in \"%s\"" % room
	var apart: String = _unjoined(areas)
	return areas if apart == "" else "\"floor_areas\": \"%s\" cannot be reached from \"%s\"" % [apart, areas[0]["id"]]


## True when `a` and `b` overlap or share an edge at least a passage wide.
static func joined(a: Rect2, b: Rect2) -> bool:
	var over_x: float = minf(a.end.x, b.end.x) - maxf(a.position.x, b.position.x)
	var over_z: float = minf(a.end.y, b.end.y) - maxf(a.position.y, b.position.y)
	return over_x >= -SLACK_M and over_z >= -SLACK_M and maxf(over_x, over_z) >= HubRoomSide.MIN_PASSAGE_M - SLACK_M


static func _area(raw: Variant, field: String, bounds: Dictionary[String, Rect2], seen: Array[Dictionary]) -> Variant:
	if typeof(raw) != TYPE_DICTIONARY:
		return "%s must be an object" % field
	for key: Variant in raw:
		if not KEYS.has(key):
			return "%s: unknown key \"%s\"" % [field, str(key)]
	var id: String = str(raw.get("id", ""))
	if id == "" or seen.any(func(area: Dictionary) -> bool: return area["id"] == id):
		return "%s: \"id\" must be given, each once" % field
	var room: String = str(raw.get("room", ""))
	if not bounds.has(room):
		return "%s: \"room\" must be one of %s" % [field, ", ".join(bounds.keys())]
	var values: Variant = raw.get("rect_m")
	if not HubRoomValues.is_vector(values, 4, -60.0, 60.0) or float(values[2]) <= float(values[0]) \
			or float(values[3]) <= float(values[1]):
		return "%s: \"rect_m\" must be [x_min, z_min, x_max, z_max]" % field
	var rect: Rect2 = Rect2(float(values[0]), float(values[1]), float(values[2]) - float(values[0]),
		float(values[3]) - float(values[1]))
	if not bounds[room].grow(SLACK_M).encloses(rect):
		return "%s (%s): \"rect_m\" is not inside \"%s\"" % [field, id, room]
	return {"id": id, "room": room, "rect": rect}


## The first area that cannot be reached from the first one, or "".
static func _unjoined(areas: Array[Dictionary]) -> String:
	var reached: Array[int] = [0]
	var pending: Array[int] = [0]
	while not pending.is_empty():
		var at: int = pending.pop_back()
		for i: int in areas.size():
			if not reached.has(i) and joined(areas[at]["rect"], areas[i]["rect"]):
				reached.append(i)
				pending.append(i)
	for i: int in areas.size():
		if not reached.has(i):
			return areas[i]["id"]
	return ""
