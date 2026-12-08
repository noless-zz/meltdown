// A lit object surface dressed from outside by a skin pack (`Skins`), laid by
// the object rule (`skin_object_uv`, `SkinObjectUV`; SKN-1, SKN-2, proposed
// SKN-6). Shared by the reactor machine's housing, pipes and scorched wreck
// (`ReactorSkin`, target `reactor`, #1985) and the gun bodies (`WeaponSkin`,
// target `weapons`, #1986). Glowing parts (a reactor's core, a gun's core)
// are other materials and never read the pack.
//
// Without a pack, as under `default`, the surface is its material's colour,
// metallic and roughness, as the plain material drawn before skins was.
//
// With a pack its textures are laid on the object from outside in metres, in
// the object's own space: the space of the node its parts hang under, scaled
// to metres. A part is placed in that space by its rest transform (`rest_x`,
// `_y`, `_z`, `rest_origin`, per instance), so the picture belongs to the part
// and moves with it: the reactor wreck's knocked cap carries its picture askew.
//
// `skin_shade` keeps a wreck a wreck (SKN-2): the pack's colour and glow are
// multiplied by it and its roughness is drawn towards the material's own by
// it, so the reactor's scorched metal (shade 0.25 in `reactor_look.json`)
// stays dark and matt under any pack, while a shade of 1 shows the pack.
shader_type spatial;
// The plain material's own shading, so `default` draws exactly as before.
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec3 albedo_color : source_color = vec3(0.32, 0.34, 0.36);
uniform float metallic = 0.85;
uniform float roughness = 0.45;
uniform float skin_shade = 1.0;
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

// The part's rest transform in the object's own space (set per part by
// `ReactorSkin.lay` or `WeaponSkin.lay`).
instance uniform vec3 rest_x = vec3(1.0, 0.0, 0.0);
instance uniform vec3 rest_y = vec3(0.0, 1.0, 0.0);
instance uniform vec3 rest_z = vec3(0.0, 0.0, 1.0);
instance uniform vec3 rest_origin = vec3(0.0);

// The point and its outward normal in the object's own frame, in metres.
varying vec3 object_metres;
varying vec3 object_normal;
// The object's x, y and z axes in view space, to lean the normal map along
// the picture's own axes.
varying vec3 view_x;
varying vec3 view_y;
varying vec3 view_z;

void vertex() {
	mat3 part = mat3(rest_x, rest_y, rest_z);
	mat3 to_part = inverse(part);
	// The object's unit axis drawn in the world is one of its units in
	// metres; its own node is scaled evenly or not at all (the reactor's unit
	// is its radius, a dropped gun's its drawn size).
	vec3 world_x = (MODEL_MATRIX * vec4(to_part * vec3(1.0, 0.0, 0.0), 0.0)).xyz;
	object_metres = (part * VERTEX + rest_origin) * length(world_x);
	object_normal = transpose(to_part) * NORMAL;
	view_x = (MODELVIEW_MATRIX * vec4(to_part * vec3(1.0, 0.0, 0.0), 0.0)).xyz;
	view_y = (MODELVIEW_MATRIX * vec4(to_part * vec3(0.0, 1.0, 0.0), 0.0)).xyz;
	view_z = (MODELVIEW_MATRIX * vec4(to_part * vec3(0.0, 0.0, 1.0), 0.0)).xyz;
}

void fragment() {
	vec3 outward = normalize(object_normal);
	vec2 skin_uv = skin_object_uv(object_metres, outward) / skin_tile;
	ALBEDO = skin_use_albedo ? texture(skin_albedo, skin_uv).rgb * skin_shade : albedo_color;
	METALLIC = metallic;
	ROUGHNESS = skin_use_roughness ? mix(roughness, texture(skin_roughness, skin_uv).g, skin_shade) : roughness;
	if (skin_use_emission) {
		EMISSION = texture(skin_emission, skin_uv).rgb * skin_shade;
	}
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
