extends RefCounted

## The tint of the `mine_props` picture (#2661; SKN-1, SKN-2, GFX-2): one
## picture covers the steel, the paint and the rock, so the room prop shader
## multiplies it by the material's own colour, and mid grey shows that colour
## as it is without a pack. Headless draws nothing, so the sum is worked out
## here from the shader's own constant and the materials' own values, and the
## shader is held to the line that does it.

const MinePropsTest := preload("res://tests/test_skin_mine_props.gd")
const TINT_LINE: String = "base = min(texture(skin_albedo, skin_uv).rgb * albedo / SKIN_MID_GREY, vec3(1.0));"
const MID_GREY: Color = Color(0.5, 0.5, 0.5)
## How far apart two materials' colours must be, summed over the channels, to
## count as told apart under one picture.
const APART: float = 0.2

var _props: MinePropsTest = MinePropsTest.new()


## The shader's mid grey, in linear light, or 0 when it has none.
func _shader_mid_grey() -> float:
	var found: RegExMatch = RegEx.create_from_string("const float SKIN_MID_GREY = ([0-9.]+);").search(
			FileAccess.get_file_as_string(MinePropsTest.SHADER))
	return found.get_string(1).to_float() if found != null else 0.0


## What `TINT_LINE` gives for a picture of the one colour `picture` on
## `material`, back in sRGB. The GPU turns both colours linear first
## (`source_color`).
func _tinted(material: ShaderMaterial, picture: Color) -> Color:
	var own: Color = (material.get_shader_parameter("albedo") as Color).srgb_to_linear()
	var linear: Color = picture.srgb_to_linear() * own / _shader_mid_grey()
	return Color(minf(linear.r, 1.0), minf(linear.g, 1.0), minf(linear.b, 1.0)).linear_to_srgb()


func _apart(a: Color, b: Color) -> float:
	return absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b)


## The picture is tinted only when a pack gives one; without it the colour is
## the material's, untouched, as before.
func test_the_shader_tints_the_picture_and_nothing_without_one() -> String:
	var shader: String = FileAccess.get_file_as_string(MinePropsTest.SHADER)
	var at: int = shader.find("vec3 base = albedo;")
	var guard: int = shader.find("if (skin_use_albedo) {", at)
	var tint: int = shader.find(TINT_LINE, guard)
	var end: int = shader.find("}", guard)
	if at < 0 or guard < 0 or tint < 0 or tint > end:
		return "the shader does not tint the picture inside \"if (skin_use_albedo)\", from the material's colour"
	if shader.count("base = ") != 2 or shader.count("SKIN_MID_GREY") != 2:
		return "the shader changes the base colour somewhere else too"
	return ""


## Under one grey picture every prop material of the game keeps its own hue,
## and mid grey shows its own colour as without a pack.
func test_one_picture_takes_each_materials_own_hue() -> String:
	if not is_equal_approx(snappedf(MID_GREY.srgb_to_linear().r, 0.001), _shader_mid_grey()):
		return "the shader's mid grey is %s, sRGB 0.5 is %s" % [_shader_mid_grey(), MID_GREY.srgb_to_linear().r]
	Skins.apply(Skins.DEFAULT_ID)
	_props._write_pack("grey", MID_GREY)
	var reason: String = Skins.apply("grey", MinePropsTest.ROOT)
	var made: Dictionary[String, ShaderMaterial] = RoomPropMeshes.materials(RoomProps.load_file(), LevelView.FALLBACK_LOOK)
	Skins.apply(Skins.DEFAULT_ID)
	if reason != "":
		return "the pack was refused: %s" % reason
	if not made.has_all(["steel", "painted", "rock"]):
		return "the room props have the materials %s" % [made.keys()]
	var names: Array[String] = made.keys()
	for index: int in names.size():
		var own: Color = made[names[index]].get_shader_parameter("albedo")
		var shown: Color = _tinted(made[names[index]], MID_GREY)
		if _apart(shown, own) > 0.01:
			return "mid grey shows %s as %s, its own colour is %s" % [names[index], shown, own]
		var dark: Color = _tinted(made[names[index]], Color(0.35, 0.35, 0.35))
		if absf(dark.h - own.h) > 0.03 or dark.v >= own.v:
			return "a darker grey shows %s as %s, not a darker %s" % [names[index], dark, own]
		for other: int in range(index + 1, names.size()):
			if _apart(shown, _tinted(made[names[other]], MID_GREY)) < APART:
				return "%s and %s look alike under one picture" % [names[index], names[other]]
	return ""
