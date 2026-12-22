extends RefCounted

## No hairline ring between the rim and the rock when the launch iris stands
## open (#2786, RUN-3, CMF-8, GFX-2): the rock's size follows from the view's
## own distances, so every ray from either eye through the edge of the opening
## lands on the rock's mesh, for the shipped look and at the ends of the ranges
## the file allows. The view keeps its pieces: as many meshes, surfaces and
## materials as before.
##
## The rock never reaches past the wall it sits in (#2838): a file whose values
## would push it out is refused with a reason, and a look handed in directly is
## clamped, so from either eye the rock stays inside the wall's outline.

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
## The corner of the file's ranges the issue names: iris 2.5 m away, a 3 m wall,
## rock 20 m deep (#2838).
const CORNER: Dictionary = {"distance_m": 2.5, "wall_radius_m": 3.0, "rock_depth_m": 20.0}


## The shipped look and every pairing of the ends of the distances' ranges,
## the shipped wall's and both ends of the wall's range among them.
func _all_looks() -> Array[Dictionary]:
	var shipped: Dictionary = ExitIrisLaunchLook.load_file()
	var looks: Array[Dictionary] = [shipped]
	var distance: Vector2 = ExitIrisLaunchLook.RANGES["distance_m"]
	var depth: Vector2 = ExitIrisLaunchLook.RANGES["rock_depth_m"]
	var height: Vector2 = ExitIrisLaunchLook.RANGES["height_m"]
	var wall: Vector2 = ExitIrisLaunchLook.RANGES["wall_radius_m"]
	for d: float in [distance.x, distance.y]:
		for r: float in [depth.x, depth.y]:
			for h: float in [0.0, height.x, height.y]:
				for w: float in [float(shipped["wall_radius_m"]), wall.x, wall.y]:
					var each: Dictionary = shipped.duplicate()
					each["distance_m"] = d
					each["rock_depth_m"] = r
					each["height_m"] = h
					each["wall_radius_m"] = w
					looks.append(each)
	return looks


## The looks a data file may hold: those `parse` would let through.
func _looks() -> Array[Dictionary]:
	var allowed: Array[Dictionary] = []
	for look: Dictionary in _all_looks():
		if ExitIrisLaunchLook.wall_problem(look) == "":
			allowed.append(look)
	return allowed


## The look `values` as the data file would write it.
func _file_text(values: Dictionary) -> String:
	var data: Dictionary = {}
	for key: String in values:
		var value: Variant = values[key]
		data[key] = [value.r, value.g, value.b] if value is Color else value
	return JSON.stringify(data)


func test_the_shipped_file_is_the_look_tested() -> String:
	var values: Dictionary = ExitIrisLaunchLook.parse(FileAccess.get_file_as_string(ExitIrisLaunchLook.DEFAULT_FILE))
	if values.has("error"):
		return "the shipped look is rejected: %s" % values["error"]
	return ""


func test_rays_from_both_eyes_through_the_opening_edge_hit_the_rock() -> String:
	var looks: Array[Dictionary] = _looks()
	# Most corners must stay, or the sweep proves little: 26 of the 37 pass.
	if looks.size() < 20:
		return "only %d of %d looks are allowed" % [looks.size(), _all_looks().size()]
	for look: Dictionary in looks:
		var view: ExitIrisLaunch = ExitIrisLaunch.new(look)
		var problem: String = _gap(view)
		view.free()
		if problem != "":
			return "distance %.1f m, rock %.1f m behind, height %.1f m: %s" % [look["distance_m"],
				look["rock_depth_m"], look["height_m"], problem]
	return ""


func test_the_corner_case_is_refused_with_a_reason() -> String:
	var corner: Dictionary = ExitIrisLaunchLook.load_file().duplicate()
	corner.merge(CORNER, true)
	for h: float in [0.0, ExitIrisLaunchLook.RANGES["height_m"].y]:
		corner["height_m"] = h
		var parsed: Dictionary = ExitIrisLaunchLook.parse(_file_text(corner))
		var reason: String = String(parsed.get("error", ""))
		if not reason.contains("past the wall") or not reason.contains("\"wall_radius_m\""):
			return "at height %.1f m the corner look gave \"%s\"" % [h, reason]
	return ""


func test_the_shipped_file_and_the_built_in_look_pass_the_check() -> String:
	for look: Dictionary in [ExitIrisLaunchLook.load_file(), ExitIrisLaunchLook.FALLBACK]:
		var problem: String = ExitIrisLaunchLook.wall_problem(look)
		if problem != "":
			return problem
	var parsed: Dictionary = ExitIrisLaunchLook.parse(_file_text(ExitIrisLaunchLook.FALLBACK))
	return "" if not parsed.has("error") else "the built-in look as a file: %s" % parsed["error"]


func test_the_shipped_rock_keeps_its_size() -> String:
	# The m6 iris steps' hashes rest on this: with the shipped values the clamp never bites.
	var view: ExitIrisLaunch = ExitIrisLaunch.new(ExitIrisLaunchLook.load_file())
	var expected: float = ExitIrisLaunchLook.rock_radius(view.iris.radius, view.look)
	var drawn: float = _rock_reach(view)
	view.free()
	return "" if is_equal_approx(drawn, expected) else "the rock is %.4f m, was %.4f m" % [drawn, expected]


func test_the_rock_never_reaches_past_the_wall_for_any_look() -> String:
	var corner: Dictionary = ExitIrisLaunchLook.load_file().duplicate()
	corner.merge(CORNER, true)
	var looks: Array[Dictionary] = _all_looks()
	looks.append(corner)
	var clamped: int = 0
	for look: Dictionary in looks:
		var view: ExitIrisLaunch = ExitIrisLaunch.new(look)
		var wall: float = float(look["wall_radius_m"])
		var reach: float = _rock_reach(view)
		if ExitIrisLaunchLook.rock_radius(view.iris.radius, look) > wall:
			clamped += 1
		var problem: String = "the rock reaches %.2f m" % reach if reach > wall + 0.0001 else _outside(view, wall)
		view.free()
		if problem != "":
			return "distance %.1f m, wall %.1f m, rock %.1f m behind, height %.1f m: %s" % [look["distance_m"],
				wall, look["rock_depth_m"], look["height_m"], problem]
	# The corner and its kin must be among the looks, or the clamp went untested.
	return "" if clamped > 0 else "no look needed a rock past its wall"


func test_the_old_fixed_size_left_a_gap_in_the_shipped_look() -> String:
	# The test must see the gap the issue names, or it proves nothing.
	var view: ExitIrisLaunch = ExitIrisLaunch.new(ExitIrisLaunchLook.load_file())
	var rock: MeshInstance3D = view.get_node("Gate/Rock") as MeshInstance3D
	rock.scale = Vector3.ONE * (view.iris.radius * 1.6 / ExitIrisLaunchLook.rock_radius(view.iris.radius, view.look))
	var problem: String = _gap(view)
	view.free()
	return "" if problem != "" else "a rock 1.6 times the iris's radius showed no gap"


func test_the_view_keeps_its_pieces() -> String:
	var view: ExitIrisLaunch = ExitIrisLaunch.new(ExitIrisLaunchLook.load_file())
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


## The farthest corner of the rock disc from the iris's middle.
func _rock_reach(view: ExitIrisLaunch) -> float:
	var rock: MeshInstance3D = view.get_node("Gate/Rock") as MeshInstance3D
	var reach: float = 0.0
	for corner: Vector3 in rock.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		reach = maxf(reach, Vector2(corner.x, corner.y).length())
	return reach


## "" when every corner of the rock, seen from either eye, falls inside the
## wall's outer polygon (`wall` m to its corners), else which one shows outside.
func _outside(view: ExitIrisLaunch, wall: float) -> String:
	var gate: Node3D = view.get_node("Gate") as Node3D
	var rock: MeshInstance3D = gate.get_node("Rock") as MeshInstance3D
	var to_gate: Transform3D = (view.transform * gate.transform).affine_inverse()
	var side: float = wall * cos(PI / ExitIrisLaunchLook.SEGMENTS)
	for eye_x: float in [-HALF_EYES_M, HALF_EYES_M]:
		var eye: Vector3 = to_gate * Vector3(eye_x, 0.0, 0.0)
		for corner: Vector3 in rock.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			var point: Vector3 = rock.transform * corner
			# Where the line from the eye to the corner crosses the wall's plane, Z = 0.
			var seen: Vector3 = eye + (point - eye) * (-eye.z / (point.z - eye.z))
			for k: int in ExitIrisLaunchLook.SEGMENTS:
				var normal: Vector2 = Vector2.from_angle(TAU * (k + 0.5) / ExitIrisLaunchLook.SEGMENTS)
				if Vector2(seen.x, seen.y).dot(normal) > side + 0.0001:
					return "from the eye at x %.3f the rock's corner %s shows at %s, outside the wall" % [eye_x,
						point, seen]
	return ""
