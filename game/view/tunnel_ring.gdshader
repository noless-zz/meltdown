// The rings across tunnels (`TunnelRings`, #2368): one colour at one energy, lit
// by nothing, so they add no light and cost a pixel next to nothing (GFX-4).
// Fog is worked out as `level_wall.gdshader` does it, so a far ring fades into
// the dark with the wall it stands on. The meltdown uniforms are that shader's
// too, set by `MeltdownWalls`: a ring turns and pulses as the guide strips do.
shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;

uniform vec3 ring_color : source_color = vec3(0.0);
uniform float ring_energy = 0.0;
uniform vec3 fog_color : source_color = vec3(0.01, 0.012, 0.016);
uniform float fog_density = 0.035;
// (ramp 0..1, wall emission, strip brightness), from `MeltdownWalls.amount`.
uniform vec3 meltdown = vec3(0.0, 0.0, 1.0);
uniform vec3 meltdown_strip : source_color = vec3(1.0);

void fragment() {
	vec3 glow = mix(ring_color, meltdown_strip, meltdown.x) * ring_energy * meltdown.z;
	// VERTEX is the view-space position here, so its length is the distance.
	ALBEDO = mix(glow, fog_color, 1.0 - exp(-fog_density * length(VERTEX)));
}
