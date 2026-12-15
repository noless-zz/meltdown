extends RefCounted

## Large props per room module (#2366, GFX-2, GFX-3, GFX-5, ARC-4): the shipped
## data file reads; a box of a listed module gets its props, merged into one
## surface per material; a module not listed, a doorway and a level read from a
## file get none; props are hidden with their room by the visibility cull; no
## prop leaves its box or reaches into an opening; every prop vertex carries
## the room's baked ambient; a bad file names the field and dresses nothing; a
## generated level names its modules, and building the view leaves the level
## as it was (ARC-1, MP-2).

const SeedLevelCache := preload("res://tests/seed_level_cache.gd")

## A room of the shipped four-way room's size, a tunnel off its +x side, and
## the doorway between them, as a generated level lays them out.
const ROOM_MODULE: String = "room_four_way"
const TUNNEL_MODULE: String = "straight_tunnel"


func _level() -> Dictionary:
	var boxes: Array[BoxBounds] = [
		BoxBounds.new(Vector3(-15, -8, -15), Vector3(15, 8, 15)),
		BoxBounds.new(Vector3(15, -5, -5), Vector3(45, 5, 5)),
		BoxBounds.new(Vector3(12, -4, -4), Vector3(18, 4, 4)),
	]
	var box_modules: Array[int] = [0, 1, -1]
	var module_ids: Array[String] = [ROOM_MODULE, TUNNEL_MODULE]
	return {"union": BoxUnion.new(boxes), "box_modules": box_modules, "module_ids": module_ids}


func _view(level: Dictionary) -> LevelView:
	var view: LevelView = LevelView.new()
	view.build(level["union"], null, level["box_modules"], level["module_ids"])
	return view


func _materials_of(props: Array[Dictionary]) -> Array[String]:
	var names: Array[String] = []
	for prop: Dictionary in props:
		if not names.has(prop["material"]):
			names.append(prop["material"])
	return names


func test_the_shipped_file_reads_and_dresses_rooms() -> String:
	var props: RoomProps = RoomProps.load_file()
	if props.error != "":
		return "room_props.json rejected: %s" % props.error
	for id: String in ["room_four_way", "room_six_way", "dead_end_alcove"]:
		if not props.modules.has(id):
			return "module %s has no props" % id
		if not FileAccess.file_exists("res://data/modules/%s.json" % id):
			return "props listed for %s, which is no module" % id
	if props.modules.has(TUNNEL_MODULE):
		return "the straight tunnel is dressed; props are for rooms"
	return ""


func test_a_listed_room_gets_its_props_merged_per_material() -> String:
	var view: LevelView = _view(_level())
	var result: String = ""
	var listed: Array[Dictionary] = view.room_props.props_for(ROOM_MODULE, 0)
	var node: MeshInstance3D = view.props_of(0)
	if listed.is_empty():
		result = "the shipped file lists no props for %s" % ROOM_MODULE
	elif node == null or node.mesh == null:
		result = "the room got no props node"
	elif node.get_parent() != view.box_node(0):
		result = "the props are not under the room's box node"
	else:
		var wanted: Array[String] = _materials_of(listed)
		if node.mesh.get_surface_count() > wanted.size():
			result = "%d surfaces for %d materials" % [node.mesh.get_surface_count(), wanted.size()]
		for surface: int in node.mesh.get_surface_count() if result == "" else 0:
			var name: String = node.mesh.surface_get_name(surface)
			if not wanted.has(name):
				result = "surface %d is %s, not a material the room uses" % [surface, name]
			for other: int in range(surface + 1, node.mesh.get_surface_count()):
				if node.mesh.surface_get_name(other) == name:
					result = "material %s has two surfaces" % name
		if result == "" and (view.surfaces_of(0) != 2 or view.prop_surfaces_of(0) != node.mesh.get_surface_count()):
			result = "the room counts %d wall and %d prop draw calls" % [view.surfaces_of(0), view.prop_surfaces_of(0)]
		view.cull(Vector3.ZERO, Basis.looking_at(Vector3.RIGHT, Vector3.UP))
		if result == "" and view.drawn_surfaces < 2 + node.mesh.get_surface_count():
			result = "the cull counted %d draw calls with the room's props shown" % view.drawn_surfaces
	view.free()
	return result


func test_a_module_not_listed_and_a_doorway_get_none() -> String:
	var view: LevelView = _view(_level())
	var result: String = ""
	if view.props_of(1) != null:
		result = "the tunnel, not listed, got props"
	elif view.props_of(2) != null:
		result = "the doorway got props"
	view.free()
	var plain: LevelView = LevelView.new()
	plain.build(_level()["union"])
	if result == "" and plain.props_of(0) != null:
		result = "a level with no modules got props"
	plain.free()
	return result


## True when `node` and every parent up to `view` are visible: drawn once the view is.
func _shown(node: Node3D, view: LevelView) -> bool:
	var at: Node = node
	while at != null and at != view:
		if at is Node3D and not (at as Node3D).visible:
			return false
		at = at.get_parent()
	return at == view


func test_props_are_hidden_with_their_room() -> String:
	var view: LevelView = _view(_level())
	var result: String = ""
	var node: MeshInstance3D = view.props_of(0)
	if node == null:
		result = "the room got no props"
	else:
		# Deep in the tunnel looking away from the room: the room is culled.
		view.cull(Vector3(40, 0, 0), Basis.looking_at(Vector3.RIGHT, Vector3.UP))
		if view.box_node(0).visible or _shown(node, view):
			result = "the room's props show while the room is hidden"
		view.cull(Vector3(0, 0, 0), Basis.looking_at(Vector3.RIGHT, Vector3.UP))
		if result == "" and not _shown(node, view):
			result = "the room's props stay hidden in the room"
	view.free()
	return result


func test_props_stay_in_their_box_and_out_of_openings() -> String:
	var level: Dictionary = _level()
	var union: BoxUnion = level["union"]
	var view: LevelView = _view(level)
	var result: String = ""
	var node: MeshInstance3D = view.props_of(0)
	var room: BoxBounds = union.boxes[0]
	var doorway: BoxBounds = union.boxes[2]
	for surface: int in node.mesh.get_surface_count() if node != null else 0:
		var vertices: PackedVector3Array = node.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
		for point: Vector3 in vertices:
			if not room.holds(point, -0.001):
				result = "a prop corner %s is outside the room" % point
			elif doorway.holds(point, 0.001):
				result = "a prop corner %s is in the doorway" % point
			if result != "":
				break
	view.free()
	# A prop placed across the doorway is left out, not drawn into it.
	var across: Dictionary = {"part": 0, "shape": "box", "material": "steel", "at": Vector3(1, 0, 0),
			"size": Vector3(4, 4, 4), "axis": 1}
	var room_at: Dictionary = RoomProps.placed(across, room)
	if result == "" and not RoomProps.reaches_out(room_at["min"], room_at["max"], union, 0):
		result = "a prop in the opening was not found reaching out"
	return result


func test_props_carry_the_rooms_baked_ambient() -> String:
	var view: LevelView = _view(_level())
	var result: String = ""
	var node: MeshInstance3D = view.props_of(0)
	if node == null:
		result = "the room got no props"
	elif view.ambient_bake() == null:
		result = "the shipped look bakes no ambient"
	else:
		var room: Color = view.ambient_bake().ambients[0]
		for surface: int in node.mesh.get_surface_count():
			var baked: PackedFloat32Array = LevelViewMeshes.baked(node.mesh, surface)
			var count: int = node.mesh.surface_get_array_len(surface)
			if baked.size() != count * 3:
				result = "surface %d carries %d ambient values for %d vertices" % [surface, baked.size(), count]
				break
			var brightest: float = 0.0
			for value: float in baked:
				brightest = maxf(brightest, value)
			if brightest <= 0.0 or brightest > maxf(room.r, maxf(room.g, room.b)) * 1.5:
				result = "surface %d ambient peaks at %s against the room's %s" % [surface, brightest, room]
	view.free()
	return result


func test_a_bad_file_names_the_field_and_dresses_nothing() -> String:
	var good: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(RoomProps.DEFAULT_FILE))
	var cases: Array[Array] = [
		[["shade_low"], 2, "\"shade_low\""],
		[["materials", "steel", "metallic"], "yes", "\"metallic\""],
		[["modules", ROOM_MODULE, 0, "shape"], "teapot", "\"shape\""],
		[["modules", ROOM_MODULE, 0, "material"], "gold", "\"gold\""],
		[["modules", ROOM_MODULE, 0, "at"], [0, 2, 0], "\"at\""],
		[["modules", ROOM_MODULE, 0, "size"], [0.01, 1, 1], "\"size\""],
		[["modules", ROOM_MODULE, 0, "axis"], "w", "\"axis\""],
		[["modules", ROOM_MODULE, 0, "part"], 0.5, "\"part\""],
		[["extra"], 1, "unknown key"],
	]
	for case: Array in cases:
		var data: Dictionary = good.duplicate(true)
		var path: Array = case[0]
		var at: Variant = data
		for step: int in path.size() - 1:
			at = at[path[step]]
		at[path.back()] = case[1]
		var read: RoomProps = RoomProps.parse(JSON.stringify(data))
		if read.error == "" or not read.error.contains(case[2]):
			return "%s = %s gave error \"%s\", not naming %s" % [path, case[1], read.error, case[2]]
		if not read.modules.is_empty():
			return "a rejected file still dresses rooms"
	return ""


func test_box_slots_number_each_modules_parts() -> String:
	var box_modules: Array[int] = [0, 0, -1, 1, 0, 5]
	var module_ids: Array[String] = ["dead_end_alcove", "room_six_way"]
	var slots: Array[Dictionary] = RoomProps.box_slots(box_modules, module_ids)
	var wanted: Array = [{"module": "dead_end_alcove", "part": 0}, {"module": "dead_end_alcove", "part": 1},
			{}, {"module": "room_six_way", "part": 0}, {"module": "dead_end_alcove", "part": 2}, {}]
	return "" if str(slots) == str(wanted) else "slots %s" % str(slots)


func test_the_same_props_build_the_same_mesh() -> String:
	var first: LevelView = _view(_level())
	var second: LevelView = _view(_level())
	var result: String = ""
	for surface: int in first.props_of(0).mesh.get_surface_count():
		var a: PackedVector3Array = first.props_of(0).mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
		var b: PackedVector3Array = second.props_of(0).mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
		if a != b:
			result = "surface %d differs between two builds" % surface
	first.free()
	second.free()
	return result


func test_a_generated_level_names_its_modules_and_is_left_unchanged() -> String:
	var level: LevelDef = SeedLevelCache.level(7)
	if level.error != "":
		return "seed 7: %s" % level.error
	if level.module_ids.is_empty():
		return "a generated level names no modules"
	for placement: int in level.box_modules:
		if placement >= level.module_ids.size():
			return "box module %d past the %d module ids" % [placement, level.module_ids.size()]
	var before: String = SeedLevelCache.fingerprint(level)
	var view: LevelView = LevelView.new()
	view.build(level.union, null, level.box_modules, level.module_ids)
	var dressed: int = 0
	for index: int in view.box_count():
		if view.props_of(index) != null:
			dressed += 1
	view.free()
	if SeedLevelCache.fingerprint(level) != before:
		return "building the view changed the level"
	var rooms: int = 0
	for id: String in level.module_ids:
		if RoomProps.load_file().modules.has(id):
			rooms += 1
	if rooms > 0 and dressed == 0:
		return "%d dressed modules but no box got props" % rooms
	return ""

