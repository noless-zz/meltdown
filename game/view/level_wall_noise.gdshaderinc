// Value noise for the mine walls (`level_wall.gdshader`, #1292, #1645),
// kept apart so the wall shader stays one readable file (#1715).

// A value in 0..1 for each corner of the lattice cell at `i`, in the order
// (0,0), (1,0), (0,1), (1,1); sin-free, so it holds up at the large world
// coordinates of a mine on a phone GPU. Each corner is fract(x * y * (x + y))
// of its two scrambled coordinates. A cell has only two of each, so they are
// worked out once and shared by the corners: the same values for half the
// `fract`s (#2601).
vec4 lattice_hashes(vec2 i) {
	vec2 x = 50.0 * fract(vec2(i.x, i.x + 1.0) * 0.3183099 + 0.71);
	vec2 y = 50.0 * fract(vec2(i.y, i.y + 1.0) * 0.3183099 + 0.113);
	return fract(x.xyxy * y.xxyy * (x.xyxy + y.xxyy));
}

// Value noise and its two derivatives: (value, d/dx, d/dy).
vec3 value_noise(vec2 x) {
	vec2 i = floor(x);
	vec2 f = fract(x);
	vec2 u = f * f * (3.0 - 2.0 * f);
	vec2 du = 6.0 * f * (1.0 - f);
	vec4 h = lattice_hashes(i);
	float k = h.x - h.y - h.z + h.w;
	return vec3(h.x + (h.y - h.x) * u.x + (h.z - h.x) * u.y + k * u.x * u.y,
			du * vec2(h.y - h.x + k * u.y, h.z - h.x + k * u.x));
}

// Three octaves of value noise, centred on 0, with derivatives per noise unit.
// `footprint` is how many noise units a pixel covers: an octave fades out
// before its blotches shrink under about three pixels.
vec3 wear(vec2 x, float footprint) {
	vec3 sum = vec3(0.0);
	float amplitude = 0.5;
	float frequency = 1.0;
	for (int octave = 0; octave < 3; octave++) {
		float keep = 1.0 - smoothstep(0.15, 0.35, footprint * frequency);
		vec3 n = value_noise(x * frequency);
		sum += amplitude * keep * vec3(n.x - 0.5, n.yz * frequency);
		amplitude *= 0.5;
		frequency *= 2.0;
	}
	return sum / 0.875;
}
