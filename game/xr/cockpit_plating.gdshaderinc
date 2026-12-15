// The home base's wear noise (#2374, GFX-2) for the cockpit surface: the
// same hash and smooth noise as `hub_room_wear.gdshaderinc`, so the cockpit's
// worn patches have the base's sizes and shapes. Copied rather than included
// because that file also holds the base's uniforms and fragment(); keep the
// two the same (`test_cockpit_plating.gd` compares them).

float plating_hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float plating_noise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(mix(plating_hash(i), plating_hash(i + vec3(1.0, 0.0, 0.0)), f.x), mix(plating_hash(i + vec3(0.0, 1.0, 0.0)), plating_hash(i + vec3(1.0, 1.0, 0.0)), f.x), f.y),
		mix(mix(plating_hash(i + vec3(0.0, 0.0, 1.0)), plating_hash(i + vec3(1.0, 0.0, 1.0)), f.x), mix(plating_hash(i + vec3(0.0, 1.0, 1.0)), plating_hash(i + vec3(1.0, 1.0, 1.0)), f.x), f.y),
		f.z);
}
