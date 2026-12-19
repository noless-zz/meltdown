shader_type spatial;
// The hangar wall round the launch iris wearing a skin pack's `base_walls`
// pictures (#2725, `ExitIrisLaunch`; SKN-1, SKN-6). Only under a pack with such
// a picture; without one the wall keeps its plain material.
//
// Drawn as that plain material is: unshaded over the covered room, without the
// depth test, its opacity following the view's.
render_mode unshaded, blend_mix, depth_test_disabled, cull_disabled, shadows_disabled;

// The wall's own colour without a pack.
uniform vec3 own_color : source_color;
// How bright a white picture is drawn.
uniform float light;
uniform float opacity = 1.0;
uniform bool skin_use_albedo = false;
uniform bool skin_use_emission = false;
uniform sampler2D skin_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D skin_emission : source_color, filter_linear_mipmap, repeat_enable;
uniform float skin_tile = 2.0;

#include "res://view/skin_face_uv.gdshaderinc"

varying vec3 wall_pos;

void vertex() {
	wall_pos = VERTEX;
}

void fragment() {
	// The wall is flat and faces the pilot along its -Z; `ExitIrisLaunch.wall_uv` is the twin.
	vec2 uv = skin_face_uv(wall_pos, vec3(0.0, 0.0, -1.0)) / skin_tile;
	vec3 colour = skin_use_albedo ? texture(skin_albedo, uv).rgb * light : own_color;
	if (skin_use_emission) {
		colour += texture(skin_emission, uv).rgb * light;
	}
	// Never past a white picture, so the rim and the blades still read (SKN-2).
	ALBEDO = min(colour, max(vec3(light), own_color));
	ALPHA = opacity;
}
