extends RefCounted

## `ShipHullUV` (#1905, SKN-1, SKN-3, GFX-2, ARC-3): a skin pack's hull image
## lies along the ship, nose to tail, in metres; the body's distance round
## grows down the right side from the spine; the wing is laid from above; no
## triangle smears across the belly seam; the geometry stays the primitive's,
## so `default` draws the hull as before; base surfaces stay triplanar.

const FIXTURES: String = "res://tests/fixtures/skins"


## {"body": MeshInstance3D, "wing": MeshInstance3D} of the shipped look's hull:
## the round piece and the flat one.
func _hull_pieces(model: ShipModel) -> Dictionary:
	var found: Dictionary = {}
	for piece: MeshInstance3D in model.pieces():
		if piece.material_override != model.hull_material():
			continue
		var box: AABB = piece.transform * piece.mesh.get_aabb()
		found["wing" if box.size.y < ShipHullUV.FLAT_SHARE * box.size.x else "body"] = piece
	return found


## Every corner of `mesh` as {"at": its place in the ship, "uv", "normal"},
## triangle by triangle.
func _corners(mesh: Mesh, placed: Transform3D) -> Array[Dictionary]:
	var arrays: Array = mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var corners: Array[Dictionary] = []
	for index: int in indices:
		corners.append({"at": placed * points[index], "uv": uvs[index], "normal": normals[index]})
	return corners


func test_the_hull_has_a_body_and_a_wing_laid_along_the_ship() -> String:
	var model: ShipModel = ShipModel.create()
	var pieces: Dictionary = _hull_pieces(model)
	var problem: String = ""
	if not pieces.has("body") or not pieces.has("wing"):
		problem = "the shipped hull should have a round body and a flat wing: %s" % pieces.keys()
	for piece: MeshInstance3D in pieces.values():
		if problem == "" and not piece.mesh is ArrayMesh:
			problem = "a hull piece still draws its bare primitive"
	model.free()
	return problem


## u is the distance along the ship in metres: the image's left-to-right runs
## nose (-Z) to tail (+Z).
func test_u_runs_nose_to_tail_in_metres() -> String:
	var model: ShipModel = ShipModel.create()
	var problem: String = ""
	for piece: MeshInstance3D in _hull_pieces(model).values():
		for corner: Dictionary in _corners(piece.mesh, piece.transform):
			if problem == "" and not is_equal_approx((corner["uv"] as Vector2).x, (corner["at"] as Vector3).z):
				problem = "u %.3f at ship z %.3f" % [(corner["uv"] as Vector2).x, (corner["at"] as Vector3).z]
	model.free()
	return problem


## Panel lines drawn left to right stay straight nose to tail: on the body,
## v depends only on where round the body a point is, not how far along.
func test_body_v_is_the_same_all_along_the_ship() -> String:
	var model: ShipModel = ShipModel.create()
	var body: MeshInstance3D = _hull_pieces(model).get("body")
	var seen: Dictionary = {}
	var problem: String = ""
	var compared: int = 0
	for corner: Dictionary in _corners(body.mesh, body.transform):
		var at: Vector3 = corner["at"]
		if ShipHullUV._on_axis(at, body.transform * body.mesh.get_aabb()):
			continue  # The nose and tail tips have no single place round the body.
		var key: String = "%.3f %.3f" % [at.x, at.y]
		var v: float = (corner["uv"] as Vector2).y
		if seen.has(key) and absf(float(seen[key]) - v) > 0.001 and absf(absf(float(seen[key]) - v) \
				- _round_m(body)) > 0.001:
			problem = "v %.3f and %.3f at the same place round the body" % [seen[key], v]
		elif seen.has(key):
			compared += 1
		seen[key] = v
	model.free()
	if problem == "" and compared == 0:
		problem = "no two points share a place round the body"
	return problem


## v is 0 on the spine, grows down the right side (+X), falls down the left,
## and the distance round the side is about a quarter of the way round.
func test_body_v_starts_on_the_spine_and_grows_down_the_right() -> String:
	var model: ShipModel = ShipModel.create()
	var body: MeshInstance3D = _hull_pieces(model).get("body")
	var box: AABB = body.transform * body.mesh.get_aabb()
	var round_m: float = _round_m(body)
	var top: Vector3 = Vector3(box.get_center().x, box.end.y, 0.0)
	var right: Vector3 = Vector3(box.end.x, box.get_center().y, 0.0)
	var left: Vector3 = Vector3(box.position.x, box.get_center().y, 0.0)
	var problem: String = ""
	if not is_zero_approx(ShipHullUV.around(top, box)):
		problem = "the spine is at v %.3f, not 0" % ShipHullUV.around(top, box)
	elif not is_equal_approx(ShipHullUV.around(right, box), round_m * 0.25):
		problem = "the right side is at v %.3f, a quarter round is %.3f" % [ShipHullUV.around(right, box), round_m * 0.25]
	elif not is_equal_approx(ShipHullUV.around(left, box), -round_m * 0.25):
		problem = "the left side is at v %.3f" % ShipHullUV.around(left, box)
	model.free()
	return problem


## A circle's measured distance round is its circumference.
func test_the_distance_round_a_circle_is_its_circumference() -> String:
	var measured: float = ShipHullUV.perimeter(0.5, 0.5)
	return "" if absf(measured - TAU * 0.5) < 0.001 else "a 0.5 m circle measures %.4f m round" % measured


## No triangle spans the belly seam the long way round, which would squeeze a
## whole repeat of the image into it.
func test_no_triangle_smears_across_the_seam() -> String:
	var model: ShipModel = ShipModel.create()
	var body: MeshInstance3D = _hull_pieces(model).get("body")
	var round_m: float = _round_m(body)
	var corners: Array[Dictionary] = _corners(body.mesh, body.transform)
	var problem: String = ""
	for first: int in range(0, corners.size(), 3):
		var vs: Array[float] = []
		for side: int in 3:
			vs.append((corners[first + side]["uv"] as Vector2).y)
		if problem == "" and vs.max() - vs.min() > round_m * 0.5:
			problem = "a triangle spans %.3f m of image, the body is %.3f m round" % [vs.max() - vs.min(), round_m]
	model.free()
	return problem


## The wing is laid from above: v is the distance across, left to right.
func test_the_wing_is_laid_from_above() -> String:
	var model: ShipModel = ShipModel.create()
	var wing: MeshInstance3D = _hull_pieces(model).get("wing")
	var centre: float = (wing.transform * wing.mesh.get_aabb()).get_center().x
	var problem: String = ""
	for corner: Dictionary in _corners(wing.mesh, wing.transform):
		var v: float = (corner["uv"] as Vector2).y
		if problem == "" and not is_equal_approx(v, (corner["at"] as Vector3).x - centre):
			problem = "v %.3f at ship x %.3f on the wing" % [v, (corner["at"] as Vector3).x]
	model.free()
	return problem


## SKN-3: the laid mesh is the primitive's own shape and shading (normals to
## within their stored precision), so the hull under `default` (no texture)
## draws as before.
func test_the_laid_mesh_keeps_the_primitives_shape_and_normals() -> String:
	var look: ShipLook = ShipLook.load_file()
	var model: ShipModel = ShipModel.create(look)
	var specs: Array = look.look["pieces"]
	var problem: String = ""
	var checked: int = 0
	for index: int in specs.size():
		if specs[index]["material"] != ShipModel.HULL or problem != "":
			continue
		checked += 1
		var laid: Mesh = model.pieces()[index].mesh
		var bare: Mesh = ShipModel.mesh_for(specs[index]["shape"])
		if not laid.get_aabb().is_equal_approx(bare.get_aabb()):
			problem = "the laid mesh's box %s is not the primitive's %s" % [laid.get_aabb(), bare.get_aabb()]
		elif ShipModel.triangles_of(laid) != ShipModel.triangles_of(bare):
			problem = "%d triangles laid, %d in the primitive" % [ShipModel.triangles_of(laid), ShipModel.triangles_of(bare)]
		if problem != "":
			break
		var normals: Dictionary = {}
		for corner: Dictionary in _corners(bare, Transform3D.IDENTITY):
			var key: String = "%s" % corner["at"]
			if not normals.has(key):
				normals[key] = []
			(normals[key] as Array).append(corner["normal"])
		for corner: Dictionary in _corners(laid, Transform3D.IDENTITY):
			var key: String = "%s" % corner["at"]
			var matched: bool = false
			for normal: Vector3 in normals.get(key, []):
				matched = matched or normal.distance_to(corner["normal"]) < 0.001
			if problem == "" and not matched:
				problem = "the laid %s has a point or normal the primitive lacks at %s" % [specs[index]["shape"], key]
	model.free()
	return problem if checked > 0 or problem != "" else "the look has no hull piece"


## Ships of one look share their laid meshes, as they share primitives.
func test_laid_meshes_are_shared_between_ships() -> String:
	var one: ShipModel = ShipModel.create()
	var two: ShipModel = ShipModel.create()
	var problem: String = ""
	if (_hull_pieces(one)["body"] as MeshInstance3D).mesh != (_hull_pieces(two)["body"] as MeshInstance3D).mesh:
		problem = "each ship laid its own copy of the body"
	one.free()
	two.free()
	return problem


## A pack's hull textures take the laid UVs, one repeat per `tile_m`; the base
## walls, which have no laid UVs, stay triplanar.
func test_a_pack_lays_the_hull_by_its_uvs_and_the_base_stays_triplanar() -> String:
	Skins.apply(Skins.DEFAULT_ID)
	var model: ShipModel = ShipModel.create()
	var hull: StandardMaterial3D = model.hull_material()
	Skins.dress(hull, Skins.SHIP_TARGET)
	var wall: StandardMaterial3D = StandardMaterial3D.new()
	Skins.dress(wall, Skins.BASE_WALLS_TARGET)
	var problem: String = Skins.apply("swap", FIXTURES)
	var tile: float = float(Skins.slot_list()["targets"][Skins.SHIP_TARGET]["tile_m"])
	if problem == "" and (hull.albedo_texture == null or hull.uv1_triplanar):
		problem = "the hull's texture is %s, triplanar %s" % [hull.albedo_texture, hull.uv1_triplanar]
	if problem == "" and not hull.uv1_scale.is_equal_approx(Vector3.ONE / tile):
		problem = "the hull repeats at scale %s, not every %s m" % [hull.uv1_scale, tile]
	if problem == "" and wall.albedo_texture != null and not wall.uv1_triplanar:
		problem = "the base wall lost its triplanar layout"
	Skins.apply(Skins.DEFAULT_ID)
	if problem == "" and (hull.uv1_triplanar or hull.albedo_texture != null):
		problem = "default did not give the hull back its plain look"
	model.free()
	return problem


## ARC-3, SKN-2: the layout is view only; nothing under core/ or gen/ uses it.
func test_core_and_gen_never_use_the_hull_layout() -> String:
	var folders: Array[String] = ["res://core", "res://gen"]
	while not folders.is_empty():
		var folder: String = folders.pop_back()
		for sub: String in DirAccess.get_directories_at(folder):
			folders.append(folder.path_join(sub))
		for file: String in DirAccess.get_files_at(folder):
			if file.ends_with(".gd") and FileAccess.get_file_as_string(folder.path_join(file)).contains("ShipHullUV"):
				return "%s uses ShipHullUV" % folder.path_join(file)
	return ""


func _round_m(body: MeshInstance3D) -> float:
	var box: AABB = body.transform * body.mesh.get_aabb()
	return ShipHullUV.perimeter(box.size.x * 0.5, box.size.y * 0.5)
