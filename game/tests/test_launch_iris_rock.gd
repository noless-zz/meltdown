extends RefCounted

## No hairline ring between the rim and the rock when the launch iris stands
## open (#2786, RUN-3, CMF-8, GFX-2): the rock's size follows from the view's
## own distances, so every ray from either eye through the edge of the opening
## lands on the rock's mesh, for the shipped look and at the ends of the ranges
## the file allows. The view keeps its pieces: as many meshes, surfaces and
## materials as before.

## Half of a wide pair of eyes; the rock is sized for more (`EYE_REACH_M`).
const HALF_EYES_M: float = 0.035
## Points taken round the opening's edge: not a divisor of the disc's sides, so
## some fall between its corners, where a polygon is narrowest.
const EDGE_POINTS: int = 97
## The pieces the view drew before #2786; the rock's size changes none of them.
const MESHES: int = 3
const MULTIMESHES: int = 1
const SURFACES: int = 3
const MATERIALS: int = 4


func _looks() -> Array[Dictionary]:
	var shipped: Dictionary = ExitIrisLaunch.load_file()
	var looks: Array[Dictionary] = [shipped]
	var distance: Vector2 = ExitIrisLaunch.RANGES["distance_m"]
	var depth: Vector2 = ExitIrisLaunch.RANGES["rock_depth_m"]
	var height: Vector2 = ExitIrisLaunch.RANGES["height_m"]
	for d: float in [distance.x, distance.y]:
		for r: float in [depth.x, depth.y]:
			for h: float in [0.0, height.x, height.y]:
				var each: Dictionary = shipped.duplicate()
				each["distance_m"] = d
				each["rock_depth_m"] = r
				each["height_m"] = h
				looks.append(each)
	return looks


func test_the_shipped_file_is_the_look_tested() -> String:
	var values: Dictionary = ExitIrisLaunch.parse(FileAccess.get_file_as_string(ExitIrisLaunch.DEFAULT_FILE))
	if values.has("error"):
		return "the shipped look is rejected: %s" % values["error"]
	return ""


func test_rays_from_both_eyes_through_the_opening_edge_hit_the_rock() -> String:
	for look: Dictionary in _looks():
		var view: ExitIrisLaunch = ExitIrisLaunch.new(look)
		var problem: String = _gap(view)
		view.free()
		if problem != "":
			return "distance %.1f m, rock %.1f m behind, height %.1f m: %s" % [look["distance_m"],
				look["rock_depth_m"], look["height_m"], problem]
	return ""


func test_the_old_fixed_size_left_a_gap_in_the_shipped_look() -> String:
	# The test must see the gap the issue names, or it proves nothing.
	var view: ExitIrisLaunch = ExitIrisLaunch.new(ExitIrisLaunch.load_file())
	var rock: MeshInstance3D = view.get_node("Gate/Rock") as MeshInstance3D
	rock.scale = Vector3.ONE * (view.iris.radius * 1.6 / ExitIrisLaunch.rock_radius(view.iris.radius, view.look))
	var problem: String = _gap(view)
	view.free()
	return "" if problem != "" else "a rock 1.6 times the iris's radius showed no gap"


func test_the_view_keeps_its_pieces() -> String:
	var view: ExitIrisLaunch = ExitIrisLaunch.new(ExitIrisLaunch.load_file())
	var meshes: int = 0
	var multimeshes: int = 0
	var surfaces: int = 0
	var materials: Dictionary = {}
	var pending: Array[Node] = [view]
	while not pending.is_empty():
		var node: Node = pending.pop_back()
		pending.append_array(node.get_children())
		if node is MultiMeshInstance3D:
			multimeshes += 1
			materials[(node as GeometryInstance3D).material_override] = true
		elif node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
			var mesh: Mesh = (node as MeshInstance3D).mesh
			meshes += 1
			surfaces += mesh.get_surface_count()
			for i: int in mesh.get_surface_count():
				materials[mesh.surface_get_material(i)] = true
	view.free()
	if meshes != MESHES or multimeshes != MULTIMESHES or surfaces != SURFACES or materials.size() != MATERIALS:
		return "%d meshes, %d multimeshes, %d surfaces and %d materials, expected %d, %d, %d and %d" % [meshes,
			multimeshes, surfaces, materials.size(), MESHES, MULTIMESHES, SURFACES, MATERIALS]
	return ""


## "" when every ray from both eyes through the opening's edge hits the rock,
## else where one missed. The view stands at the head, as `start` leaves it.
func _gap(view: ExitIrisLaunch) -> String:
	var gate: Node3D = view.get_node("Gate") as Node3D
	var rock: MeshInstance3D = gate.get_node("Rock") as MeshInstance3D
	var to_world: Transform3D = view.transform * gate.transform
	var to_rock: Transform3D = to_world * rock.transform
	var corners: PackedVector3Array = rock.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var radius: float = view.iris.radius
	for eye: Vector3 in [Vector3(-HALF_EYES_M, 0.0, 0.0), Vector3(HALF_EYES_M, 0.0, 0.0)]:
		for i: int in EDGE_POINTS:
			var angle: float = TAU * i / EDGE_POINTS
			var edge: Vector3 = to_world * (Vector3(cos(angle), sin(angle), 0.0) * radius)
			if not _hits(eye, edge - eye, corners, to_rock):
				return "the ray from the eye at x %.3f through the edge at %.0f degrees misses the rock" % [eye.x,
					rad_to_deg(angle)]
	return ""


func _hits(from: Vector3, direction: Vector3, corners: PackedVector3Array, to_rock: Transform3D) -> bool:
	for i: int in range(0, corners.size(), 3):
		if Geometry3D.ray_intersects_triangle(from, direction, to_rock * corners[i], to_rock * corners[i + 1],
				to_rock * corners[i + 2]) != null:
			return true
	return false
