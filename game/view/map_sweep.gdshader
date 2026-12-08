// The held map's open sweep (#1996, MAP-1, GFX-6): drawn over the map's lines
// as their overlay, a band of light added onto them, so no line is ever drawn
// dimmer than it is without it. Model space, so zoom, turn and the cockpit
// mount carry the band with the map. Drawn on the lines only: no full-screen pass.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled, fog_disabled;

uniform vec3 tint : source_color = vec3(0.3, 0.85, 1.0);
// 0 adds nothing; the band's peak adds `tint` times this.
uniform float strength : hint_range(0.0, 1.0) = 0.0;
// The band's centre and half width, metres up the lines' own Y axis.
uniform float centre = -10.0;
uniform float half_band = 0.025;

varying float height;

void vertex() {
	height = VERTEX.y;
}

void fragment() {
	// The same profile as `MapSweep.boost`, so the tests speak for what is drawn.
	float d = abs(height - centre) / max(half_band, 0.0001);
	float boost = d < 1.0 ? strength * (0.5 + 0.5 * cos(PI * d)) : 0.0;
	ALBEDO = tint * boost;
}
