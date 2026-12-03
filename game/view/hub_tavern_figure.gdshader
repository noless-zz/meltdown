shader_type spatial;

// One rescued miner per instance in the home base's tavern (#1769). Built by
// `HubTavernFigureMesh`: UV.x is the vertex's paint (7 = the miner's role
// colour, from INSTANCE_CUSTOM.rgb) and UV.y its part (0 upper body, 1 thigh,
// 2 shin, 3 stool). INSTANCE_CUSTOM.a is the seat height in metres, 0 when the
// miner stands: then the stool folds to nothing. Seated, the upper body drops
// onto the seat, the thighs swing forward about the hip and the shins reach
// from the knees to the floor. One mesh and one material for the whole crowd,
// so it costs one draw call (PRF-4).

uniform vec3 paints[8];
uniform float hip_m = 0.9;
uniform float thigh_m = 0.45;
uniform float sit_lift_m = 0.08;

varying vec3 tint;

void vertex() {
	int paint = int(round(UV.x));
	float part = UV.y;
	float seat = INSTANCE_CUSTOM.a;
	tint = paint >= 7 ? INSTANCE_CUSTOM.rgb : paints[paint];
	if (seat <= 0.0) {
		if (part > 2.5) {
			VERTEX = vec3(0.0);
		}
	} else {
		float hip_line = seat + sit_lift_m;
		if (part < 0.5) {
			VERTEX.y -= hip_m - hip_line;
		} else if (part < 1.5) {
			// A quarter turn about the hip's x axis: down becomes forward (-z).
			float down = VERTEX.y - hip_m;
			float ahead = VERTEX.z;
			VERTEX.y = hip_line - ahead;
			VERTEX.z = down;
			NORMAL = vec3(NORMAL.x, -NORMAL.z, NORMAL.y);
		} else if (part < 2.5) {
			VERTEX.y *= hip_line / (hip_m - thigh_m);
			VERTEX.z -= thigh_m;
		} else {
			VERTEX.y *= seat;
		}
	}
}

void fragment() {
	ALBEDO = tint;
	ROUGHNESS = 0.8;
	METALLIC = 0.0;
}
