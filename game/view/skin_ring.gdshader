// The salvage ring round a dropped part (`SalvageRing`), dressed from outside
// by a skin pack's `pickups` target (`RingSkin`, #1987; SKN-1, SKN-2, proposed
// SKN-6). One material is shared by every ring; how bright each ring glows is
// its own `glow_energy`, so a pack adds no material per ring (PRF-4).
//
// Without a pack, as under `default`, the ring draws as the plain emissive
// material before skins did: its colour, matt and not metallic, glowing its
// colour at its energy. With a pack only its surface changes: the pack's
// colour image, roughness and normal are laid on it by the object rule
// (`skin_object_uv`, `SkinObjectUV`) in the ring's own space in metres. The
// colour image only sets the ring's brightness between `skin_floor` and full,
// never its hue, as on a shot (`skin_shot.gdshader`): a ring far out of reach
// glows only faintly, so a white or coloured picture would otherwise hide its
// colour. Its glow is always `glow_color * glow_energy`, the look data's; the
// pack's emission image never reaches it (SKN-2).
shader_type spatial;
// The plain material's own shading, so `default` draws exactly as before.
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec3 albedo_color : source_color = vec3(0.9, 0.9, 0.9);
uniform vec3 glow_color : source_color = vec3(0.9, 0.9, 0.9);
uniform float metallic = 0.0;
uniform float roughness = 1.0;
uniform bool skin_use_albedo = false;
uniform bool skin_use_normal = false;
uniform bool skin_use_roughness = false;
uniform bool skin_use_emission = false;
uniform sampler2D skin_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D skin_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D skin_roughness : filter_linear_mipmap, repeat_enable;
uniform sampler2D skin_emission : source_color, filter_linear_mipmap, repeat_enable;
uniform float skin_tile = 1.0;
// How dark the pack's colour image may make the ring, black in the picture.
uniform float skin_floor = 0.6;

#include "res://view/skin_object_uv.gdshaderinc"

// How bright this ring glows now (`SalvageRing.energy_for`), set per ring.
instance uniform float glow_energy = 0.0;

// The point and its outward normal in the ring's own frame, in metres (the
// ring's node is never scaled: its mesh is built in metres).
varying vec3 object_metres;
varying vec3 object_normal;
// The ring's x, y and z axes in view space, to lean the normal map along the
// picture's own axes.
varying vec3 view_x;
varying vec3 view_y;
varying vec3 view_z;

void vertex() {
	object_metres = VERTEX;
	object_normal = NORMAL;
	view_x = (MODELVIEW_MATRIX * vec4(1.0, 0.0, 0.0, 0.0)).xyz;
	view_y = (MODELVIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	view_z = (MODELVIEW_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz;
}

void fragment() {
	vec3 outward = normalize(object_normal);
	vec2 skin_uv = skin_object_uv(object_metres, outward) / skin_tile;
	float brightness = 1.0;
	if (skin_use_albedo) {
		vec3 seen = texture(skin_albedo, skin_uv).rgb;
		float luma = dot(seen, vec3(0.2126, 0.7152, 0.0722));
		brightness = mix(skin_floor, 1.0, clamp(luma, 0.0, 1.0));
	}
	ALBEDO = albedo_color * brightness;
	METALLIC = metallic;
	ROUGHNESS = skin_use_roughness ? texture(skin_roughness, skin_uv).g : roughness;
	EMISSION = glow_color * glow_energy;
	if (skin_use_normal) {
		// A tangent-space normal (Godot's, green up) leans the face towards
		// the picture's right by x and towards its top by y.
		vec3 skin_right;
		vec3 skin_up;
		skin_object_axes(outward, skin_right, skin_up);
		vec3 right_view = normalize(skin_right.x * view_x + skin_right.y * view_y + skin_right.z * view_z);
		vec3 up_view = normalize(skin_up.x * view_x + skin_up.y * view_y + skin_up.z * view_z);
		vec2 lean = texture(skin_normal, skin_uv).xy * 2.0 - 1.0;
		NORMAL = normalize(NORMAL + lean.x * right_view + lean.y * up_view);
	}
}
