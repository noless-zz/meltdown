extends RefCounted

## The docking scene draws without the depth test, so the back-to-front sort
## alone decides what shows in front (#2545 review, CRW-2, ARC-4): every piece
## that sits on or in front of another draws over it, from the first pose to
## the last, on a still and a flying preset, and the bay stands inside the
## carrier's hangar (#2543).

const FRAME: float = 1.0 / 72.0
## [front, behind] by name; `*` stands for every piece of that kind.
const PAIRS: Array[Array] = [
	["Cradle pad", "Cradle"], ["Cradle arm left", "Cradle"], ["Cradle arm right", "Cradle"],
	["Bay door stripe left", "Bay door left"], ["Bay door stripe right", "Bay door right"],
	["Door frame post left", "Bay door left"], ["Door frame post right", "Bay door right"],
	["Door frame lintel", "Bay door left"], ["Door frame lintel", "Bay door right"],
	["Door frame sill", "Bay door left"], ["Door frame sill", "Bay door right"],
	["Door frame sill", "Bay door stripe left"], ["Door frame sill", "Bay door stripe right"],
	["Clamp left", "Bay door left"], ["Clamp right", "Bay door right"],
	["Guide*", "Cradle"], ["Guide*", "Cradle pad"],
	["Sign", "Bay door left"], ["Sign", "Bay door right"], ["Sign", "Door frame lintel"],
]


## The renderer's back-to-front key for a piece without the depth test: the
## eye's distance to its box centre less its `sorting_offset`; a smaller key
## draws later, on top. The scene starts at the eye, so its origin is the eye.
static func _sort_key(scene: Node3D, shown: VisualInstance3D) -> float:
	return _in_scene(scene, shown).length() - (shown as GeometryInstance3D).sorting_offset


## Where `shown`'s box centre stands in `scene`'s own space.
static func _in_scene(scene: Node3D, shown: VisualInstance3D) -> Vector3:
	var to_scene: Transform3D = shown.transform
	var parent: Node = shown.get_parent()
	while parent != scene and parent is Node3D:
		to_scene = (parent as Node3D).transform * to_scene
		parent = parent.get_parent()
	return to_scene * shown.get_aabb().get_center()


static func _named(dock: DockScene, wanted: String) -> Array[VisualInstance3D]:
	var all: Array[VisualInstance3D] = []
	for each: MeshInstance3D in dock.bay_pieces():
		all.append(each)
	for each: MeshInstance3D in dock.channel_pieces():
		if not all.has(each):
			all.append(each)
	all.append(dock.get_node("Sign") as VisualInstance3D)
	var found: Array[VisualInstance3D] = []
	for each: VisualInstance3D in all:
		var name: String = str(each.name)
		if name == wanted or (wanted.ends_with("*") and name.begins_with(wanted.trim_suffix("*"))):
			found.append(each)
	return found


static func _to_end(dock: DockScene) -> void:
	var t: float = 0.0
	while not dock.motion.done(false) and t < 10.0:
		dock.advance(FRAME)
		t += FRAME
	dock.show_at(1.0)


func test_a_piece_on_or_in_front_of_another_draws_over_it_at_the_first_and_last_pose() -> String:
	for preset: int in [1, 3]:
		var dock: DockScene = DockScene.new()
		dock.start(preset, Transform3D.IDENTITY)
		var problem: String = ""
		for end: String in ["first", "last"]:
			if end == "last":
				_to_end(dock)
			for pair: Array in PAIRS:
				var fronts: Array[VisualInstance3D] = _named(dock, pair[0])
				var behinds: Array[VisualInstance3D] = _named(dock, pair[1])
				if problem == "" and (fronts.is_empty() or behinds.is_empty()):
					problem = "the shipped scene has no %s or no %s" % [pair[0], pair[1]]
				for front: VisualInstance3D in fronts:
					for behind: VisualInstance3D in behinds:
						if problem == "" and _sort_key(dock, front) >= _sort_key(dock, behind):
							problem = "preset %d, %s pose: %s sorts behind %s (%.2f against %.2f)" % [preset, end,
								front.name, behind.name, _sort_key(dock, front), _sort_key(dock, behind)]
		dock.free()
		if problem != "":
			return problem
	return ""


func test_every_bay_piece_draws_over_the_hangar() -> String:
	for preset: int in [1, 3]:
		var dock: DockScene = DockScene.new()
		dock.start(preset, Transform3D.IDENTITY)
		var problem: String = ""
		for end: String in ["first", "last"]:
			if end == "last":
				_to_end(dock)
			var nearest_hangar: float = INF
			for wall: MeshInstance3D in dock.hangar_pieces():
				nearest_hangar = minf(nearest_hangar, _sort_key(dock, wall))
			for each: MeshInstance3D in dock.bay_pieces():
				if problem == "" and _sort_key(dock, each) >= nearest_hangar:
					problem = "preset %d, %s pose: %s sorts behind a hangar piece" % [preset, end, each.name]
		dock.free()
		if problem != "":
			return problem
	return ""


## Every bay piece's centre stands inside the hangar and none pokes through
## its side walls, floor or roof, open or shut, on a flying preset (#2543).
func test_the_bay_stands_inside_the_hangar() -> String:
	var dock: DockScene = DockScene.new()
	dock.start(3, Transform3D.IDENTITY)
	var hangar: Dictionary = dock.hangar_look
	var half: float = float(hangar["hangar_half_width_m"])
	var problem: String = ""
	for end: String in ["first", "last"]:
		if end == "last":
			_to_end(dock)
		for each: MeshInstance3D in dock.bay_pieces():
			var at: Vector3 = _in_scene(dock, each)
			var size: Vector3 = (each.mesh as BoxMesh).size
			if problem != "":
				break
			if absf(at.x) + size.x * 0.5 > half + 0.001:
				problem = "%s pose: %s reaches %.2f m to the side, past the wall at %.2f" % [end, each.name,
					absf(at.x) + size.x * 0.5, half]
			elif at.y - size.y * 0.5 < float(hangar["floor_y_m"]) - 0.001 or at.y + size.y * 0.5 > float(hangar["roof_y_m"]):
				problem = "%s pose: %s pokes through the floor or roof" % [end, each.name]
			elif at.z < -float(hangar["port_distance_m"]) - 0.001 or at.z > 1.0:
				problem = "%s pose: %s stands outside the hangar's length at z %.2f" % [end, each.name, at.z]
	dock.free()
	return problem


func test_an_order_out_of_range_is_rejected() -> String:
	var room: HubRoomSpec = HubRoomSpec.load_shipped()
	var raw: Array = [
		{"name": "Door", "role": "bay_door", "material": "door", "size_m": [1, 1, 1], "at_m": [0, 0, 0], "order": 9},
		{"name": "Cradle", "role": "cradle", "material": "cradle", "size_m": [1, 1, 1], "at_m": [0, 0, 0]},
		{"name": "Clamp", "role": "clamp", "material": "marking", "size_m": [1, 1, 1], "at_m": [0, 0, 0]}]
	var read: Variant = DockScenePieces.parse(raw, room.materials)
	if not read is String or not "order" in str(read):
		return "an order past %d was accepted: %s" % [DockScenePieces.MAX_ORDER, str(read)]
	raw[0]["order"] = 1.5
	if not DockScenePieces.parse(raw, room.materials) is String:
		return "a fractional order was accepted"
	raw[0]["order"] = 2
	read = DockScenePieces.parse(raw, room.materials)
	if read is String or int((read as Array)[0]["order"]) != 2 or int((read as Array)[1]["order"]) != 0:
		return "a good order was not kept, or a missing one is not 0: %s" % str(read)
	return ""
