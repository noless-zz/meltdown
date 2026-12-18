shader_type spatial;
// The carrier's hangar behind the exit iris (#2231, `ExitIrisHangar`). The box
// stands in the rock behind the wall the iris is set into, so drawn plainly
// the wall would hide it. Instead only the pixels whose line of sight passes
// through the exit ring are kept, and each is given the depth of the point
// where that line crosses the gate plane, a little in front of the wall and
// behind the rearmost blade: the hangar covers the wall there, while the
// blades, the ship, the cockpit and anything else in front still cover the
// hangar. `ExitIrisHangar.gate_point` is this test's twin for the unit tests.
// Unshaded, its lights painted: no real-time light (PRF-2).
//
// A skin pack's `base_walls` and `base_floor` colour and emission images stand
// in for the side and back walls' and the deck's own grey (#2658, SKN-1), laid
// by the home base's rule (`skin_face_uv`) from each face's middle;
// `ExitIrisHangar.skin_uv` is its twin. `skin_light` is how much light falls on
// them at the mouth, falling off into the hangar as the grey does. The ceiling
// takes no image, as in the base, and a lit lamp is drawn as without a pack.
render_mode unshaded, cull_disabled, shadows_disabled;

uniform float gate_z;
uniform float gate_radius;
uniform float floor_y;
uniform float ceiling_y;
uniform float depth_m;
uniform float half_width;
uniform vec3 wall_color : source_color;
uniform vec3 far_color : source_color;
uniform float rib_spacing;
uniform float rib_width;
uniform vec3 strip_color : source_color;
uniform float strip_spacing;
uniform float strip_length;
uniform float strip_width;
uniform vec3 deck_color : source_color;
uniform float deck_lane;
uniform float deck_spacing;
uniform float deck_size;
uniform float back_band_height;
uniform float back_band_width;
uniform float skin_light;
uniform bool skin_use_albedo = false;
uniform bool skin_use_emission = false;
uniform sampler2D skin_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D skin_emission : source_color, filter_linear_mipmap, repeat_enable;
uniform float skin_tile = 2.0;
uniform bool deck_skin_use_albedo = false;
uniform bool deck_skin_use_emission = false;
uniform sampler2D deck_skin_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D deck_skin_emission : source_color, filter_linear_mipmap, repeat_enable;
uniform float deck_skin_tile = 2.0;

#include "res://view/skin_face_uv.gdshaderinc"

varying vec3 local_pos;
varying vec3 local_normal;
varying vec3 local_eye;

void vertex() {
	local_pos = VERTEX;
	local_normal = NORMAL;
	vec3 eye_world = (INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	local_eye = (inverse(MODEL_MATRIX) * vec4(eye_world, 1.0)).xyz;
}

// Whether `along` lies in the lit part of a run `lit_m` long every `spacing`.
float in_run(float along, float spacing, float lit_m) {
	return step(mod(along, spacing), lit_m);
}

// The hangar's `own` grey at this depth, or the pack's colour image in the
// light left there: the share of the mouth's light the grey still has. The
// pack's emission image adds to either, never past a white picture.
vec3 dressed(vec3 own, bool use_albedo, sampler2D albedo_image, bool use_emission, sampler2D emission_image,
		vec2 uv, vec2 dx, vec2 dy) {
	if (!use_albedo && !use_emission) {
		return own;
	}
	vec3 luma = vec3(0.2126, 0.7152, 0.0722);
	float light = skin_light * dot(own, luma) / max(dot(wall_color, luma), 1e-4);
	vec3 colour = use_albedo ? textureGrad(albedo_image, uv, dx, dy).rgb * light : own;
	if (use_emission) {
		colour += textureGrad(emission_image, uv, dx, dy).rgb * light;
	}
	return min(colour, vec3(max(light, own.b)));
}

void fragment() {
	// Before any discard, where a pixel's neighbours are still all drawn.
	vec2 face_uv = skin_face_uv(local_pos - vec3(0.0, (floor_y + ceiling_y) * 0.5, depth_m * 0.5), local_normal);
	vec2 uv_dx = dFdx(face_uv);
	vec2 uv_dy = dFdy(face_uv);

	vec3 ray = local_pos - local_eye;
	if (local_eye.z >= gate_z || local_pos.z <= gate_z) {
		discard;
	}
	vec3 gate = local_eye + ray * ((gate_z - local_eye.z) / ray.z);
	if (length(gate.xy) > gate_radius) {
		discard;
	}
	vec4 clip = PROJECTION_MATRIX * VIEW_MATRIX * MODEL_MATRIX * vec4(gate, 1.0);
	DEPTH = clip.z / clip.w;

	float far = clamp(local_pos.z / depth_m, 0.0, 1.0);
	vec3 colour = mix(wall_color, far_color, sqrt(far));
	vec3 own_colour = colour;
	if (local_normal.y > 0.5) {
		colour = dressed(colour, deck_skin_use_albedo, deck_skin_albedo, deck_skin_use_emission, deck_skin_emission,
				face_uv / deck_skin_tile, uv_dx / deck_skin_tile, uv_dy / deck_skin_tile);
	} else if (local_normal.y > -0.5) {
		colour = dressed(colour, skin_use_albedo, skin_albedo, skin_use_emission, skin_emission,
				face_uv / skin_tile, uv_dx / skin_tile, uv_dy / skin_tile);
	}
	float rib = step(mod(local_pos.z, rib_spacing), rib_width);
	float ribbed = 1.0 - 0.45 * rib * step(abs(local_normal.z), 0.5);
	colour *= ribbed;
	float dim = 1.0 - 0.7 * far;
	vec3 lit = vec3(0.0);
	if (local_normal.y < -0.5) {
		// Ceiling: two rows of light strips running into the hangar.
		float across = step(abs(abs(local_pos.x) - half_width * 0.5), strip_width * 0.5);
		lit += strip_color * across * in_run(local_pos.z, strip_spacing, strip_length) * dim;
	} else if (local_normal.y > 0.5) {
		// Deck: a lane of amber lamps either side of the middle.
		float across = step(abs(abs(local_pos.x) - deck_lane), deck_size * 0.5);
		lit += deck_color * across * in_run(local_pos.z + deck_size * 0.5, deck_spacing, deck_size) * dim;
	} else if (local_normal.z < -0.5) {
		// Back wall: one dim band where the cradles stand.
		float band = step(abs(local_pos.y - (floor_y + back_band_height)), back_band_width * 0.5);
		lit += strip_color * band * 0.5;
	}
	if (dot(lit, lit) > 0.0) {
		colour = own_colour * ribbed;
	}
	ALBEDO = min(colour + lit, vec3(1.0));
}
