extends RefCounted

## Calmer wall detail (#1715, GFX-2, CMF-1, ARC-3, ARC-4): the shipped values
## are calmer than #1645's and within the data limits, every new knob is data,
## the veins and dots dim with the view's own speed (monotonic, reaching the
## floor at the speed the data names) and nothing of it reaches the simulation.

const THEME_FILE: String = "res://view/level_wall_material.json"
const SKIN_FILE: String = "res://data/skins/default/skin.json"
const CALM_DATA: String = "res://acceptance/checks/wall_calm.json"
## The wall shader declares the detail uniforms in this include (#2027).
const WALL_DETAIL: String = "res://view/level_wall_detail.gdshaderinc"
const NEW_KEYS: Array[String] = ["vein_width_m", "vein_stretch", "vein_share", "surface_glow",
	"fine_fade_start_mps", "fine_fade_span_mps", "fine_fade_floor", "fine_fade_smooth_s"]


static func _shipped() -> Dictionary:
	return LevelWallMaterial.load_theme("", THEME_FILE)


static func _material(values: Dictionary) -> ShaderMaterial:
	return LevelLookMaterials.wall_material(LevelLook.FALLBACK, LevelLook.FALLBACK["wall_color"], values)


func test_the_shipped_values_are_within_the_data_limits_and_match_the_default_skin() -> String:
	var parsed: Dictionary = LevelWallMaterial.parse(FileAccess.get_file_as_string(THEME_FILE))
	if parsed.has("error"):
		return parsed["error"]
	var theme: Dictionary = parsed["themes"][parsed["default_theme"]]
	for key: String in NEW_KEYS:
		if not LevelWallMaterial.RANGES.has(key) or not LevelWallMaterial.UNIFORMS.has(key):
			return "%s is not a wall material value" % key
		var bounds: Array = LevelWallMaterial.RANGES[key]
		if float(theme[key]) < float(bounds[0]) or float(theme[key]) > float(bounds[1]):
			return "%s is %s, outside %s" % [key, theme[key], bounds]
	var skin: Variant = JSON.parse_string(FileAccess.get_file_as_string(SKIN_FILE))
	var wall: Dictionary = (skin as Dictionary)["values"][Skins.WALL_TARGET]
	for key: String in LevelWallMaterial.RANGES:
		if not wall.has(key) or not is_equal_approx(float(wall[key]), float(theme[key])):
			return "the default skin's %s is %s, the theme file says %s" % [key, wall.get(key), theme[key]]
	return ""


func test_the_new_values_are_calmer_than_1645s() -> String:
	var now: Dictionary = _shipped()
	var before: Variant = LevelWallMaterial.check_theme(JSON.parse_string(FileAccess.get_file_as_string(CALM_DATA))["before"], "before")
	if before is String:
		return before
	var old: Dictionary = before
	# Fainter lines and dots, larger and sparser features, level along the walls.
	if float(now["vein_glow"]) >= float(old["vein_glow"]) or float(now["dot_glow"]) >= float(old["dot_glow"]):
		return "veins %s and dots %s are not fainter than before" % [now["vein_glow"], now["dot_glow"]]
	if float(now["vein_scale_m"]) <= float(old["vein_scale_m"]) or float(now["strata_spacing_m"]) <= float(old["strata_spacing_m"]):
		return "veins and strata are not larger than before"
	if float(now["vein_share"]) >= float(old["vein_share"]) or float(now["dot_share"]) >= float(old["dot_share"]):
		return "veins and dots are not sparser than before"
	if float(now["vein_stretch"]) <= 1.0:
		return "veins do not run along the walls"
	if float(now["surface_glow"]) <= 0.0:
		return "the wall has no brightness of its own, so it depends on the lines"
	if float(now["fine_fade_floor"]) >= 1.0:
		return "the detail does not fade with speed"
	return ""


func test_the_neutral_values_keep_1645s_look() -> String:
	var neutral: Dictionary = LevelWallMaterial.NEUTRAL
	# 0.03 m wide, square, the cluster window 0.35..0.6, no glow, no fade: the shader as before.
	var expected: Dictionary = {"vein_width_m": 0.03, "vein_stretch": 1.0, "vein_share": 0.5,
		"surface_glow": 0.0, "fine_fade_floor": 1.0}
	for key: String in expected:
		if not is_equal_approx(float(neutral[key]), float(expected[key])):
			return "neutral %s is %s, expected %s" % [key, neutral[key], expected[key]]
	for speed: float in [0.0, 10.0, 100.0]:
		if not is_equal_approx(WallDetailFade.amount(neutral, speed), 1.0):
			return "the neutral values fade at %s m/s" % speed
	return ""


func test_the_speed_fade_is_monotonic_and_reaches_its_floor_at_the_data_speed() -> String:
	var values: Dictionary = _shipped()
	var start: float = float(values["fine_fade_start_mps"])
	var full: float = start + float(values["fine_fade_span_mps"])
	var floor_value: float = float(values["fine_fade_floor"])
	var last: float = 2.0
	for step: int in 401:
		var speed: float = float(step) * 0.1
		var got: float = WallDetailFade.amount(values, speed)
		if got > last + 1e-6:
			return "the fade rises from %s to %s at %s m/s" % [last, got, speed]
		if speed <= start and not is_equal_approx(got, 1.0):
			return "the fade starts below %s m/s (%s at %s)" % [start, got, speed]
		if speed >= full and not is_equal_approx(got, floor_value):
			return "at %s m/s the fade is %s, not the floor %s" % [speed, got, floor_value]
		last = got
	if WallDetailFade.amount(values, full - 0.5) <= floor_value:
		return "the floor is reached before %s m/s" % full
	return ""


func test_a_material_eases_towards_the_fade_and_a_teleport_is_not_speed() -> String:
	var material: ShaderMaterial = _material(_shipped())
	var floor_value: float = float(_shipped()["fine_fade_floor"])
	var eased: float = 1.0
	for frame: int in 180:
		eased = WallDetailFade.ease_material(material, 40.0, 1.0 / 90.0)
	if absf(eased - floor_value) > 0.01:
		return "two seconds at 40 m/s leave the detail at %s, not %s" % [eased, floor_value]
	var first: float = WallDetailFade.ease_material(material, 0.0, 1.0 / 90.0)
	if first <= eased or first >= 1.0:
		return "one frame at rest jumped from %s to %s instead of easing" % [eased, first]
	WallDetailFade.reset()
	WallDetailFade.follow(Vector3.ZERO, 1.0 / 90.0, 1)
	WallDetailFade.follow(Vector3(0.0, 0.0, 50.0), 1.0 / 90.0, 2)
	var after_jump: float = WallDetailFade.speed_mps
	WallDetailFade.follow(Vector3(0.0, 0.0, 50.2), 0.01, 3)
	var after_move: float = WallDetailFade.speed_mps
	WallDetailFade.follow(Vector3(0.0, 0.0, 99.0), 0.01, 3)
	var same_frame: float = WallDetailFade.speed_mps
	WallDetailFade.reset()
	if not is_zero_approx(after_jump):
		return "a 50 m jump counted as %s m/s" % after_jump
	if not is_equal_approx(after_move, 20.0):
		return "0.2 m in 0.01 s measured %s m/s" % after_move
	if not is_equal_approx(same_frame, after_move):
		return "a second call in the same frame measured again"
	return ""


func test_wall_materials_are_tracked_and_follow_moves_them() -> String:
	WallDetailFade.reset()
	var material: ShaderMaterial = _material(_shipped())
	if WallDetailFade.tracked_count() < 1:
		return "a built wall material is not tracked"
	for frame: int in 120:
		WallDetailFade.follow(Vector3(0.0, 0.0, -0.5 * frame), 1.0 / 60.0, 1000 + frame)
	var faded: float = float(material.get_shader_parameter(WallDetailFade.PARAMETER))
	WallDetailFade.reset()
	material.set_shader_parameter(WallDetailFade.PARAMETER, 1.0)
	if faded > float(_shipped()["fine_fade_floor"]) + 0.01:
		return "two seconds at 30 m/s left the detail at %s" % faded
	return ""


func test_the_fade_lives_in_the_view_and_the_shader_reads_it() -> String:
	var shader: String = FileAccess.get_file_as_string(LevelLook.WALL_SHADER)
	if not shader.contains("#include \"%s\"" % WALL_DETAIL):
		return "the wall shader does not include %s" % WALL_DETAIL
	shader += FileAccess.get_file_as_string(WALL_DETAIL)
	for needle: String in ["uniform float fine_detail = 1.0;", "vein_glow * on_vein * cluster * keep * fine_detail",
			"* kind.y * fine_detail", "surface_glow", "vein_stretch", "vein_share", "vein_width"]:
		if not shader.contains(needle):
			return "the wall shader does not use %s" % needle
	# Read from the camera in the view, never from the simulation (ARC-3, MP-2).
	var source: String = FileAccess.get_file_as_string("res://view/wall_detail_fade.gd")
	for forbidden: String in ["LocalSession", "Sim.", "ShipState", "session"]:
		if source.contains(forbidden):
			return "WallDetailFade mentions %s" % forbidden
	for path: String in ["res://view/level_view.gd", "res://view/test_tunnel.gd"]:
		if not FileAccess.get_file_as_string(path).contains("WallDetailFade.follow_camera(self, delta)"):
			return "%s does not feed the fade" % path
	return ""
