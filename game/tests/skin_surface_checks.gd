extends RefCounted

## Shared constants and helpers for the skin surface test files (#1648). They
## live in a base script rather than in one test file so the surface tests could
## be split by subject under the 300-line limit (issue #2116) while both files
## use one copy.

const FIXTURES: String = "res://tests/fixtures/skins"
const FrameTests := preload("res://tests/test_cockpit_frame.gd")
const SURFACE_PARTS: Array[String] = ["Solid", "Ledge", "Pillars", "Rim", "Dash", "Knobs"]
const NEW_TARGETS: Array[String] = [Skins.COCKPIT_TARGET, Skins.SHIP_TARGET, Skins.BASE_WALLS_TARGET,
		Skins.BASE_FLOOR_TARGET]


## "" when shader material `material` reads no skin texture.
func _bare_shader(material: ShaderMaterial, label: String) -> String:
	for kind: String in SkinSlots.TEXTURE_KINDS:
		if material.get_shader_parameter("skin_use_%s" % kind) == true:
			return "%s: skin_use_%s is set under default" % [label, kind]
		if material.get_shader_parameter("skin_%s" % kind) != null:
			return "%s: skin_%s holds a texture under default" % [label, kind]
	return ""


## "" when shader material `material` reads every texture of the test pack for `target`.
func _swapped_shader(material: ShaderMaterial, target: String, label: String) -> String:
	for kind: String in SkinSlots.TEXTURE_KINDS:
		if material.get_shader_parameter("skin_use_%s" % kind) != true:
			return "%s: skin_use_%s is not set under the test pack" % [label, kind]
	var albedo: Texture2D = material.get_shader_parameter("skin_albedo")
	if albedo == null or albedo != Skins.texture("%s.albedo" % target):
		return "%s: skin_albedo is not the pack's %s texture" % [label, target]
	var problem: String = _pixel(albedo, label)
	if problem != "":
		return problem
	var tile: float = float(Skins.slot_list()["targets"][target]["tile_m"])
	if not is_equal_approx(float(material.get_shader_parameter("skin_tile")), tile):
		return "%s: skin_tile is not the slot list's %s" % [label, tile]
	return ""


## The test pack's albedo is (0.8, 0.3, 0.2); a pixel proves it is the one drawn.
func _pixel(texture: Texture2D, label: String) -> String:
	var pixel: Color = texture.get_image().get_pixel(0, 0)
	if absf(pixel.r - 0.8) > 0.01 or absf(pixel.g - 0.3) > 0.01 or absf(pixel.b - 0.2) > 0.01:
		return "%s: the albedo texture reads %s, the test pack's is (0.8, 0.3, 0.2)" % [label, pixel]
	return ""
