// A burning meltdown fire's see-through flame (#496, #1208) and the skin
// pack's pattern on it (`HazardSkin`, target `hazards`, #1988, part 3e of
// #1945; SKN-1, SKN-2, proposed SKN-6, RUN-4). The particle flames and embers
// over it are other materials and never read the pack.
//
// Without a pack, as under `default`, it draws as the plain see-through
// glowing material before it did: the look's colour at its alpha, glowing at
// the tick's flicker (`DebrisMaterials.flicker_fire`).
//
// With a pack only the colour image's brightness is used, laid by the object
// rule (`skin_object_uv`) in the flame's own space in metres: it scales the
// glow from `skin_floor` at black to full at white, never above the tick's
// glow and never below `energy_floor`, the lowest the look's own flicker
// reaches. The flame never changes colour and never goes dimmer than the look
// lets it (SKN-2). `HazardSkin.flame_energy` holds this rule in GDScript.
//
// Over that the flame glows at its silhouette in the one hazard warning
// colour, more solid there than its see-through body
// (`hazard_outline.gdshaderinc`, #2442). No pack reaches the outline.
shader_type spatial;
render_mode blend_mix, cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform vec4 albedo_color : source_color = vec4(1.0);
uniform float metallic = 0.0;
uniform float roughness = 1.0;
uniform vec3 emission_color : source_color = vec3(0.0);
uniform float emission_energy = 1.0;
// The lowest glow the look's flicker reaches; a pack never goes below it.
uniform float energy_floor = 0.0;
// How dark the pack's black makes the pattern before the floor.
uniform float skin_floor : hint_range(0.0, 1.0) = 0.6;
uniform bool skin_use_albedo = false;
uniform bool skin_use_normal = false;
uniform bool skin_use_roughness = false;
uniform bool skin_use_emission = false;
uniform sampler2D skin_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D skin_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D skin_roughness : filter_linear_mipmap, repeat_enable;
uniform sampler2D skin_emission : source_color, filter_linear_mipmap, repeat_enable;
uniform float skin_tile = 1.0;

#include "res://view/skin_object_uv.gdshaderinc"
#include "res://view/hazard_outline.gdshaderinc"

varying vec3 piece_metres;
varying vec3 piece_normal;
varying vec3 piece_half;

void vertex() {
	vec3 piece_scale = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	piece_metres = VERTEX * piece_scale;
	piece_normal = NORMAL / piece_scale;
	piece_half = 0.5 * piece_scale;
}

void fragment() {
	float energy = emission_energy;
	if (skin_use_albedo) {
		vec2 skin_uv = skin_object_uv(piece_metres, normalize(piece_normal)) / skin_tile;
		vec3 seen = texture(skin_albedo, skin_uv).rgb;
		float luma = clamp(dot(seen, vec3(0.2126, 0.7152, 0.0722)), 0.0, 1.0);
		energy = max(emission_energy * mix(skin_floor, 1.0, luma), energy_floor);
	}
	ALBEDO = albedo_color.rgb;
	ALPHA = albedo_color.a;
	METALLIC = metallic;
	ROUGHNESS = roughness;
	EMISSION = emission_color * energy;
	float outline = hazard_outline(NORMAL, VIEW, piece_metres, piece_half);
	EMISSION = mix(EMISSION, outline_color * outline_energy, outline);
	ALPHA = mix(ALPHA, 1.0, outline);
}
