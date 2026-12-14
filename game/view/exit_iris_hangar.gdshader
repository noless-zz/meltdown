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

void fragment() {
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
	float rib = step(mod(local_pos.z, rib_spacing), rib_width);
	colour *= 1.0 - 0.45 * rib * step(abs(local_normal.z), 0.5);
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
	ALBEDO = min(colour + lit, vec3(1.0));
}
