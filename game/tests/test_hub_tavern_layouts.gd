extends RefCounted

## The tavern's named layouts (#2535, for #2520; CRW-1, CRW-2, ARC-4, PRF-1):
## the shipped tavern is the hall, at least 600 m² of floor, behind the doorway
## where it always stood; the tavern as it was is the layout "snug", which still
## loads and builds; the main room and its stations are the same whichever
## layout the tavern has; and the hall, taller and wider than the main room's
## wall, is closed where the main wall does not reach.

const ROOM_FILE: String = "res://data/hub/room.json"
const HALL: String = "hall"
const SNUG: String = "snug"
const MIN_HALL_FLOOR_M2: float = 600.0
## The doorway as it stood before the hall (#1767): the frame prop and the opening it cuts.
const DOOR_POSITION: Vector3 = Vector3(-3.55, -0.1, 0.7)
const DOOR_SIZE: Vector3 = Vector3(1.2, 2.2, 0.3)
const OPENING: Dictionary = {"wall": "left", "from": 0.2, "to": 1.2, "height": 2.1}


func _with_layout(name: String) -> HubRoomSpec:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ROOM_FILE))
	data["side_rooms"][0]["layout"] = name
	return HubRoomSpec.parse(JSON.stringify(data))


func test_the_shipped_tavern_is_the_hall_and_both_layouts_load_and_build() -> String:
	var shipped: HubRoomSpec = HubRoomSpec.load_shipped()
	if shipped.error != "" or shipped.side_rooms[0]["layout"] != HALL:
		return "the shipped tavern is not the hall: layout \"%s\", error \"%s\"" % [
			shipped.side_rooms[0].get("layout", ""), shipped.error]
	var names: Array[String] = HubTavernLayouts.names()
	if not names.has(HALL) or not names.has(SNUG):
		return "the layouts are %s; expected %s and %s" % [names, HALL, SNUG]
	for name: String in names:
		var spec: HubRoomSpec = _with_layout(name)
		if spec.error != "":
			return "the %s layout is refused: %s" % [name, spec.error]
		var planned: Variant = HubTavernPlaces.plan(HubTavernCrowdSpec.load_shipped(), spec)
		if planned is String:
			return "the %s layout seats no crowd: %s" % [name, planned]
		var room: HubRoom = HubRoom.new(spec)
		var problem: String = ""
		for node_name: String in [HubRoomShell.SIDE_FLOOR, HubRoomShell.SIDE_CEILING, "WallLeft", "Prop_tavern_bar",
				"Prop_tavern_doorway"]:
			if room.get_node_or_null(node_name) == null:
				problem = "the %s layout builds no %s" % [name, node_name]
		if problem == "" and (room.crowd == null or room.light_count() > HubRoomSpec.MAX_LIGHTS):
			problem = "the %s layout has no crowd or %d lights" % [name, room.light_count()]
		room.free()
		if problem != "":
			return problem
	return ""


func test_the_hall_has_at_least_600_square_metres_of_floor() -> String:
	var spec: HubRoomSpec = HubRoomSpec.load_shipped()
	var tavern: Rect2 = spec.side_rooms[0]["rect"]
	if tavern.get_area() < MIN_HALL_FLOOR_M2:
		return "the hall is %.0f m², under %.0f" % [tavern.get_area(), MIN_HALL_FLOOR_M2]
	var walkable: float = 0.0
	for area: Dictionary in spec.floor_areas:
		if area["room"] == "tavern":
			walkable = maxf(walkable, (area["rect"] as Rect2).get_area())
	if walkable < MIN_HALL_FLOOR_M2:
		return "the hall's largest walkable area is %.0f m², under %.0f" % [walkable, MIN_HALL_FLOOR_M2]
	var snug: Rect2 = _with_layout(SNUG).side_rooms[0]["rect"]
	return "" if snug.get_area() < tavern.get_area() else "the snug (%s) is not smaller than the hall (%s)" % [snug, tavern]


func test_the_doorway_is_where_it_was_in_both_layouts() -> String:
	for name: String in [HALL, SNUG]:
		var spec: HubRoomSpec = _with_layout(name)
		var door: Dictionary = {}
		for prop: Dictionary in spec.props:
			if prop["id"] == "tavern_doorway":
				door = prop
		if door.is_empty() or not (door["position"] as Vector3).is_equal_approx(DOOR_POSITION) \
				or not (door["size"] as Vector3).is_equal_approx(DOOR_SIZE):
			return "the %s layout moved the doorway: %s" % [name, door]
		var opening: Dictionary = spec.side_rooms[0]["opening"]
		for key: String in OPENING:
			var same: bool = opening[key] == OPENING[key] if key == "wall" else is_equal_approx(float(opening[key]),
				float(OPENING[key]))
			if not same:
				return "the %s layout's opening is %s, not %s" % [name, opening, OPENING]
	return ""


func test_the_main_room_and_its_stations_do_not_move_with_the_layout() -> String:
	var hall: HubRoomSpec = _with_layout(HALL)
	var snug: HubRoomSpec = _with_layout(SNUG)
	if hall.size != snug.size or hall.centre != snug.centre or hall.eye_height != snug.eye_height:
		return "the main room differs between the layouts"
	if hall.stations != snug.stations:
		return "the stations differ between the layouts"
	var main_props: Array[Array] = [[], []]
	for i: int in 2:
		for prop: Dictionary in (hall if i == 0 else snug).props:
			if not str(prop["id"]).begins_with("tavern_") or prop["id"] == "tavern_doorway":
				main_props[i].append(prop)
	if main_props[0] != main_props[1]:
		return "the main room's props differ between the layouts"
	var main: Rect2 = HubRoomSide.main_rect(hall)
	for piece: Dictionary in hall.props + hall.details:
		var at: Vector3 = piece["position"]
		if str(piece["id"]).begins_with("tavern_") and piece["id"] != "tavern_doorway" and main.has_point(Vector2(at.x, at.z)):
			return "the hall puts %s in the main room" % piece["id"]
	return ""


func test_the_hall_is_closed_past_and_above_the_main_wall() -> String:
	var spec: HubRoomSpec = HubRoomSpec.load_shipped()
	var tavern: Dictionary = spec.side_rooms[0]
	var rect: Rect2 = tavern["rect"]
	var main: Rect2 = HubRoomSide.main_rect(spec)
	if rect.position.y >= main.position.y or rect.end.y <= main.end.y or (tavern["size"] as Vector3).y <= spec.size.y:
		return "the hall %s does not run past and above the main wall; nothing to check" % rect
	var walls: Array = HubRoomShell.wall_pieces(spec)["left"]
	var x_in: float = main.position.x - 0.6
	var x_out: float = main.position.x + 0.4
	var high: float = -spec.eye_height + spec.size.y + 1.0
	var cases: Dictionary[String, Array] = {
		"past the main wall's front end": [Vector3(x_in, 0.0, main.position.y - 2.0), Vector3(x_out, 0.0, main.position.y - 2.0)],
		"past the main wall's back end": [Vector3(x_in, 0.0, main.end.y + 2.0), Vector3(x_out, 0.0, main.end.y + 2.0)],
		"above the main room": [Vector3(x_in, high, main.get_center().y), Vector3(x_out, high, main.get_center().y)],
	}
	for name: String in cases:
		var segment: Array[Vector3] = []
		segment.assign(cases[name])
		if not _hits(walls, segment):
			return "the hall is open %s" % name
	var middle: float = (float(tavern["opening"]["from"]) + float(tavern["opening"]["to"])) * 0.5
	if _hits(walls, [Vector3(x_in, 0.0, middle), Vector3(x_out, 0.0, middle)]):
		return "a wall piece stands in the doorway"
	return ""


func test_layout_faults_are_refused_with_the_field_named() -> String:
	var cases: Dictionary[String, Array] = {
		"a layout not in the file": [func(data: Dictionary) -> void: data["side_rooms"][0]["layout"] = "cellar",
			"side_rooms[0].layout"],
		"a layout and a size": [func(data: Dictionary) -> void: data["side_rooms"][0]["size_m"] = [6.0, 2.8, 7.0],
			"takes its \"along_m\" and \"size_m\""],
		"a layout that is no name": [func(data: Dictionary) -> void: data["side_rooms"][0]["layout"] = 3,
			"side_rooms[0].layout"],
	}
	for name: String in cases:
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ROOM_FILE))
		cases[name][0].call(data)
		var error: String = HubRoomSpec.parse(JSON.stringify(data)).error
		if not error.contains(cases[name][1]):
			return "%s gave \"%s\", expected it to say %s" % [name, error, cases[name][1]]
	var merged: Dictionary = {"side_rooms": [{"id": "tavern", "layout": HALL}], "props": [], "details": [],
		"lights": [], "floor_areas": []}
	var missing: String = HubTavernLayouts.apply(merged, "res://data/hub/no_such_layouts.json")
	if not missing.contains("no tavern layout file"):
		return "a missing layout file gave \"%s\"" % missing
	return ""


func _hits(pieces: Array, segment: Array[Vector3]) -> bool:
	for piece: Dictionary in pieces:
		var to_piece: Transform3D = HubRoomDetails.placed(piece).affine_inverse()
		if HubRoomSight.segment_hits_box(to_piece * segment[0], to_piece * segment[1], (piece["size"] as Vector3) * 0.5):
			return true
	return false
