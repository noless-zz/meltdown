extends RefCounted

## The home base layout (#1767, part 1 of #1757; CRW-2, GFX-2, ARC-3, ARC-4):
## the tavern off the main room through the `tavern_doorway` frame, the props
## later parts find by id, and the walkable floor areas, each inside its room
## and all joined through the doorway. Misspelt or unknown ids are refused with
## the field named.

const ROOM_FILE: String = "res://data/hub/room.json"
const EYE_Y: float = 0.0


func _shipped() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(ROOM_FILE))


func _prop(data: Dictionary, id: String) -> Dictionary:
	for prop: Dictionary in data["props"]:
		if prop.get("id") == id:
			return prop
	return {}


func test_the_shipped_room_has_the_tavern_through_its_doorway() -> String:
	var spec: HubRoomSpec = HubRoomSpec.load_shipped()
	if spec.error != "":
		return "the shipped room is rejected: %s" % spec.error
	if spec.side_rooms.size() != 1 or spec.side_rooms[0]["id"] != "tavern":
		return "the side rooms are %s, expected the tavern" % [spec.side_rooms]
	var tavern: Dictionary = spec.side_rooms[0]
	if tavern["doorway"] != "tavern_doorway":
		return "the tavern opens through %s" % tavern["doorway"]
	var opening: Dictionary = tavern["opening"]
	var wide: float = float(opening["to"]) - float(opening["from"])
	if wide < HubRoomSide.MIN_PASSAGE_M or float(opening["height"]) < HubRoomSide.MIN_DOOR_HEIGHT_M:
		return "the doorway opens %.2f m by %.2f m" % [wide, opening["height"]]
	if HubRoomSide.main_rect(spec).intersects(tavern["rect"]):
		return "the tavern overlaps the main room"
	var furniture: Array[String] = []
	for prop: Dictionary in spec.props:
		if (tavern["rect"] as Rect2).has_point(Vector2(prop["position"].x, prop["position"].z)):
			furniture.append(prop["id"])
	if not furniture.has("tavern_bar") or furniture.filter(func(id: String) -> bool: return id.begins_with("tavern_table")).size() < 2:
		return "the tavern holds %s; expected a bar counter and tables" % [furniture]
	return ""


func test_every_place_later_parts_find_is_a_prop_once() -> String:
	var spec: HubRoomSpec = HubRoomSpec.load_shipped()
	var found: Dictionary[String, Dictionary] = {}
	for prop: Dictionary in spec.props:
		if HubRoomPlaces.ANCHOR_IDS.has(prop["id"]):
			if found.has(prop["id"]):
				return "%s is given twice" % prop["id"]
			found[prop["id"]] = prop
	for id: String in HubRoomPlaces.ANCHOR_IDS:
		if not found.has(id):
			return "no prop %s" % id
	if (found["workbench_bench"]["position"] as Vector3).x <= 0.5:
		return "the bench is not on the pilot's right"
	var main: Rect2 = HubRoomSide.main_rect(spec)
	var board: Vector3 = found["log_billboard"]["position"]
	var board_size: Vector3 = found["log_billboard"]["size"]
	if absf(board.x - main.position.x) > 0.1 or board_size.y < 1.0 or board_size.z < 1.5:
		return "the billboard is not a large panel on the left wall: %s, %s" % [board, board_size]
	var door: Vector3 = found["hangar_door"]["position"]
	if absf(door.z - main.end.y) > 0.1 or (found["hangar_door"]["size"] as Vector3).y < 2.0:
		return "the hangar door is not a door in the back wall: %s" % door
	var room: HubRoom = HubRoom.new(spec)
	var problem: String = ""
	for id: String in HubRoomPlaces.ANCHOR_IDS:
		if room.get_node_or_null("Prop_%s" % id) == null:
			problem = "Prop_%s was not built" % id
	room.free()
	return problem


func test_every_floor_area_lies_in_its_room_and_all_are_joined() -> String:
	var spec: HubRoomSpec = HubRoomSpec.load_shipped()
	var rooms: Dictionary[String, Rect2] = {HubRoomFloor.MAIN: HubRoomSide.main_rect(spec)}
	for side: Dictionary in spec.side_rooms:
		rooms[side["id"]] = side["rect"]
		rooms[side["doorway"]] = HubRoomSide.opening_rect(spec, side["opening"])
	var reached: Array[String] = []
	for area: Dictionary in spec.floor_areas:
		if not (rooms[area["room"]] as Rect2).grow(0.001).encloses(area["rect"]):
			return "%s lies outside %s" % [area["id"], area["room"]]
		reached.append(area["room"])
	for room: String in rooms:
		if not reached.has(room):
			return "no floor area in %s" % room
	var doorway: Rect2 = rooms["tavern_doorway"]
	var main_side: bool = spec.floor_areas.any(func(area: Dictionary) -> bool:
		return area["room"] == HubRoomFloor.MAIN and HubRoomFloor.joined(area["rect"], doorway))
	var tavern_side: bool = spec.floor_areas.any(func(area: Dictionary) -> bool:
		return area["room"] == "tavern" and HubRoomFloor.joined(area["rect"], doorway))
	if not main_side or not tavern_side:
		return "the doorway does not join the main room (%s) to the tavern (%s)" % [main_side, tavern_side]
	var data: Dictionary = _shipped()
	data["floor_areas"][0]["rect_m"][0] = -3.0  # The main room's area stops short of the doorway.
	var cut: String = HubRoomSpec.parse(JSON.stringify(data)).error
	return "" if cut.contains("floor_areas") and cut.contains("cannot be reached") else \
		"floor areas apart from the doorway gave: \"%s\"" % cut


func test_the_wall_is_open_at_the_doorway_and_closed_beside_it() -> String:
	var spec: HubRoomSpec = HubRoomSpec.load_shipped()
	var tavern: Dictionary = spec.side_rooms[0]
	var opening: Dictionary = tavern["opening"]
	var middle: float = (float(opening["from"]) + float(opening["to"])) * 0.5
	var main: Rect2 = HubRoomSide.main_rect(spec)
	var walls: Array = HubRoomShell.wall_pieces(spec)["left"]
	var through: Array[Vector3] = [Vector3(main.position.x + 0.5, EYE_Y, middle), Vector3(main.position.x - 0.5, EYE_Y, middle)]
	var beside: Array[Vector3] = [Vector3(main.position.x + 0.5, EYE_Y, -4.0), Vector3(main.position.x - 0.5, EYE_Y, -4.0)]
	var behind: Array[Vector3] = [Vector3(main.position.x + 0.5, EYE_Y, -1.5), Vector3(main.position.x - 0.5, EYE_Y, -1.5)]
	if _hits(walls, through):
		return "a wall piece stands in the doorway"
	if not _hits(walls, beside) or not _hits(walls, behind):
		return "the wall is open away from the doorway"
	var far: Rect2 = tavern["rect"]
	if not _hits(walls, [Vector3(far.get_center().x, EYE_Y, far.get_center().y), Vector3(far.position.x - 0.5, EYE_Y,
			far.get_center().y)]):
		return "the tavern has no far wall"
	var room: HubRoom = HubRoom.new(spec)
	var problem: String = ""
	for node_name: String in ["WallLeft", HubRoomShell.SIDE_FLOOR, HubRoomShell.SIDE_CEILING, "Prop_tavern_doorway"]:
		var part: MeshInstance3D = room.get_node_or_null(node_name) as MeshInstance3D
		if part == null or part.layers != HubRoom.LAYER_BIT:
			problem = "%s is missing or off the room's layer" % node_name
		elif part.material_override is ShaderMaterial and (part.material_override as ShaderMaterial).shader != HubRoomParts.DETAIL_SHADER:
			problem = "%s is merged but wears the single-part surface" % node_name
	room.free()
	return problem


static func _side_room_off_its_doorway(data: Dictionary) -> void:
	data["side_rooms"][0] = {"id": "tavern", "wall": "left", "along_m": -4.0, "size_m": [6.0, 2.8, 2.0],
		"doorway": "tavern_doorway"}
	data["stations"][0]["on"] = "coop_board"  # The Crew's board is one of the layout's props (#3065).


func test_misspelt_or_unknown_ids_are_refused_with_the_field_named() -> String:
	var cases: Dictionary[String, Array] = {
		"a misspelt billboard": [func(data: Dictionary) -> void: _prop(data, "log_billboard")["id"] = "log_bilboard",
			"misspelt \"log_billboard\""],
		"an id with a space": [func(data: Dictionary) -> void: _prop(data, "hangar_door")["id"] = "Hangar Door",
			"snake_case"],
		"an id given twice": [func(data: Dictionary) -> void: _prop(data, "lamp_key")["id"] = "tavern_table_0",
			"given twice"],
		"a place as a detail": [func(data: Dictionary) -> void: (data["details"][0] as Dictionary)["id"] = "workbench_bench",
			"details[0]"],
		"a doorway that is no prop": [func(data: Dictionary) -> void: data["side_rooms"][0]["doorway"] = "tavern_door",
			"side_rooms[0].doorway"],
		"a doorway that is a box": [func(data: Dictionary) -> void: _prop(data, "tavern_doorway")["shape"] = "box",
			"shape \"frame\""],
		"a doorway off the wall": [func(data: Dictionary) -> void: _prop(data, "tavern_doorway")["position_m"] = [-2.5, -0.1, 0.7],
			"does not stand in the left wall"],
		"a side room of no kind": [func(data: Dictionary) -> void: data["side_rooms"][0]["id"] = "taverne", "side_rooms[0]"],
		"a side room with a colour": [func(data: Dictionary) -> void: data["side_rooms"][0]["colour"] = [1, 0, 0],
			"unknown key"],
		"a side room off its doorway": [_side_room_off_its_doorway,
			"runs past the side room's wall"],
		"an area in no room": [func(data: Dictionary) -> void: data["floor_areas"][0]["room"] = "cellar", "floor_areas[0]"],
		"an area outside its room": [func(data: Dictionary) -> void: data["floor_areas"][0]["rect_m"] = [-3.5, -0.6, 2.9, 2.5],
			"floor_areas[0]"],
		"a frame as a detail": [func(data: Dictionary) -> void: (data["details"][0] as Dictionary)["shape"] = "frame",
			"details[0]"],
	}
	for name: String in cases:
		var data: Dictionary = _shipped()
		cases[name][0].call(data)
		var error: String = HubRoomSpec.parse(JSON.stringify(data)).error
		if not error.contains(cases[name][1]):
			return "%s gave \"%s\", expected it to say %s" % [name, error, cases[name][1]]
	if HubRoomPlaces.id_problem("hangar_door_head", false) != "" or HubRoomPlaces.id_problem("crate_a", false) != "":
		return "a piece of a place, or an ordinary id, was refused"
	return ""


func _hits(pieces: Array, segment: Array[Vector3]) -> bool:
	for piece: Dictionary in pieces:
		var to_piece: Transform3D = HubRoomDetails.placed(piece).affine_inverse()
		if HubRoomSight.segment_hits_box(to_piece * segment[0], to_piece * segment[1], (piece["size"] as Vector3) * 0.5):
			return true
	return false
