// The reactor machine's housing, pipes and scorched wreck (#1310, GFX-2), and
// the skin pack's textures on them (`Skins`, target `reactor`, #1985, part 3b
// of #1945; SKN-1, SKN-2, proposed SKN-6). `ReactorSkin` builds the material
// and lays each part; the core, its glow and light and the wreck's flames are
// other nodes and never read the pack.
//
// Without a pack, as under `default`, the surface is its material's colour,
// metallic and roughness, as the plain material drawn before skins was.
//
// With a pack its textures are laid on the machine from outside in metres
// (`skin_object_uv`, `SkinObjectUV`), in the reactor's own space: the
// machine's unit space, where 1 is the reactor's radius, scaled to metres. A
// part is placed in that space by its rest transform (`machine_x`, `_y`, `_z`,
// `machine_origin`, per instance), so the picture belongs to the part and
// moves with it: the wreck's knocked cap carries its picture askew.
//
// `skin_shade` keeps the wreck a wreck (SKN-2): the pack's colour and glow are
// multiplied by it and its roughness is drawn towards the material's own by
// it, so the scorched metal (shade 0.25 in `reactor_look.json`) stays dark
// and matt under any pack, while the live housing (shade 1) shows the pack.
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

// The part's rest transform in the machine's unit space (set per part by
// `ReactorSkin.lay`).
instance uniform vec3 machine_x = vec3(1.0, 0.0, 0.0);
instance uniform vec3 machine_y = vec3(0.0, 1.0, 0.0);
instance uniform vec3 machine_z = vec3(0.0, 0.0, 1.0);
instance uniform vec3 machine_origin = vec3(0.0);

// The point and its outward normal in the reactor's own frame, in metres.
varying vec3 object_metres;
varying vec3 object_normal;
// The reactor's x, y and z axes in view space, to lean the normal map along
// the picture's own axes.
varying vec3 view_x;
varying vec3 view_y;
varying vec3 view_z;

void vertex() {
	mat3 part = mat3(machine_x, machine_y, machine_z);
	mat3 to_part = inverse(part);
	// The machine's unit axis drawn in the world is one radius long; the
	// reactor's own node is never scaled, so that length is the radius.
	vec3 world_x = (MODEL_MATRIX * vec4(to_part * vec3(1.0, 0.0, 0.0), 0.0)).xyz;
	object_metres = (part * VERTEX + machine_origin) * length(world_x);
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
