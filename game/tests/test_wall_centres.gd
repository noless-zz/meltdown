extends RefCounted

## Wall centres (#1645, GFX-2, ARC-4): the strata, vein and dot keys of the
## wall material load from data and reach the shader, a value out of range is
## refused with the field named, the default skin pack carries them, and the
## `wall_centres` acceptance check reads its data, finds a wall with no opening
## in its middle and measures a picture as documented.

const FILE: String = "res://view/level_wall_material.json"
const CHECK_SCRIPT: String = "res://acceptance/checks/wall_centres_check.gd"
const DETAIL_KEYS: Array[String] = ["strata_strength", "strata_spacing_m", "vein_glow", "vein_scale_m",
	"dot_glow", "dot_share", "detail_red", "detail_green", "detail_blue"]
## The keys that switch the detail on; neutral at 0.
const STRENGTHS: Array[String] = ["strata_strength", "vein_glow", "dot_glow", "dot_share"]


func _theme_text(values: Dictionary) -> String:
	return JSON.stringify({"default_theme": "t", "themes": {"t": values}})


func test_the_shipped_theme_puts_detail_on_the_wall_centres() -> String:
	var theme: Dictionary = LevelWallMaterial.load_theme("", FILE)
	for key: String in STRENGTHS:
		if float(theme[key]) <= 0.0:
			return "the shipped theme leaves %s at 0, so the wall centres stay bare" % key
	var material: ShaderMaterial = LevelLookMaterials.wall_material(LevelLook.FALLBACK, LevelLook.FALLBACK["wall_color"])
	for key: String in DETAIL_KEYS:
		var uniform: String = LevelWallMaterial.UNIFORMS[key]
		if not is_equal_approx(float(material.get_shader_parameter(uniform)), float(theme[key])):
			return "%s is %s on the wall material, the file says %s" % [uniform, material.get_shader_parameter(uniform), theme[key]]
	return ""


func test_the_neutral_detail_is_off() -> String:
	for key: String in STRENGTHS:
		if not is_equal_approx(float(LevelWallMaterial.NEUTRAL[key]), 0.0):
			return "neutral %s is %s, not 0: the old look would change" % [key, LevelWallMaterial.NEUTRAL[key]]
	return ""


func test_detail_out_of_range_is_refused_with_the_field_named() -> String:
	var cases: Dictionary = {
		"strata_strength": 1.5, "strata_spacing_m": 0.0, "vein_glow": 0.9, "vein_scale_m": 20.0,
		"dot_glow": -0.1, "dot_share": 1.2, "detail_red": 2.0, "detail_green": -1.0, "detail_blue": 1.01,
	}
	for key: String in cases:
		var values: Dictionary = {}
		values[key] = cases[key]
		var error: String = String(LevelWallMaterial.parse(_theme_text(values)).get("error", ""))
		if not error.contains("themes.t.%s" % key):
			return "%s = %s gave \"%s\", expected it refused by name" % [key, cases[key], error]
	var flagged: String = String(LevelWallMaterial.parse(_theme_text({"vein_glow": true})).get("error", ""))
	if not flagged.contains("themes.t.vein_glow"):
		return "a bool vein_glow gave \"%s\"" % flagged
	return ""


func test_the_default_pack_wall_slot_loads_with_the_detail() -> String:
	var pack: Dictionary = SkinPack.load_dir(Skins.ROOT.path_join(Skins.DEFAULT_ID), Skins.slot_list())
	if pack.has("error"):
		return "the default pack was refused: %s" % pack["error"]
	var values: Dictionary = pack["values"][Skins.WALL_TARGET]
	var theme: Dictionary = LevelWallMaterial.load_theme("", FILE)
	for key: String in DETAIL_KEYS:
		if not is_equal_approx(float(values[key]), float(theme[key])):
			return "the default pack's %s is %s, the theme file has %s" % [key, values[key], theme[key]]
	return ""


func test_the_check_data_loads_and_a_bad_file_is_named() -> String:
	var check: GDScript = load(CHECK_SCRIPT)
	var data: Variant = check.call("load_data")
	if not data is Dictionary:
		return "the shipped check data was refused: %s" % data
	for condition: String in ["headlight", "edge_lights"]:
		if float(data[condition]["min_spread"]) <= 0.0 or float(data[condition]["max_mean"]) >= 1.0:
			return "%s limits do not ask for anything: %s" % [condition, data[condition]]
	var bad: String = "user://wall_centres_bad.json"
	var file: FileAccess = FileAccess.open(bad, FileAccess.WRITE)
	file.store_string(JSON.stringify({"kinds": ["room"], "distance_m": 4.0, "middle_share": 0.33,
		"headlight": {"min_spread": 0.1, "max_mean": 0.5}, "edge_lights": {"max_mean": 0.1}}))
	file.close()
	var refused: Variant = check.call("load_data", bad)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(bad))
	if not refused is String or not (refused as String).contains("edge_lights"):
		return "a file without edge_lights.min_spread gave %s" % refused
	return ""


func test_a_wall_with_an_opening_in_its_middle_is_not_judged() -> String:
	# A 4 m wide, 12 m long room, with a corridor leaving the middle of its +x wall.
	var boxes: Array[BoxBounds] = [BoxBounds.new(Vector3(-2, -2, -6), Vector3(2, 2, 6)),
		BoxBounds.new(Vector3(2, -1, -1), Vector3(10, 1, 1))]
	var check: GDScript = load(CHECK_SCRIPT)
	var wall: Dictionary = check.call("largest_side_wall", BoxUnion.new(boxes), 0)
	if wall.is_empty():
		return "no wall was found though the -x wall is whole"
	if not (wall["normal"] as Vector3).is_equal_approx(Vector3.RIGHT):
		return "the wall judged faces %s, expected the whole -x wall facing +x" % wall["normal"]
	if not is_equal_approx(float(wall["width"]), 12.0) or not is_equal_approx(float(wall["height"]), 4.0):
		return "the wall is %s x %s m, expected 12 x 4" % [wall["width"], wall["height"]]
	return ""


func test_the_spread_counts_fine_detail_and_not_a_lamps_falloff() -> String:
	# A smooth fall from bright to dark across the picture, like a lamp's cone.
	var falloff: Image = Image.create(120, 40, false, Image.FORMAT_RGB8)
	for x: int in 120:
		for y: int in 40:
			var level: float = 0.6 * (1.0 - float(x) / 119.0)
			falloff.set_pixel(x, y, Color(level, level, level))
	var smooth: Dictionary = AcceptanceWallStats.stats(falloff, Rect2i(0, 0, 120, 40))
	if float(smooth["spread"]) > 0.02:
		return "a smooth falloff has spread %s; it should not count as detail" % smooth["spread"]
	if absf(float(smooth["mean"]) - 0.3) > 0.01:
		return "the falloff's mean is %s, expected 0.3" % smooth["mean"]
	# Thin bright bands two pixels in every eight, on a dark wall.
	var banded: Image = Image.create(120, 40, false, Image.FORMAT_RGB8)
	banded.fill(Color(0.1, 0.1, 0.1))
	for y: int in range(0, 40, 8):
		banded.fill_rect(Rect2i(0, y, 120, 2), Color(0.4, 0.4, 0.4))
	var fine: Dictionary = AcceptanceWallStats.stats(banded, Rect2i(0, 0, 120, 40))
	if float(fine["spread"]) < 0.2:
		return "bands of 0.3 contrast give spread %s; they should count" % fine["spread"]
	return ""
