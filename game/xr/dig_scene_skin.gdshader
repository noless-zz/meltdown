shader_type spatial;
// A wall, floor or roof box of the rooms between flights wearing a skin pack's
// home base pictures (#2659, `DigSceneSkin`; SKN-1, SKN-6): the dig's and the
// dock's hangar and the end screens' room. Only under a pack with such a picture;
// without one the box keeps its plain material.
//
// Drawn as that plain material is: unshaded over the fade quad, without the
// depth test, its opacity following the scene's. Only front faces, or a wall's
// far side would paint its mirrored picture over the near one.
render_mode unshaded, blend_mix, depth_test_disabled, cull_back, shadows_disabled;

// The box's own colour without a pack, and its middle counted from the room's.
uniform vec3 own_color : source_color;
uniform vec3 from_middle;
// How bright a white picture is drawn.
uniform float light;
uniform float opacity = 1.0;
uniform bool skin_use_albedo = false;
uniform bool skin_use_emission = false;
uniform sampler2D skin_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D skin_emission : source_color, filter_linear_mipmap, repeat_enable;
uniform float skin_tile = 2.0;

#include "res://view/skin_face_uv.gdshaderinc"

varying vec3 room_pos;
varying vec3 room_normal;

void vertex() {
	// The pilot faces -Z here and +Z at the base, whose rule `skin_face_uv` is, so
	// walls and floor are turned half round. The roof is not: ahead of the pilot
	// its picture then stands upright in his view. `DigSceneSkin.uv` is the twin.
	vec3 turn = NORMAL.y < -0.5 ? vec3(1.0) : vec3(-1.0, 1.0, -1.0);
	room_pos = (VERTEX + from_middle) * turn;
	room_normal = NORMAL * turn;
}

void fragment() {
	vec2 uv = skin_face_uv(room_pos, room_normal) / skin_tile;
	vec3 colour = skin_use_albedo ? texture(skin_albedo, uv).rgb * light : own_color;
	if (skin_use_emission) {
		colour += texture(skin_emission, uv).rgb * light;
	}
	// Never past a white picture, so the signs in front still read (SKN-2).
	ALBEDO = min(colour, max(vec3(light), own_color));
	ALPHA = opacity;
}
