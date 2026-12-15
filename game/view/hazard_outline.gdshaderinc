// The warning outline every hazard piece glows with (#2442; RUN-4, LGT-1,
// SKN-2, GFX-4, CMF-3): one reserved colour from `hazard_look.json`, steady,
// drawn by the piece's own material in its own pass, so it adds no light, no
// material and no draw call. `HazardLook.rim_strength` and
// `HazardLook.edge_strength` hold the same rules in GDScript for the tests;
// change both together.
//
// - A round piece (a rock, a flame): full where its surface turns edge-on to
//   the eye, fading out by `outline_rim` of facing, so its silhouette is drawn.
// - A slab (`outline_box`): full along its box edges, fading out
//   `outline_edge_m` in, so a door or cave-in seen square on is still framed.
//
// A skin pack never sets these uniforms: a hazard is outlined alike under
// every pack.

uniform vec3 outline_color : source_color = vec3(0.0);
uniform float outline_energy = 0.0;
uniform float outline_rim = 0.35;
uniform float outline_edge_m = 0.12;
uniform bool outline_box = false;

// 0 to 1: how much of the outline shows at a point of view-space normal
// `normal`, view direction `view`, `metres` from the centre of a piece whose
// half size is `half_m`, all in the piece's own frame for the last two.
float hazard_outline(vec3 normal, vec3 view, vec3 metres, vec3 half_m) {
	if (outline_energy <= 0.0) {
		return 0.0;
	}
	if (outline_box) {
		// On a box face one gap is about zero; the edge is the middle one.
		vec3 gap = max(half_m - abs(metres), vec3(0.0));
		float edge = gap.x + gap.y + gap.z - min(gap.x, min(gap.y, gap.z)) - max(gap.x, max(gap.y, gap.z));
		return 1.0 - smoothstep(outline_edge_m * 0.6, outline_edge_m, edge);
	}
	float facing = abs(dot(normalize(normal), normalize(view)));
	return 1.0 - smoothstep(outline_rim * 0.6, outline_rim, facing);
}
