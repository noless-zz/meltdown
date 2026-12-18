// The large props of a room (`RoomPropMeshes`, #2366): a plain lit surface in
// one colour a material. Its ambient is the room's, baked into each vertex in
// CUSTOM0 (`AmbientBake`, GFX-5) and already darkened towards the prop's base,
// so the shape reads in the dark with no light or texture added (GFX-4).
// Ambient and fog are worked out as `level_wall.gdshader` does them, so a prop
// sits in its room's light and fades into the dark with the walls behind it.
//
// A skin pack's `mine_props` target dresses it (#2451, SKN-1, SKN-6). Without
// a pack, as under `default`, every `skin_use_*` is false and it draws exactly
// as before. With one, the images lie by the object rule (`skin_object_uv`,
// `SkinObjectUV`) in the prop's own space in metres: `RoomPropMeshes` works
// the rule out per vertex into UV, from the prop's centre, so the shader only
// divides by the tile. One picture covers the steel, the paint and the rock, so
// it is tinted by the material's own colour (#2661, SKN-2): a rock still reads
// as rock under a metal picture. The baked ambient still lights it; its
// emission image adds to that, untinted.
shader_type spatial;
render_mode ambient_light_disabled;

uniform vec3 albedo : source_color = vec3(0.3, 0.3, 0.3);
uniform float roughness_value = 0.8;
uniform float metallic_value = 0.0;
uniform vec3 fog_color : source_color = vec3(0.01, 0.012, 0.016);
uniform float fog_density = 0.035;
uniform bool skin_use_albedo = false;
uniform bool skin_use_normal = false;
uniform bool skin_use_roughness = false;
uniform bool skin_use_emission = false;
uniform sampler2D skin_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D skin_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D skin_roughness : filter_linear_mipmap, repeat_enable;
uniform sampler2D skin_emission : source_color, filter_linear_mipmap, repeat_enable;
uniform float skin_tile = 1.0;

// sRGB 0.5 in the linear light the shader works in. Dividing the tint by it
// makes a mid-grey picture show the material's own colour; without it every
// picture would be darkened towards black.
const float SKIN_MID_GREY = 0.214;

#include "res://view/skin_object_uv.gdshaderinc"

varying vec3 ambient;
// The face's outward normal in the props' own frame (the level's: props are
// never turned), and that frame's axes in view space, to lean the normal map
// along the picture's own axes.
varying vec3 prop_normal;
varying vec3 view_x;
varying vec3 view_y;
varying vec3 view_z;

void vertex() {
	ambient = CUSTOM0.rgb;
	prop_normal = NORMAL;
	view_x = (MODELVIEW_MATRIX * vec4(1.0, 0.0, 0.0, 0.0)).xyz;
	view_y = (MODELVIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	view_z = (MODELVIEW_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz;
}

void fragment() {
	vec2 skin_uv = UV / skin_tile;
	vec3 base = albedo;
	if (skin_use_albedo) {
		// A bright picture may pass 1.0; a surface cannot reflect more than it gets.
		base = min(texture(skin_albedo, skin_uv).rgb * albedo / SKIN_MID_GREY, vec3(1.0));
	}
	ALBEDO = base;
	ROUGHNESS = skin_use_roughness ? texture(skin_roughness, skin_uv).g : roughness_value;
	METALLIC = metallic_value;
	EMISSION = base * (1.0 - metallic_value) * ambient;
	if (skin_use_emission) {
		EMISSION += texture(skin_emission, skin_uv).rgb;
	}
	if (skin_use_normal) {
		// A tangent-space normal (Godot's, green up) leans the face towards
		// the picture's right by x and towards its top by y.
		vec3 skin_right;
		vec3 skin_up;
		skin_object_axes(normalize(prop_normal), skin_right, skin_up);
		vec3 right_view = normalize(skin_right.x * view_x + skin_right.y * view_y + skin_right.z * view_z);
		vec3 up_view = normalize(skin_up.x * view_x + skin_up.y * view_y + skin_up.z * view_z);
		vec2 lean = texture(skin_normal, skin_uv).xy * 2.0 - 1.0;
		NORMAL = normalize(NORMAL + lean.x * right_view + lean.y * up_view);
	}
	FOG = vec4(fog_color, 1.0 - exp(-fog_density * length(VERTEX)));
}
