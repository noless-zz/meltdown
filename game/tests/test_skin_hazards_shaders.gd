extends RefCounted

## The `hazards` skin target's shader checks (#1988, part 3e of #1945; SKN-2,
## proposed SKN-6, RUN-4): the rock shader lays a pack by the object rule in
## the piece's own metres, and the flame shader lets a pack only pattern a
## fire's glow, floored, never its colour or alpha. These read the shaders'
## source and build no view, so they live apart from `test_skin_hazards.gd`
## (split by #2117 to keep both under the file-size limit).

const ROCK_SHADER: String = "res://view/skin_hazard.gdshader"
const FLAME_SHADER: String = "res://view/skin_flame.gdshader"


## The flame shader holds the same rule: the pattern scales the glow, floored,
## and the colour, the alpha and the glow's colour never come from the pack.
func test_the_flame_shader_keeps_its_colour_and_floor() -> String:
	var shader: String = FileAccess.get_file_as_string(FLAME_SHADER)
	for line: String in ["#include \"%s\"" % SkinObjectUV.SHADER_INCLUDE,
			"vec2 skin_uv = skin_object_uv(piece_metres, normalize(piece_normal)) / skin_tile;",
			"float luma = clamp(dot(seen, vec3(0.2126, 0.7152, 0.0722)), 0.0, 1.0);",
			"energy = max(emission_energy * mix(skin_floor, 1.0, luma), energy_floor);",
			"ALBEDO = albedo_color.rgb;", "ALPHA = albedo_color.a;", "EMISSION = emission_color * energy;"]:
		if not shader.contains(line):
			return "the flame shader lacks \"%s\"" % line
	for banned: String in ["texture(skin_emission", "texture(skin_normal", "texture(skin_roughness", "ALBEDO = seen",
			"ALBEDO = texture", "emission_color *=", "EMISSION +="]:
		if shader.contains(banned):
			return "the flame shader uses \"%s\"; a pack may only pattern the fire's glow" % banned
	if HazardSkin.FLOOR < 0.5:
		return "a pack may dim the fire to %s; it must stay urgent" % HazardSkin.FLOOR
	return ""


## The rock shader lays the pack by the object rule in metres of the piece's
## own space, its scale taken per axis, and keeps the look's own glow.
func test_the_rock_shader_lays_the_pack_by_the_object_rule() -> String:
	var shader: String = FileAccess.get_file_as_string(ROCK_SHADER)
	for line: String in ["#include \"%s\"" % SkinObjectUV.SHADER_INCLUDE,
			"vec3 piece_scale = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));",
			"piece_metres = VERTEX * piece_scale;", "piece_normal = NORMAL / piece_scale;",
			"vec2 skin_uv = skin_object_uv(piece_metres, outward) / skin_tile;",
			"EMISSION = emission_color * emission_energy;"]:
		if not shader.contains(line):
			return "the rock shader lacks \"%s\"" % line
	if not FileAccess.get_file_as_string(FLAME_SHADER).contains("piece_metres = VERTEX * piece_scale;"):
		return "the flame shader lays the pack in another space"
	return ""
