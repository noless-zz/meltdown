extends RefCounted

## The carrier's hangar behind the exit iris (#2231, RUN-3, NAM-3, GFX-1,
## PRF-2, ARC-4): on generated levels, with the iris open, every line of sight
## from the launch point through the opening ends on the hangar, behind the
## wall, and the shader keeps that pixel at a depth nearer than the wall, so
## the wall cannot show through; shut, every blade stands in front of the
## hangar's depth and hides it. Also its data file, its cost and the whole
## exit's draw calls, and that the game places it with the iris.

const SEEDS: Array[int] = [43, 29, 57, 101]
## Samples across the opening on each axis.
const GRID: int = 9
const SLACK_M: float = 0.001


func test_the_shipped_file_parses_and_matches_the_fallback() -> String:
	var parsed: Dictionary = ExitIrisHangarLook.parse(FileAccess.get_file_as_string(ExitIrisHangarLook.DEFAULT_FILE))
	if parsed.has("error"):
		return "the shipped hangar file is rejected: %s" % parsed["error"]
	for key: String in ExitIrisHangarLook.FALLBACK:
		if parsed[key] != ExitIrisHangarLook.FALLBACK[key]:
			return "%s is %s in the file, %s in the fallback" % [key, parsed[key], ExitIrisHangarLook.FALLBACK[key]]
	return ""


func test_bad_files_are_rejected() -> String:
	var cases: Array[Array] = [
		["depth_m", 1.0, "depth_m"], ["floor_m", 1.0, "floor_m"], ["exit_draw_calls_max", 2.5, "whole"],
		["wall_color", [1.0, 0.0], "wall_color"], ["deck_color", [2.0, 0.0, 0.0], "deck_color"],
		["half_width_m", true, "number"], ["mystery", 1.0, "unknown key"],
	]
	for case: Array in cases:
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ExitIrisHangarLook.DEFAULT_FILE))
		data[case[0]] = case[1]
		var parsed: Dictionary = ExitIrisHangarLook.parse(JSON.stringify(data))
		if not str(parsed.get("error", "")).contains(case[2]):
			return "%s = %s gave %s" % [case[0], case[1], parsed]
	return ""


func test_open_the_launch_point_sees_the_hangar_not_the_wall() -> String:
	for level_seed: int in SEEDS:
		var level: LevelDef = SeedLevel.load_level(level_seed)
		if level == null or level.union == null:
			return "seed %d gave no generated level" % level_seed
		var problem: String = _through_the_opening(level)
		if problem != "":
			return "seed %d: %s" % [level_seed, problem]
	return ""


func test_shut_every_blade_stands_in_front_of_the_hangar() -> String:
	var iris: ExitIris = ExitIris.new()
	var hangar: ExitIrisHangar = ExitIrisHangar.new()
	var faces: PackedVector3Array = iris.blades.multimesh.mesh.get_faces()
	var problem: String = ""
	iris.show_openness(0.0)
	if iris.aperture_m(iris.blade_angle_deg) > 0.0:
		problem = "shut, the iris leaves an opening"
	for index: int in iris.blades.multimesh.instance_count:
		var placed: Transform3D = iris.blade_transform(index, iris.blade_angle_deg)
		for vertex: Vector3 in faces:
			if problem == "" and (placed * vertex).z >= hangar.gate_z - SLACK_M * 0.1:
				problem = "blade %d reaches %.4f, behind the hangar's depth %.4f" % [index, (placed * vertex).z,
					hangar.gate_z]
	if problem == "" and hangar.gate_z >= 0.0:
		problem = "the hangar is drawn at %.3f, not in front of the wall" % hangar.gate_z
	iris.free()
	hangar.free()
	return problem


func test_the_shader_keeps_only_what_is_seen_through_the_ring() -> String:
	var hangar: ExitIrisHangar = ExitIrisHangar.new()
	var eye: Vector3 = Vector3(0.3, -0.2, -8.0)
	var cases: Array[Array] = [
		[eye, Vector3(0.0, 0.0, 10.0), true],
		[eye, Vector3(hangar.half_width, 0.0, 1.0), false],
		[Vector3(0.0, 0.0, 1.0), Vector3(0.0, 0.0, 10.0), false],
		[eye, Vector3(0.0, 0.0, -1.0), false],
	]
	var problem: String = ""
	for case: Array in cases:
		var kept: bool = hangar.gate_point(case[0], case[1]) != null
		if problem == "" and kept != case[2]:
			problem = "from %s to %s the pixel is %s" % [case[0], case[1], "kept" if kept else "discarded"]
	var code: String = hangar.shader_material.shader.code
	if problem == "" and (not code.contains("discard;") or not code.contains("DEPTH = ")):
		problem = "the shader does not cut the hangar to the ring at the gate's depth"
	if problem == "" and not is_equal_approx(float(hangar.shader_material.get_shader_parameter("gate_z")),
			hangar.gate_z):
		problem = "the shader's gate is not the hangar's"
	hangar.free()
	return problem


func test_it_costs_one_draw_call_and_no_light_and_the_exit_stays_within_the_cap() -> String:
	var marker: ExitMarker = ExitMarker.new()
	var iris: ExitIris = ExitIris.new()
	var hangar: ExitIrisHangar = ExitIrisHangar.new()
	var cap: int = int(ExitIrisHangarLook.shared()["exit_draw_calls_max"])
	var calls: int = ExitIrisHangar.draw_calls([marker, iris, hangar])
	var problem: String = ""
	if ExitIrisHangar.draw_calls([hangar]) != 1 or hangar.triangle_count() != 10:
		problem = "the hangar draws %d calls of %d triangles" % [ExitIrisHangar.draw_calls([hangar]),
			hangar.triangle_count()]
	elif calls > cap:
		problem = "the exit draws %d calls, more than the file's %d" % [calls, cap]
	elif not hangar.find_children("*", "Light3D", true, false).is_empty() \
			or hangar.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
		problem = "the hangar holds a light or casts shadows"
	elif not hangar.shader_material.shader.code.contains("unshaded"):
		problem = "the hangar is lit by real-time light, not painted"
	marker.free()
	iris.free()
	hangar.free()
	return problem


func test_the_game_places_the_hangar_with_the_iris() -> String:
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	main.get_node("XRRig").call("build")
	main.call("use_level", LevelSwitch.path_for("g2"))
	main.call("_ready")
	var wiring: EscapeCueWiring = (main.get("meltdown") as MeltdownWiring).escape
	var problem: String = ""
	if wiring.exit_hangar == null or wiring.exit_iris == null:
		problem = "G2 has no hangar behind its iris"
	elif wiring.exit_hangar.get_parent() != wiring.exit_iris.get_parent() \
			or not wiring.exit_hangar.transform.is_equal_approx(wiring.exit_iris.transform):
		problem = "the hangar stands at %s, the iris at %s" % [wiring.exit_hangar.transform,
			wiring.exit_iris.transform]
	main.free()
	return problem


## Why some line of sight from the launch point through the open iris does not
## end on the hangar ahead of the wall, or "".
func _through_the_opening(level: LevelDef) -> String:
	var at: Vector3 = ExitIrisPoint.of_level(level)
	var facing: Basis = RobotSpawn.facing_basis(level.start_facing_mm)
	var iris: ExitIris = ExitIris.new()
	var hangar: ExitIrisHangar = ExitIrisHangar.new()
	iris.place(at, facing)
	hangar.place(at, facing)
	iris.show_openness(1.0)
	var opening: float = iris.aperture_m(iris.blade_angle_deg) - SLACK_M
	var eye_world: Vector3 = level.start_position()
	var eye: Vector3 = hangar.transform.affine_inverse() * eye_world
	var quads: Array[Dictionary] = LevelFaces.quads(level.union)
	var rearmost_blade: float = -float(iris.look["wall_clearance_m"])
	var problem: String = ""
	for i: int in GRID:
		for j: int in GRID:
			var across: Vector2 = Vector2(float(i), float(j)) / float(GRID - 1) * 2.0 - Vector2.ONE
			if across.length() > 1.0:
				continue
			var aim: Vector3 = Vector3(across.x * opening, across.y * opening, 0.0)
			var found: Variant = hangar.hit(eye, aim - eye)
			if found == null or (found as Vector3).z <= 0.0:
				problem = "the line through %s ends on no hangar behind the wall" % aim
			else:
				var gate: Variant = hangar.gate_point(eye, found)
				if gate == null:
					problem = "the shader drops the hangar seen through %s" % aim
				elif (gate as Vector3).z <= rearmost_blade or (gate as Vector3).z >= 0.0:
					problem = "through %s the hangar is drawn at %.3f, not between the blades and the wall" % [
						aim, (gate as Vector3).z]
				else:
					var wall: float = _nearest_wall(quads, eye_world, hangar.transform * (gate as Vector3))
					if wall >= 0.0:
						problem = "through %s a wall %.3f m from the eye is nearer than the hangar" % [aim, wall]
			if problem != "":
				break
		if problem != "":
			break
	iris.free()
	hangar.free()
	return problem


## How far from `from` the first level wall on the way to `to` lies, or -1 if
## none is crossed before `to`.
func _nearest_wall(quads: Array[Dictionary], from: Vector3, to: Vector3) -> float:
	var ray: Vector3 = to - from
	var nearest: float = -1.0
	for quad: Dictionary in quads:
		var axis: int = quad["axis"]
		if absf(ray[axis]) < 1e-9:
			continue
		var t: float = ((quad["min"] as Vector3)[axis] - from[axis]) / ray[axis]
		if t <= 0.0 or t >= 1.0:
			continue
		var point: Vector3 = from + ray * t
		var inside: bool = true
		for other: int in 3:
			if other != axis and (point[other] < (quad["min"] as Vector3)[other] - 1e-6 \
					or point[other] > (quad["max"] as Vector3)[other] + 1e-6):
				inside = false
		if inside and (nearest < 0.0 or t * ray.length() < nearest):
			nearest = t * ray.length()
	return nearest
