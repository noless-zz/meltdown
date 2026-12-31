// One teammate in a home base (#3298; MP-10, SKN-1, PRF-4), built by
// `BasePilotMesh`: UV.x is the vertex's paint (0 the pilot's colour, 1 its dark
// share, then `BasePilotLook.PAINTS`), UV.y its bone and UV2.x the bar of the number
// it belongs to, 0 for none. `bones` holds three rows for each bone, which put it in
// this node's space. Kept in two shaders, so only a pilot who fades pays for `discard`.
//
// A skin pack's `miners` target dresses the suit as it does the crew's
// (`hub_tavern_figure.gdshader`): its picture sets the brightness of the pilot's
// colour, never the hue, and lies by the object rule on the figure standing at rest.

uniform vec4 bones[27];
// Where each bone is at rest: its origin, and its length along y in w.
uniform vec4 rest[9];
uniform vec3 paints[6];
uniform int number_bars = 0;
uniform int visor_paint = 3;
uniform float visor_glow = 0.0;
uniform float opacity = 1.0;
uniform float suit_floor = 0.5;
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

varying flat vec3 tint;
// 1 on the suit, 0 elsewhere.
varying flat float suit;
varying flat float visor;
varying vec3 object_metres;
varying vec3 object_normal;
// The resting figure's axes in view space as this vertex is drawn.
varying vec3 view_x;
varying vec3 view_y;
varying vec3 view_z;

void vertex() {
	int painted = int(round(UV.x));
	int bone = int(round(UV.y));
	int bar = int(round(UV2.x));
	tint = paints[painted];
	suit = painted < 2 ? 1.0 : 0.0;
	visor = painted == visor_paint ? 1.0 : 0.0;
	object_metres = rest[bone].xyz + VERTEX * vec3(1.0, rest[bone].w, 1.0);
	object_normal = NORMAL;
	mat3 turn = transpose(mat3(bones[bone * 3].xyz, bones[bone * 3 + 1].xyz, bones[bone * 3 + 2].xyz));
	vec3 at = vec3(bones[bone * 3].w, bones[bone * 3 + 1].w, bones[bone * 3 + 2].w);
	VERTEX = turn * VERTEX + at;
	// A bone is stretched along its own axes only, so its normals shrink by as much.
	vec3 squares = vec3(dot(turn[0], turn[0]), dot(turn[1], turn[1]), dot(turn[2], turn[2]));
	NORMAL = normalize(turn * (NORMAL / squares));
	if (bar > 0 && ((number_bars >> (bar - 1)) & 1) == 0) {
		VERTEX = vec3(0.0);
	}
	view_x = (MODELVIEW_MATRIX * vec4(turn[0], 0.0)).xyz;
	view_y = (MODELVIEW_MATRIX * vec4(turn[1], 0.0)).xyz;
	view_z = (MODELVIEW_MATRIX * vec4(turn[2], 0.0)).xyz;
}

void fragment() {
#ifdef FADING
	if (fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711056, 0.00583715)))) >= opacity) {
		discard;
	}
#endif
	ALBEDO = tint;
	ROUGHNESS = mix(0.75, 0.15, visor);
	METALLIC = 0.0;
	EMISSION = tint * visor * visor_glow;
	if (suit > 0.5) {
		vec3 outward = normalize(object_normal);
		vec2 skin_uv = skin_object_uv(object_metres, outward) / skin_tile;
		if (skin_use_albedo) {
			float light = dot(texture(skin_albedo, skin_uv).rgb, vec3(0.2126, 0.7152, 0.0722));
			ALBEDO = tint * mix(suit_floor, 1.0, light);
		}
		if (skin_use_roughness) {
			ROUGHNESS = texture(skin_roughness, skin_uv).g;
		}
		if (skin_use_emission) {
			EMISSION = texture(skin_emission, skin_uv).rgb;
		}
		if (skin_use_normal) {
			vec3 skin_right;
			vec3 skin_up;
			skin_object_axes(outward, skin_right, skin_up);
			vec3 right_view = normalize(skin_right.x * view_x + skin_right.y * view_y + skin_right.z * view_z);
			vec3 up_view = normalize(skin_up.x * view_x + skin_up.y * view_y + skin_up.z * view_z);
			vec2 lean = texture(skin_normal, skin_uv).xy * 2.0 - 1.0;
			NORMAL = normalize(NORMAL + lean.x * right_view + lean.y * up_view);
		}
	}
}
