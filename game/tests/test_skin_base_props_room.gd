extends RefCounted

## The `base_props` skin target's room-file and shader checks (#1991, part 3h
## of #1945; SKN-1, SKN-6): `data/hub/room.json` marks exactly the named
## props and every station, a bad mark is refused with the reason, and the
## merged details carry each piece's rule and turn into the worn surface,
## which lays a marked piece by the object rule. None of these builds a pack,
## so they live apart from `test_skin_base_props.gd` (split by #2117 to keep
## both under the file-size limit).

## The pieces the issue names, by id: cradle, tool racks, the shaft mouth's frame.
const MARKED: Array[String] = ["rack_left_far", "shaft_post_left", "shaft_post_right", "shaft_lintel",
		"toolrack_board", "toolrack_shelf", "cradle_left", "cradle_right"]


## The room file marks the cradle, the tool racks, the shaft mouth's frame and
## every station with a console; not the walls, the floor, the amber rim or the tools.
func test_the_room_marks_the_named_props_and_nothing_else() -> String:
	var spec: HubRoomSpec = HubRoomSpec.load_shipped()
	var marked: Array[String] = []
	for piece: Dictionary in spec.props + spec.details:
		if bool(piece["skin"]):
			marked.append(String(piece["id"]))
	marked.sort()
	var wanted: Array[String] = MARKED.duplicate()
	wanted.sort()
	if marked != wanted:
		return "the room marks %s, expected %s" % [marked, wanted]
	for station: Dictionary in spec.stations:
		if not bool(station["skin"]) and not HubRoomWallStation.is_on(station) and not HubRoomParts.is_free(station):
			return "station %s's frame is not marked" % station["id"]
	return ""


## The worn surface lays a marked part by the object rule in its own space,
## and only a part whose rule lets it reads the pack at all.
func test_the_worn_surface_uses_the_object_rule_for_props() -> String:
	var shader: String = FileAccess.get_file_as_string("res://view/hub_room_wear.gdshaderinc")
	for line: String in ["#include \"%s\"" % SkinObjectUV.SHADER_INCLUDE,
			"skin_uv = skin_object_uv(p, outward) / skin_tile;", "bool outside = piece_skin > 1.5;",
			"vec3 colour = skinned && skin_use_albedo ? texture(skin_albedo, skin_uv).rgb : albedo;",
			"if (skinned && skin_use_emission) {"]:
		if not shader.contains(line):
			return "the worn surface lacks \"%s\"" % line
	var detail: String = FileAccess.get_file_as_string("res://view/hub_room_detail.gdshader")
	if not detail.contains("piece_skin = CUSTOM1.w;") or not detail.contains("mat3 turn = piece_turn(CUSTOM3);"):
		return "the merged details do not pass each piece's rule and turn"
	return ""


## The detail shader's turn from a piece's quaternion is the piece's basis.
func test_a_merged_piece_carries_its_turn() -> String:
	var spec: HubRoomSpec = HubRoomSpec.load_shipped()
	for piece: Dictionary in spec.details:
		if piece["id"] != "cradle_left":
			continue
		var arrays: Array = HubRoomDetails.merged_arrays([piece])
		var turns: PackedFloat32Array = arrays[Mesh.ARRAY_CUSTOM3]
		var q: Quaternion = Quaternion(turns[0], turns[1], turns[2], turns[3])
		# The shader's `piece_turn` columns, written out as there.
		var x: Vector3 = Vector3(1.0 - 2.0 * (q.y * q.y + q.z * q.z), 2.0 * (q.x * q.y + q.z * q.w), 2.0 * (q.x * q.z - q.y * q.w))
		var z: Vector3 = Vector3(2.0 * (q.x * q.z + q.y * q.w), 2.0 * (q.y * q.z - q.x * q.w), 1.0 - 2.0 * (q.x * q.x + q.y * q.y))
		var at: Basis = HubRoomDetails.placed(piece).basis
		if not x.is_equal_approx(at.x) or not z.is_equal_approx(at.z):
			return "the cradle's turn draws x %s z %s, the piece is x %s z %s" % [x, z, at.x, at.z]
		return ""
	return "no cradle_left detail"


## A mark on a frame prop, on a piece of a plain material or one that is not
## true or false is refused with the reason.
func test_a_bad_mark_is_refused() -> String:
	var cases: Array[Array] = [
		["props", "tavern_doorway", true, "a frame takes no skin"],
		["props", "lamp_key", true, "needs a material with wear, edge or panel_m"],
		["details", "gantry_hook", 1, "\"skin\" must be true or false"],
	]
	for case: Array in cases:
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(HubRoomSpec.DEFAULT_FILE))
		for piece: Dictionary in data[case[0]]:
			if piece["id"] == case[1]:
				piece["skin"] = case[2]
		var spec: HubRoomSpec = HubRoomSpec.parse(JSON.stringify(data))
		if not spec.error.contains(case[3]):
			return "a bad mark on %s gave \"%s\", expected \"%s\"" % [case[1], spec.error, case[3]]
	var plain: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(HubRoomSpec.DEFAULT_FILE))
	plain["stations"][0]["console"] = "screen"
	var refused: String = HubRoomSpec.parse(JSON.stringify(plain)).error
	return "" if refused.contains("needs a console material") else "a marked station on a plain console gave \"%s\"" % refused
