extends RefCounted

## The `wall_calm` acceptance check and its m6 steps (#1715, GFX-2, DEV-1,
## decision record 0005): its data reads, with #1645's values as `before`; the
## steps fly the test tunnel and a generated room with the hashes their replays
## pin; a look is set on a wall material and put back exactly; and the side by
## side picture holds the three looks left to right.

const CHECK_SCRIPT: String = "res://acceptance/checks/wall_calm_check.gd"
const SUITE: String = "res://acceptance/suites/m6/look.json"
const STEPS: Dictionary = {"wall_calm": 1960961122, "wall_calm_g2": 3126983713}


static func _check() -> GDScript:
	return load(CHECK_SCRIPT) as GDScript


func test_the_data_loads_with_the_old_values_as_before() -> String:
	var data: Variant = _check().call("load_data")
	if data is String:
		return data
	var before: Dictionary = data["before"]
	if not is_equal_approx(float(before["vein_glow"]), 0.25) or not is_equal_approx(float(before["dot_glow"]), 0.6):
		return "before is not #1645's look: %s" % before
	# Keys #1645 did not have take the neutral value, which draws as it did.
	if not is_equal_approx(float(before["fine_fade_floor"]), 1.0) or not is_zero_approx(float(before["surface_glow"])):
		return "before fades or glows: %s" % before
	var bad: String = "user://wall_calm_bad.json"
	var file: FileAccess = FileAccess.open(bad, FileAccess.WRITE)
	file.store_string("{\"kinds\": [\"room\"], \"distance_m\": 4.0, \"max_mean\": 0.3, \"before\": {\"vein_glow\": 9.0}}")
	file.close()
	var refused: Variant = _check().call("load_data", bad)
	DirAccess.remove_absolute(bad)
	if not refused is String or not String(refused).contains("vein_glow"):
		return "a bad before was not named: %s" % [refused]
	return ""


func test_the_check_is_registered_and_the_steps_are_in_the_m6_suite() -> String:
	if not AcceptanceCheckFiles.known_checks().has("wall_calm"):
		return "wall_calm is not a known check: %s" % AcceptanceCheckFiles.problem()
	if not FileAccess.get_file_as_string(SUITE).contains("\"wall_calm\""):
		return "%s does not hold the wall_calm steps" % SUITE
	var suites: Array[AcceptanceSuite] = AcceptanceSuite.load_named("m6")
	if suites.size() != 1 or suites[0].error != "":
		return "m6 did not load: %s" % (suites[0].error if suites.size() == 1 else "")
	var suite: AcceptanceSuite = suites[0]
	var found: Dictionary = {}
	for step: AcceptanceStep in suite.steps:
		if STEPS.has(step.id):
			found[step.id] = true
			if not step.checks.has("wall_calm") or not step.checks.has(AcceptanceStep.CHECK_FINAL_HASH):
				return "%s does not run wall_calm and the final hash" % step.id
			if step.expected_hash != int(STEPS[step.id]):
				return "%s pins %d, its replay's hash is %d" % [step.id, step.expected_hash, STEPS[step.id]]
		if step.id.begins_with("wall_centres") and not step.checks.has("wall_centres"):
			return "%s no longer runs wall_centres" % step.id
	if found.size() != STEPS.size():
		return "m6 look has %s of %s" % [found.keys(), STEPS.keys()]
	return ""


func test_a_look_is_set_and_put_back() -> String:
	var check: GDScript = _check()
	var theme: Dictionary = LevelWallMaterial.load_theme()
	var material: ShaderMaterial = LevelLookMaterials.wall_material(LevelLook.FALLBACK, LevelLook.FALLBACK["wall_color"], theme)
	material.set_shader_parameter(WallDetailFade.PARAMETER, 0.8)
	var kept: Dictionary = check.call("uniforms_of", material)
	var before: Dictionary = (check.call("load_data") as Dictionary)["before"]
	check.call("set_look", material, "before", kept, before)
	if not is_equal_approx(float(material.get_shader_parameter("vein_glow")), float(before["vein_glow"])) \
			or not is_equal_approx(float(material.get_shader_parameter(WallDetailFade.PARAMETER)), 1.0):
		return "before did not draw the old values at full detail"
	check.call("set_look", material, "after_fast", kept, before)
	if not is_equal_approx(float(material.get_shader_parameter(WallDetailFade.PARAMETER)), float(theme["fine_fade_floor"])) \
			or not is_equal_approx(float(material.get_shader_parameter("vein_glow")), float(theme["vein_glow"])):
		return "after_fast is not the new values at the fade's floor"
	check.call("restore", material, kept)
	for uniform: String in kept:
		if material.get_shader_parameter(uniform) != kept[uniform]:
			return "%s was not put back" % uniform
	return ""


func test_the_side_by_side_picture_holds_the_looks_left_to_right() -> String:
	var images: Array[Image] = []
	for shade: float in [0.1, 0.5, 0.9]:
		var image: Image = Image.create_empty(4, 3, false, Image.FORMAT_RGB8)
		image.fill(Color(shade, shade, shade))
		images.append(image)
	var joined: Image = _check().call("side_by_side", images)
	if joined.get_size() != Vector2i(12, 3):
		return "the picture is %s" % joined.get_size()
	for index: int in 3:
		var got: float = joined.get_pixel(index * 4 + 1, 1).r
		if absf(got - [0.1, 0.5, 0.9][index]) > 0.01:
			return "look %d shows %s" % [index, got]
	return ""
