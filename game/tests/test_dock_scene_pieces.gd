extends RefCounted

## The docking scene reads as the base's bay (#2545, CRW-2, CMF-8, NAM-3,
## ARC-4): in the carrier's hangar its bay doors, cradle and clamps are built
## from `dock_scene.json` in the home base room's own materials; the clamps
## close, the cradle settles under the ship only on presets 2 to 4, the doors
## seal the port as the clamps shut, and a piece on or in front of another
## draws over it.

const FRAME: float = 1.0 / 72.0


static func _node(dock: DockScene, piece_name: String) -> MeshInstance3D:
	for each: MeshInstance3D in dock.bay_pieces():
		if each.name == piece_name:
			return each
	return null


func test_the_shipped_scene_has_a_bay_door_a_cradle_and_clamps_in_the_rooms_materials() -> String:
	var look: Dictionary = DockScene.load_file()
	if look.has("error"):
		return "the shipped dock scene is rejected: %s" % look["error"]
	var room: HubRoomSpec = HubRoomSpec.load_shipped()
	var dock: DockScene = DockScene.new(look)
	var result: String = ""
	for role: String in ["bay_door", "cradle", "clamp"]:
		var names: Array[String] = DockScenePieces.named(look["pieces"], role)
		if names.is_empty():
			result = "no %s piece in the shipped scene" % role
		for piece_name: String in names:
			var node: MeshInstance3D = _node(dock, piece_name)
			if result != "":
				break
			if node == null:
				result = "%s \"%s\" was not built" % [role, piece_name]
			elif not room.materials.has(str(node.get_meta("material", ""))):
				result = "%s uses \"%s\", not a room material" % [piece_name, node.get_meta("material", "")]
			else:
				var want: Color = DockScenePieces.shown_color(room.materials[node.get_meta("material")])
				var got: Color = (node.material_override as StandardMaterial3D).albedo_color
				if not Color(got.r, got.g, got.b).is_equal_approx(want):
					result = "%s shows %s, its room material %s" % [piece_name, got, want]
	dock.free()
	return result


func test_a_piece_in_a_material_the_room_lacks_is_rejected() -> String:
	var room: HubRoomSpec = HubRoomSpec.load_shipped()
	var raw: Array = [
		{"name": "Door", "role": "bay_door", "material": "no_such_paint", "size_m": [1, 1, 1], "at_m": [0, 0, 0]},
		{"name": "Cradle", "role": "cradle", "material": "cradle", "size_m": [1, 1, 1], "at_m": [0, 0, 0]},
		{"name": "Clamp", "role": "clamp", "material": "marking", "size_m": [1, 1, 1], "at_m": [0, 0, 0]}]
	var read: Variant = DockScenePieces.parse(raw, room.materials)
	if not read is String or not "no_such_paint" in str(read):
		return "an unknown material was accepted: %s" % str(read)
	raw[0]["material"] = "wall"
	if DockScenePieces.parse(raw, room.materials) is String:
		return "a good piece list was rejected: %s" % DockScenePieces.parse(raw, room.materials)
	raw.remove_at(1)
	read = DockScenePieces.parse(raw, room.materials)
	if not read is String or not "cradle" in str(read):
		return "a scene without a cradle was accepted: %s" % str(read)
	return ""


func test_the_clamps_close_and_the_cradle_settles_on_a_flying_preset() -> String:
	var dock: DockScene = DockScene.new()
	var result: String = _moves_over_the_flight(dock, false)
	dock.free()
	return result


func test_on_preset_1_the_cradle_stays_put_and_the_clamps_still_close() -> String:
	var dock: DockScene = DockScene.new()
	var result: String = _moves_over_the_flight(dock, true)
	dock.free()
	return result


func test_the_bay_doors_seal_the_port_as_the_clamps_shut() -> String:
	for preset: int in [1, 3]:
		var dock: DockScene = DockScene.new()
		var doors: Array[Dictionary] = _pieces(dock, "bay_door")
		dock.start(preset, Transform3D.IDENTITY)
		var result: String = ""
		for piece: Dictionary in doors:
			var node: MeshInstance3D = _node(dock, piece["name"])
			if not node.position.is_equal_approx(DockScenePieces.position(piece, 0.0)) or piece["moves"] != "clamps":
				result = "preset %d: %s is not open with the clamps at the start" % [preset, piece["name"]]
		var t: float = 0.0
		while result == "" and t < dock.motion.flight_seconds + 0.1:
			dock.advance(FRAME)
			t += FRAME
		dock.show_at(1.0)
		var hangar: Dictionary = dock.hangar_look
		var port_w: float = float(hangar["port_half_width_m"])
		for piece: Dictionary in doors:
			var node: MeshInstance3D = _node(dock, piece["name"])
			if result == "" and not node.position.is_equal_approx(piece["at_m"]):
				result = "preset %d: %s is not shut once the clamps are: %s" % [preset, piece["name"], node.position]
		# Shut, the leaves meet in the middle and reach past the port's sides.
		var leaves: Array[Dictionary] = doors.filter(func(p: Dictionary) -> bool: return p["material"] == "door")
		var left: float = INF
		var right: float = -INF
		for piece: Dictionary in leaves:
			left = minf(left, (piece["at_m"] as Vector3).x - (piece["size_m"] as Vector3).x * 0.5)
			right = maxf(right, (piece["at_m"] as Vector3).x + (piece["size_m"] as Vector3).x * 0.5)
		if result == "" and (leaves.size() < 2 or left > -port_w or right < port_w):
			result = "the shut doors span %.2f..%.2f m, not the port's %.2f m either side" % [left, right, port_w]
		dock.free()
		if result != "":
			return result
	return ""


static func _pieces(dock: DockScene, role: String) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for piece: Dictionary in dock.look["pieces"]:
		if piece["role"] == role:
			found.append(piece)
	return found


## Plays the whole flight; the clamps go from open to shut, and the cradle
## rises to the ship unless `still`, when it is settled on every frame.
static func _moves_over_the_flight(dock: DockScene, still: bool) -> String:
	dock.start(1 if still else 2, Transform3D.IDENTITY)
	var cradle: Array[Dictionary] = _pieces(dock, "cradle").filter(func(p: Dictionary) -> bool: return p["moves"] == "settle")
	var clamps: Array[Dictionary] = _pieces(dock, "clamp")
	if cradle.is_empty() or clamps.is_empty():
		return "the shipped scene has no settling cradle or no clamp"
	var first_clamp: Vector3 = _node(dock, clamps[0]["name"]).position
	var first_cradle: Vector3 = _node(dock, cradle[0]["name"]).position
	if not first_clamp.is_equal_approx(DockScenePieces.position(clamps[0], 0.0)):
		return "the clamps start shut"
	var t: float = 0.0
	while t < dock.motion.flight_seconds + 0.5:
		dock.advance(FRAME)
		dock.show_at(1.0)
		t += FRAME
		var at: Vector3 = _node(dock, cradle[0]["name"]).position
		if still and not at.is_equal_approx(DockScenePieces.position(cradle[0], 1.0)):
			return "at %.2f s the cradle moved on preset 1" % t
	var clamp_end: Vector3 = _node(dock, clamps[0]["name"]).position
	var cradle_end: Vector3 = _node(dock, cradle[0]["name"]).position
	if not clamp_end.is_equal_approx(clamps[0]["at_m"]):
		return "the clamps did not close: %s" % clamp_end
	if not cradle_end.is_equal_approx(cradle[0]["at_m"]):
		return "the cradle did not settle: %s" % cradle_end
	if not still and cradle_end.y <= first_cradle.y:
		return "the cradle did not rise to the ship on a flying preset"
	return ""
