// Value noise for the mine walls (`level_wall.gdshader`, #1292, #1645),
// kept apart so the wall shader stays one readable file (#1715).

// A value in 0..1 per lattice point; sin-free, so it holds up at the large
// world coordinates of a mine on a phone GPU.
float lattice_hash(vec2 p) {
	p = 50.0 * fract(p * 0.3183099 + vec2(0.71, 0.113));
	return fract(p.x * p.y * (p.x + p.y));
}

// Value noise and its two derivatives: (value, d/dx, d/dy).
vec3 value_noise(vec2 x) {
	vec2 i = floor(x);
	vec2 f = fract(x);
	vec2 u = f * f * (3.0 - 2.0 * f);
	vec2 du = 6.0 * f * (1.0 - f);
	float a = lattice_hash(i);
	float b = lattice_hash(i + vec2(1.0, 0.0));
	float c = lattice_hash(i + vec2(0.0, 1.0));
	float d = lattice_hash(i + vec2(1.0, 1.0));
	float k = a - b - c + d;
	return vec3(a + (b - a) * u.x + (c - a) * u.y + k * u.x * u.y,
			du * vec2(b - a + k * u.y, c - a + k * u.x));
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
