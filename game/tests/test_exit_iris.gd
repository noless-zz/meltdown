extends RefCounted

## The exit's pressure iris on its own (#1887, RUN-3, CMF-3, GFX-2, PRF-2,
## ARC-4): the blades' angles closed, half open and open; the times read from
## `exit_iris.json`; shut after the launch, opening for the escape and closing
## after it (#1958); an open iris leaves the whole ring clear for the ship; the
## closing through the fade; and what it costs to draw.

const RADIUS: float = 2.0
const SLACK: float = 0.0001


func _iris(look: Dictionary = ExitIrisLook.shared()) -> ExitIris:
	return ExitIris.new(RADIUS, look)


func _look_with(key: String, value: Variant) -> Dictionary:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ExitIrisLook.DEFAULT_FILE))
	data[key] = value
	return ExitIrisLook.parse(JSON.stringify(data))


## The nearest any of `iris`'s blades comes to its axis at `angle_deg`, over
## every blade, not only the first as `aperture_m` takes.
func _nearest_blade(iris: ExitIris, angle_deg: float) -> float:
	var nearest: float = INF
	for index: int in iris.blades.multimesh.instance_count:
		var corners: PackedVector2Array = iris.blade_outline(index, angle_deg)
		if Geometry2D.is_point_in_polygon(Vector2.ZERO, corners):
			return 0.0
		for i: int in corners.size():
			var closest: Vector2 = Geometry2D.get_closest_point_to_segment(Vector2.ZERO, corners[i],
				corners[(i + 1) % corners.size()])
			nearest = minf(nearest, closest.length())
	return nearest


func test_the_shipped_file_parses_and_matches_the_fallback() -> String:
	var parsed: Dictionary = ExitIrisLook.parse(FileAccess.get_file_as_string(ExitIrisLook.DEFAULT_FILE))
	if parsed.has("error"):
		return "the shipped file was rejected: %s" % parsed["error"]
	for key: String in ExitIrisLook.FALLBACK:
		if str(parsed[key]) != str(ExitIrisLook.FALLBACK[key]):
			return "%s is %s in the file and %s in the fallback" % [key, parsed[key], ExitIrisLook.FALLBACK[key]]
	return ""


func test_blade_angles_closed_half_and_open() -> String:
	var iris: ExitIris = _iris()
	var problem: String = _angles(iris)
	iris.free()
	return problem


func _angles(iris: ExitIris) -> String:
	var look: Dictionary = iris.look
	var want: Dictionary = {0.0: float(look["closed_deg"]), 1.0: float(look["open_deg"]),
		0.5: (float(look["closed_deg"]) + float(look["open_deg"])) / 2.0}
	for openness: float in want:
		iris.show_openness(openness)
		if not is_equal_approx(iris.blade_angle_deg, want[openness]):
			return "at %.1f open the blades stand at %.2f degrees, not %.2f" % [openness, iris.blade_angle_deg, want[openness]]
	iris.show_openness(1.0)
	if iris.blade_angle_deg != 90.0 or absf(iris.aperture_m(90.0) - RADIUS) > SLACK:
		return "open, the blades leave %.3f m clear, not the ring's %.3f m" % [iris.aperture_m(90.0), RADIUS]
	# Opening, the clear circle only grows, from nothing shut to the ring open.
	var last: float = -1.0
	for step: int in 21:
		var clear: float = iris.aperture_m(ExitIris.angle_for(float(step) / 20.0, look))
		if clear < last - SLACK:
			return "opening past %.2f the clear circle shrank, %.3f to %.3f m" % [float(step) / 20.0, last, clear]
		last = clear
	var half: float = iris.aperture_m(ExitIris.angle_for(0.5, look))
	if half <= 0.0 or half >= RADIUS:
		return "half open, the blades leave %.3f m clear" % half
	if iris.aperture_m(float(look["closed_deg"])) != 0.0 or _nearest_blade(iris, float(look["closed_deg"])) != 0.0:
		return "closed, the blades leave the centre open"
	return ""


func test_the_open_iris_leaves_the_whole_opening_clear() -> String:
	var iris: ExitIris = _iris()
	var problem: String = _clear(iris)
	iris.free()
	return problem


func _clear(iris: ExitIris) -> String:
	var nearest: float = _nearest_blade(iris, float(iris.look["open_deg"]))
	if nearest < RADIUS - SLACK:
		return "open, a blade comes %.4f m from the axis, inside the %.1f m ring" % [nearest, RADIUS]
	# The ship's own clearance through the ring: its radius, kept clear by the
	# open blades, and already clear at the level's start, when it launches.
	var ship: float = ShipState.new().radius
	var launch: float = _nearest_blade(iris, ExitIris.angle_for(float(iris.look["launch_openness"]), iris.look))
	if nearest <= ship or launch <= ship:
		return "the ship's %.1f m radius does not fit: %.3f m open, %.3f m at launch" % [ship, nearest, launch]
	return ""


func test_the_times_come_from_the_data_file() -> String:
	var look: Dictionary = ExitIrisLook.shared()
	var open_s: float = float(look["open_seconds"])
	var shut_s: float = ExitIris.launch_seconds(look)
	var start: float = ExitIris.openness_at(0.0, -1.0, -1.0, look)
	if not is_equal_approx(start, float(look["launch_openness"])):
		return "at the start the iris stands %.2f open, not %.2f" % [start, look["launch_openness"]]
	var opening: float = ExitIris.openness_at(open_s / 2.0, -1.0, -1.0, look)
	if opening <= start or opening >= 1.0:
		return "half way through opening it stands %.2f open" % opening
	var launch: Array[float] = [ExitIris.openness_at(open_s, -1.0, -1.0, look),
		ExitIris.openness_at(open_s + float(look["close_seconds"]) / 2.0, -1.0, -1.0, look),
		ExitIris.openness_at(shut_s, -1.0, -1.0, look), ExitIris.openness_at(300.0, -1.0, -1.0, look)]
	if not _all_near(launch, [1.0, 0.5, 0.0, 0.0]):
		return "after the launch it stands %s open, not open, closing, then shut for the level" % [launch]
	var escape: Array[float] = []
	for part: float in [0.0, 0.5, 1.0]:
		escape.append(ExitIris.openness_at(300.0, part * open_s, -1.0, look))
	if not _all_near(escape, [0.0, 0.5, 1.0]):
		return "opening for the escape, it stands %s open at the start, middle and end of its time" % [escape]
	var closed: Array[float] = []
	for part: float in [0.0, 0.5, 1.0]:
		var after: float = part * float(look["close_seconds"])
		closed.append(ExitIris.openness_at(300.0 + after, 10.0 + after, after, look))
	if not _all_near(closed, [1.0, 0.5, 0.0]):
		return "closing, it stands %s open at the start, middle and end of its time" % [closed]
	var slow: Dictionary = _look_with("open_seconds", 6.0)
	if slow.has("error") or ExitIris.openness_at(300.0, 3.0, -1.0, slow) >= 1.0:
		return "a longer opening time in the file did not slow the opening: %s" % [slow]
	var later: Dictionary = _look_with("close_seconds", 2.0)
	if later.has("error") or not is_equal_approx(ExitIris.openness_at(301.0, 11.0, 1.0, later), 0.5):
		return "a longer closing time in the file did not slow the closing"
	return ""


func _all_near(got: Array[float], want: Array) -> bool:
	for i: int in want.size():
		if absf(got[i] - float(want[i])) > SLACK:
			return false
	return true


func test_after_an_escape_mid_opening_it_only_closes() -> String:
	var look: Dictionary = ExitIrisLook.shared()
	var at_escape: float = ExitIris.openness_at(300.0, 1.0, -1.0, look)
	var last: float = at_escape
	for step: int in 61:
		var after: float = float(step) / 60.0
		var now: float = ExitIris.openness_at(300.0 + after, 1.0 + after, after, look)
		if now > last + 0.000001:
			return "%.2f s after the escape the iris opened again, %.3f to %.3f" % [after, last, now]
		last = now
	if at_escape <= 0.0 or at_escape >= 1.0 or last != 0.0:
		return "escaping mid opening it stood %.2f, then %.2f after its closing time" % [at_escape, last]
	return ""


func test_the_closing_through_the_fade_waits_for_the_dark() -> String:
	var look: Dictionary = ExitIrisLook.shared()
	var lit: float = ExitIris.openness_at(305.0, 15.0, 5.0, look, true, false)
	var dark: float = ExitIris.openness_at(300.1, 10.1, 0.1, look, true, true)
	if lit != 1.0 or dark != 0.0:
		return "through the fade the iris stood %.2f open while lit and %.2f once dark" % [lit, dark]
	if not (look["fade_close_presets"] as Array).has(1):
		return "preset 1 does not close the iris through the fade: %s" % [look["fade_close_presets"]]
	return ""


func test_the_open_distance_is_in_the_file() -> String:
	var look: Dictionary = ExitIrisLook.shared()
	if float(look["open_distance_m"]) <= 0.0:
		return "the shipped iris opens at any distance: %s" % look["open_distance_m"]
	if _look_with("open_distance_m", 0).has("error"):
		return "a distance of 0, open as soon as the reactor dies, was rejected"
	if not str(_look_with("open_distance_m", -1).get("error", "")).contains("open_distance_m"):
		return "a negative distance was not rejected"
	return ""


func test_the_blades_turn_slowly_and_fast_files_are_rejected() -> String:
	var look: Dictionary = ExitIrisLook.shared()
	var swing: float = float(look["open_deg"]) - float(look["closed_deg"])
	for key: String in ["open_seconds", "close_seconds"]:
		var peak: float = ExitIrisLook.EASE_PEAK * swing / float(look[key])
		if peak > ExitIrisLook.MAX_BLADE_DEG_PER_S:
			return "the shipped %s turns the blades at %.0f degrees a second" % [key, peak]
	for case: Array in [["close_seconds", 0.4, "turns the blades"], ["open_deg", 80, "open_deg"],
			["blade_count", 8.5, "whole number"], ["fade_close_presets", [0], "fade_close_presets"],
			["blade_color", [1, 0, 2], "blade_color"]]:
		var parsed: Dictionary = _look_with(case[0], case[1])
		if not str(parsed.get("error", "")).contains(case[2]):
			return "%s = %s gave %s" % [case[0], case[1], parsed]
	if not str(ExitIrisLook.parse('{"blade_count": 8}').get("error", "")).contains("missing key"):
		return "a file missing keys was not rejected"
	return ""


func test_it_costs_one_mesh_no_light_and_does_not_flash() -> String:
	var iris: ExitIris = _iris()
	var meshes: Array[Node] = iris.find_children("*", "GeometryInstance3D", true, false)
	var lights: Array[Node] = iris.find_children("*", "Light3D", true, false)
	# Lit metal a skin pack dresses (#1989): the object shader, which draws no
	# glow of its own and is shaded per pixel.
	var material: ShaderMaterial = iris.material
	var code: String = material.shader.code if material != null else ""
	var problem: String = ""
	if iris.triangle_count() > 400 \
			or iris.blades.multimesh.mesh.get_faces().size() / 3 != ExitIrisBlade.triangle_count(iris.look):
		problem = "the iris draws %d triangles" % iris.triangle_count()
	elif meshes.size() != 1 or not lights.is_empty():
		problem = "the iris has %d meshes and %d lights" % [meshes.size(), lights.size()]
	elif iris.blades.multimesh.mesh.surface_get_material(0) != material:
		problem = "the blade mesh is not drawn in the iris's material"
	elif material.shader != WeaponSkin.SHADER or code.contains("unshaded") \
			or material.get_shader_parameter("skin_use_emission") == true:
		problem = "the blades glow or are unshaded instead of lit metal (GFX-2)"
	elif iris.blades.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
		problem = "the iris casts shadows"
	iris.free()
	return problem


func test_the_phase_is_shown_and_the_iris_writes_nothing_back() -> String:
	var iris: ExitIris = _iris()
	iris.place(Vector3(1.0, 2.0, 3.0), Basis(Vector3.UP, 0.5))
	iris.show_phase(ExitIris.Phase.STARTED, 0.0, -1.0, -1.0, false)
	var problem: String = ""
	if not is_equal_approx(iris.openness, float(iris.look["launch_openness"])):
		problem = "at the start it stands %.2f open" % iris.openness
	iris.show_phase(ExitIris.Phase.ESCAPED, 300.0, 20.0, 10.0, false)
	if problem == "" and (iris.phase != ExitIris.Phase.ESCAPED or iris.openness != 0.0):
		problem = "long after the escape it stands %.2f open" % iris.openness
	if problem == "" and iris.position != Vector3(1.0, 2.0, 3.0):
		problem = "showing a phase moved the iris"
	iris.free()
	return problem
