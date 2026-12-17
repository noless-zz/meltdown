// Fallen debris, a rock or a slab, dressed by a skin pack's `hazards` target
// (`HazardSkin`, #1988, part 3e of #1945; SKN-1, SKN-2, proposed SKN-6,
// RUN-4). The warnings and the held shell are other materials and never read
// the pack.
//
// Without a pack, as under `default`, it draws as the plain material before
// it did: its colour, roughness and metallic, and its own faint glow, so it
// reads in the dark mine (LGT-1).
//
// With a pack the images are laid by the object rule (`skin_object_uv`,
// `SkinObjectUV`) in the piece's own space in metres: the node's scale is
// taken per axis, so a stretched slab shows the picture at the slot's size on
// every side and the arrow of the test picture points up on each of them. The
// pack's colour, roughness and normal images are the surface; its emission
// image adds to the look's glow, never replaces it.
//
// Over all of that the piece glows at its edges in the one hazard warning
// colour (`hazard_outline.gdshaderinc`, #2442): a rock at its silhouette, a
// slab (`outline_box`) along its box edges, and a door's stripes are drawn in
// it too (#2564). No pack reaches the outline.
shader_type spatial;
// The plain material's own shading, so `default` draws exactly as before.
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec4 albedo_color : source_color = vec4(1.0);
uniform float metallic = 0.0;
uniform float roughness = 1.0;
uniform vec3 emission_color : source_color = vec3(0.0);
uniform float emission_energy = 1.0;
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

// The point and its outward normal in the piece's own frame, in metres.
varying vec3 piece_metres;
varying vec3 piece_normal;
// Half the piece's size in metres: a unit mesh scaled per axis.
varying vec3 piece_half;
// The piece's x, y and z axes in view space, to lean the normal map along the
// picture's own axes.
varying vec3 view_x;
varying vec3 view_y;
varying vec3 view_z;

void vertex() {
	// Debris is placed and scaled; only a rubble heap is turned, about y and
	// uniformly scaled, so its scale is still each axis's length.
	vec3 piece_scale = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	piece_metres = VERTEX * piece_scale;
	piece_normal = NORMAL / piece_scale;
	piece_half = 0.5 * piece_scale;
	view_x = (MODELVIEW_MATRIX * vec4(1.0, 0.0, 0.0, 0.0)).xyz;
	view_y = (MODELVIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	view_z = (MODELVIEW_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz;
}

void fragment() {
	vec3 outward = normalize(piece_normal);
	vec2 skin_uv = skin_object_uv(piece_metres, outward) / skin_tile;
	// Taken before a pack's normal image leans the face, so no pack moves it.
	float outline = hazard_outline(NORMAL, VIEW, piece_metres, piece_half);
	ALBEDO = skin_use_albedo ? texture(skin_albedo, skin_uv).rgb : albedo_color.rgb;
	METALLIC = metallic;
	ROUGHNESS = skin_use_roughness ? texture(skin_roughness, skin_uv).g : roughness;
	EMISSION = emission_color * emission_energy;
	if (skin_use_emission) {
		EMISSION += texture(skin_emission, skin_uv).rgb;
	}
	// A door's warning stripes (#2564) are painted red in its mesh
	// (`HazardShapes.STRIPE`); everything else is white. They are drawn in the
	// outline colour, under the outline itself: the door's "this blocks you" mark.
	float stripe = step(0.5, COLOR.r) * (1.0 - step(0.5, COLOR.g));
	ALBEDO = mix(ALBEDO, outline_color, stripe);
	EMISSION = mix(EMISSION, outline_color * outline_energy * 0.5, stripe);
	EMISSION = mix(EMISSION, outline_color * outline_energy, outline);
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
