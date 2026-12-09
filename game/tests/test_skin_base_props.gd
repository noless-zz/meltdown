extends RefCounted

## The `base_props` skin target (#1991, part 3h of #1945; SKN-1, SKN-2,
## proposed SKN-6, GFX-2, PRF-4, ARC-3, ARC-4): the home base pieces marked in
## `data/hub/room.json` (the ship's cradle, the tool racks, the stations'
## pedestals, the shaft mouth's frame) take a pack's textures, live; under
## `default` nothing changes and no draw call or material is added; the
## station screens, the shaft mouth's amber rim and every unmarked piece
## sharing a marked one's material never read it; the test picture's arrow and
## F read the right way on a station frame's front. The pack checks are
## `test_skin_base_props_pack.gd`. Every test that applies a pack puts
## `default` back.

const ObjectUVTest := preload("res://tests/test_skin_object_uv.gd")
const ROOT: String = "user://skin_tests_base_props"
const PX: int = 16
const TARGET: String = Skins.BASE_PROPS_TARGET
## The pieces the issue names, by id: cradle, tool racks, the shaft mouth's frame.
const MARKED: Array[String] = ["rack_left_far", "shaft_post_left", "shaft_post_right", "shaft_lintel",
		"toolrack_board", "toolrack_shelf", "cradle_left", "cradle_right"]


## Writes pack `id` into `ROOT` with every `base_props` slot filled by
## `colour` (or the test picture), and `extra` merged into the manifest.
func _write_pack(id: String, colour: Variant, extra: Dictionary = {}) -> String:
	var dir: String = ROOT.path_join(id)
	DirAccess.make_dir_recursive_absolute(dir)
	var picture: Image = SkinTestImage.image(PX * 4) if colour == null else Image.create_empty(PX, PX, false, Image.FORMAT_RGBA8)
	if colour != null:
		picture.fill(colour)
	var slots: Dictionary = {}
	for kind: String in SkinSlots.TEXTURE_KINDS:
		var file: String = "%s.%s.png" % [TARGET, kind]
		picture.save_png(dir.path_join(file))
		slots["%s.%s" % [TARGET, kind]] = {"file": file, "source": "test", "generator": "none", "licence": "CC0-1.0"}
	var manifest: Dictionary = {"id": id, "name": id, "slots": slots}
	manifest.merge(extra, true)
	var out: FileAccess = FileAccess.open(dir.path_join(SkinPack.MANIFEST), FileAccess.WRITE)
	out.store_string(JSON.stringify(manifest))
	out.close()
	return dir


## Every material the room draws with, by the node that draws it.
func _materials(room: HubRoom) -> Dictionary:
	var found: Dictionary = {}
	var pending: Array[Node] = [room]
	while not pending.is_empty():
		var node: Node = pending.pop_back()
		pending.append_array(node.get_children())
		if node is GeometryInstance3D and (node as GeometryInstance3D).material_override != null:
			found[String(room.get_path_to(node))] = (node as GeometryInstance3D).material_override
	return found


func _reads_pack(material: Material) -> bool:
	return material is ShaderMaterial and (material as ShaderMaterial).get_shader_parameter("skin_use_albedo") == true \
			and (material as ShaderMaterial).get_shader_parameter("skin_albedo") == Skins.texture("%s.albedo" % TARGET)


## The `skin_rule` each merged vertex of `node` carries (CUSTOM1.w), by piece size.
func _vertex_rules(room: HubRoom, node: String) -> Array[float]:
	var arrays: Array = ((room.get_node(node) as MeshInstance3D).mesh as ArrayMesh).surface_get_arrays(0)
	var sizes: PackedFloat32Array = arrays[Mesh.ARRAY_CUSTOM1]
	var rules: Array[float] = []
	for index: int in range(3, sizes.size(), 4):
		if not rules.has(sizes[index]):
			rules.append(sizes[index])
	return rules


func test_the_base_props_slot_is_one_texture_only_target() -> String:
	var spec: Dictionary = Skins.slot_list()["targets"].get(TARGET, {})
	if spec.get("material") != "base_prop" or not is_equal_approx(float(spec.get("tile_m", 0.0)), 0.5) \
			or int(spec.get("texture_px", 0)) != 256 or spec.get("textures") != SkinSlots.TEXTURE_KINDS:
		return "the base_props target is %s" % spec
	return "" if SkinSlots.TEXTURES_ONLY.has("base_prop") else "the base_props target may take colour values"


## The room file marks the cradle, the tool racks, the shaft mouth's frame and
## every station; not the walls, the floor, the amber rim or the tools.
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
		if not bool(station["skin"]):
			return "station %s's frame is not marked" % station["id"]
	return ""


## PRF-4: under `default` no material of the room reads a texture, and the
## marks add no draw call and no material: the room costs what it costs with
## every mark taken out.
func test_under_default_the_room_reads_no_skin_and_costs_the_same() -> String:
	Skins.apply(Skins.DEFAULT_ID)
	var room: HubRoom = HubRoom.new()
	var problem: String = ""
	var found: Dictionary = _materials(room)
	for node: String in found:
		var material: ShaderMaterial = found[node] as ShaderMaterial
		for kind: String in SkinSlots.TEXTURE_KINDS:
			if problem == "" and material != null and material.get_shader_parameter("skin_use_%s" % kind) == true:
				problem = "%s reads skin_%s under default" % [node, kind]
	var text: String = FileAccess.get_file_as_string(HubRoomSpec.DEFAULT_FILE).replace(", \"skin\": true", "")
	var unmarked: HubRoom = HubRoom.new(HubRoomSpec.parse(text))
	var with_marks: Dictionary = room.cost()
	var without: Dictionary = unmarked.cost()
	if problem == "" and (with_marks["draw_calls"] != without["draw_calls"] or with_marks["materials"] != without["materials"]):
		problem = "the marks cost %s, the room without them %s" % [with_marks, without]
	room.free()
	unmarked.free()
	return problem


## A pack applied after the room is built dresses the marked pieces' materials
## with its textures and the slot's tile; `default` takes them off. The
## station screens, the amber rim, the walls, floor and ceiling never read it.
func test_a_pack_dresses_the_props_live_and_default_takes_it_off() -> String:
	Skins.apply(Skins.DEFAULT_ID)
	var room: HubRoom = HubRoom.new()
	var found: Dictionary = _materials(room)
	_write_pack("grey", Color(0.4, 0.4, 0.4))
	var problem: String = Skins.apply("grey", ROOT)
	var dressed: Array[String] = ["Detail_cradle", "Detail_beam", "Prop_rack_left_far", "Station_crew/Pedestal",
			"Station_launch/Pedestal"]
	for node: String in dressed:
		var material: ShaderMaterial = found[node] as ShaderMaterial
		for kind: String in SkinSlots.TEXTURE_KINDS:
			if problem == "" and (material.get_shader_parameter("skin_use_%s" % kind) != true \
					or material.get_shader_parameter("skin_%s" % kind) != Skins.texture("%s.%s" % [TARGET, kind])):
				problem = "%s does not read the pack's %s.%s" % [node, TARGET, kind]
		if problem == "" and not is_equal_approx(float(material.get_shader_parameter("skin_tile")), 0.5):
			problem = "%s: skin_tile %s, the slot's is 0.5" % [node, material.get_shader_parameter("skin_tile")]
	for node: String in found:
		var kept: bool = node.ends_with("/Screen") or node.ends_with("/Frame") or node == "Detail_shaft_light" \
				or node in ["Floor", "Ceiling", "WallLeft", "WallBack", "Detail_tool", "Detail_marking", "Prop_cradle_pad"]
		if problem == "" and kept and _reads_pack(found[node]):
			problem = "%s reads the base_props pack" % node
	Skins.apply(Skins.DEFAULT_ID)
	for node: String in dressed:
		if problem == "" and (found[node] as ShaderMaterial).get_shader_parameter("skin_use_albedo") == true:
			problem = "default left the pack on %s" % node
	room.free()
	return problem


## On a dressed material only the marked pieces read the pack: they carry the
## object rule, an unmarked piece of the same material none, and the walls
## merged with the side room keep the room-inside rule.
func test_only_the_marked_pieces_carry_the_object_rule() -> String:
	var room: HubRoom = HubRoom.new()
	var problem: String = ""
	var rules: Dictionary = {
		"Detail_beam": [HubRoomSkin.RULE_NONE, HubRoomSkin.RULE_OBJECT],
		"Detail_cradle": [HubRoomSkin.RULE_NONE, HubRoomSkin.RULE_OBJECT],
		"Detail_shaft_light": [HubRoomSkin.RULE_NONE],
		"WallLeft": [HubRoomSkin.RULE_FACE],
	}
	for node: String in rules:
		var seen: Array[float] = _vertex_rules(room, node)
		seen.sort()
		if problem == "" and str(seen) != str(rules[node]):
			problem = "%s's pieces carry rules %s, expected %s" % [node, seen, rules[node]]
	var parts: Dictionary = {"Prop_rack_left_far": HubRoomSkin.RULE_OBJECT, "Prop_workbench_base": HubRoomSkin.RULE_NONE,
			"Station_fit/Pedestal": HubRoomSkin.RULE_OBJECT, "Ceiling": HubRoomSkin.RULE_NONE,
			"WallRight": HubRoomSkin.RULE_FACE, "Floor": HubRoomSkin.RULE_FACE}
	for node: String in parts:
		var rule: Variant = (room.get_node(node) as GeometryInstance3D).get_instance_shader_parameter("skin_rule")
		if problem == "" and (rule == null or not is_equal_approx(float(rule), float(parts[node]))):
			problem = "%s has skin_rule %s, expected %s" % [node, rule, parts[node]]
	room.free()
	return problem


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


## SKN-6: on a station frame's front, the side facing the seated pilot, the
## test picture reads as drawn; likewise on the cradle's outer side and the
## shaft post's front, in each piece's own space.
func test_the_test_picture_reads_right_on_a_station_frame() -> String:
	var room: HubRoom = HubRoom.new()
	var checker: ObjectUVTest = ObjectUVTest.new()
	var tile: float = float(Skins.slot_list()["targets"][TARGET]["tile_m"])
	var picture: Image = SkinTestImage.image()
	var problem: String = ""
	for station: Dictionary in room.spec.stations:
		var node: Node3D = room.get_node("Station_%s" % station["id"]) as Node3D
		var pedestal: MeshInstance3D = node.get_node("Pedestal") as MeshInstance3D
		if problem == "" and not pedestal.transform.basis.is_equal_approx(Basis.IDENTITY):
			problem = "the %s pedestal is turned in its station" % station["id"]
		# The front, +Z of the station, faces the seat at the room's origin.
		var to_seat: Vector3 = -node.position
		to_seat.y = 0.0
		if problem == "" and node.basis.z.dot(to_seat.normalized()) < 0.99:
			problem = "the %s station's front does not face the seat" % station["id"]
		var size: Vector3 = (pedestal.mesh as BoxMesh).size
		var at: Vector3 = Vector3(0.0, 0.0, size.z * 0.5)
		if problem == "":
			problem = checker._seen_reads_right(picture, at, Vector3.BACK, checker._viewer(Vector3.BACK), tile,
					"the %s frame's front" % station["id"])
	var sides: Dictionary = {"cradle_left": Vector3.LEFT, "shaft_post_left": Vector3.BACK, "shaft_lintel": Vector3.BACK}
	for id: String in sides:
		for piece: Dictionary in room.spec.details:
			if piece["id"] == id and problem == "":
				var normal: Vector3 = sides[id]
				problem = checker._seen_reads_right(picture, normal * (piece["size"] as Vector3) * 0.5, normal,
						checker._viewer(normal), tile, "the %s's side" % id)
	room.free()
	return problem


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


## The skin preview shows the props in a base view (the base has no emergency
## look in the game, so the view is lit normally only), and the test picture
## is put on them.
func test_the_preview_has_a_base_props_view_the_test_image_fills() -> String:
	var views: Dictionary = SkinPreviewViews.load_file(SkinPreviewViews.DEFAULT_FILE)
	if views.has("error"):
		return views["error"]
	for view: Dictionary in views["views"]:
		if (view["targets"] as Array).has(TARGET):
			if view["place"] != SkinPreviewViews.PLACE_BASE:
				return "the %s view is not in the base" % view["id"]
			return "" if SkinTestImage.shows_on(view) and SkinTestImage.TARGETS.has(TARGET) \
					else "the test picture is not put on the props"
	return "no preview view shows the base props"
