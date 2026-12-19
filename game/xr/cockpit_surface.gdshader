// Cockpit surface (#659, GFX-2, GFX-4): a lit interior tone with simple panel
// lines and optional rivets, an edge highlight along a shape's long edges, and
// a little self-light so the frame never reads black on black in a dark mine.
//
// Every value comes from the cockpit data file through `CockpitLook`; nothing
// is imported art. The pattern is computed, not sampled, so there is no
// texture to mipmap: instead it fades to the plain tone wherever a panel
// covers too few pixels to draw it cleanly, which is what a mipmap would do
// and keeps it from shimmering (#659 criterion 3).
//
// The frame is drawn from unit quads and boxes, one instance per 10 degree
// cell, scaled per instance. The pattern is laid out in metres across each
// face, with a whole number of panels per cell, so cells line up. Cells
// overlap their neighbours by a few percent; inside that margin every piece
// draws a panel line, so both overlapping pieces show the same thing there.
//
// Since #1306 each surface is physically based (`CockpitFinish`): its own
// roughness and metalness, panel seams pressed in and bolts raised in the
// shading normal, so the headlight and bolt lights catch their edges, and
// worn patches rubbed toward bare metal. The normal is bent from the slope of
// a computed height, so there is no normal map either. With every finish
// value neutral the surface draws exactly as before.
//
// A skin pack (`Skins`, SKN-1, #1648) may give the surfaces a colour, normal,
// roughness and emission texture, repeating every `skin_tile` metres. Since
// #2026 (SKN-6) it lies one known way seen from the seat: the object rule
// (`skin_object_uv`, `SkinObjectUV`) in the cockpit's own space, the eye at the
// origin and -Z ahead, with each face's normal taken towards the seat. Beside
// or ahead of the pilot the image's top is the cockpit's up and it reads
// unmirrored from the seat; on the roof and floor its top points ahead (-Z).
// `CockpitMaterials.skin_uv` holds the same choice in GDScript for the tests.
// The colour texture stands in for the base
// colour (the dash's tint and the panel pattern still apply), the roughness
// texture's green channel for the roughness, and the emission texture adds to
// the glow. Each is read only when its `skin_use_` flag is set; with none set,
// as under the pack `default`, the surface draws exactly as before.
//
// Since #2374 the structure also takes the home base's plating and wear
// (`hub_room_wear.gdshaderinc`, GFX-2), so ship, base and mine read as one
// world: the same noise at the same sizes darkens and roughens worn patches,
// and the long edges (`edge_axis`) wear to bare metal in a band as wide as the
// base's. The patches are laid in the cockpit's own space, so they run on
// across the cells. The cockpit's own panel lines stand in for the base's
// seams. A skin pack's colour and roughness stand in for the surface's own
// under the plating, as on the base. With both values 0 nothing changes.
//
// Since #2660 the bare band runs unbroken along a rib, whatever number of
// pieces it is built from. Two things broke it: the panel line pressed in at
// each piece's ends, whose bevel caught the light on the bare metal, and the
// faces where two pieces meet, which were marked as edges. Now only the lines
// along the rib cross the band, and a face shared with the next piece
// (`joined_ends`, from `CockpitFrame`) has no edge.
//
// Since #2681 a pillar's pieces are tapered, so each is as wide at its ends as
// the piece it meets: `INSTANCE_CUSTOM.zw` is how much wider the high end is
// than the low one, in front and at the back (`CockpitGeometry.taper`). The pattern narrows with it. With
// a taper of 0, as on every other part, the surface draws exactly as before.
//
// Not fogged: the cockpit is inside the ship, like the status panel.
shader_type spatial;
render_mode blend_mix, cull_disabled, fog_disabled, shadows_disabled;

uniform vec3 base_color : source_color = vec3(0.3, 0.33, 0.38);
uniform vec3 edge_color : source_color = vec3(0.6, 0.7, 0.8);
// Width of the edge highlight, metres; 0 draws none.
uniform float edge_width_m = 0.0;
// Which face directions get the edge highlight: x across the cell's yaw
// edges, y across its pitch edges. (0, 0) for the shell.
uniform vec2 edge_axis = vec2(0.0, 0.0);
// Fraction of the surface's own colour it gives off with no light at all.
uniform float glow = 0.4;
// Panel size, metres.
uniform float pattern_scale_m = 0.1;
// How much darker a panel line is, and how much lighter a rivet, 0..1.
uniform float pattern_contrast = 0.1;
// Rivet diameter as a fraction of a panel; 0 draws none.
uniform float rivet_size = 0.0;
// Fraction of each face edge that overlaps a neighbour (CockpitFrame.OVERLAP).
uniform float overlap_margin = 0.0238;
// The surface's finish (#1306); the defaults are the look before it.
uniform float roughness = 0.75;
uniform float metallic = 0.0;
// Depth of the seams and height of the bolts in the shading normal, metres.
uniform float seam_depth_m = 0.0;
uniform float bolt_height_m = 0.0;
// Share of the surface worn toward bare metal, and the size of a worn patch.
uniform float wear = 0.0;
uniform float wear_scale_m = 0.05;
// The base's plating (#2374): its `wear` and `edge`, 0..1 (`CockpitFinish`).
uniform float plating_wear = 0.0;
uniform float plating_edge = 0.0;
// The dash: each instance's colour scales the base colour, and its custom
// data is the colour of the lamp it carries (`CockpitDash`).
uniform bool instance_tint = false;
// A rib's pieces carry in their custom data which of their ends, along the
// axis `edge_axis` leaves out, meet the next piece: x the low end, y the high;
// and in z and w the piece's taper, front and back.
uniform bool joined_ends = false;
uniform bool skin_use_albedo = false;
uniform bool skin_use_normal = false;
uniform bool skin_use_roughness = false;
uniform bool skin_use_emission = false;
uniform sampler2D skin_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D skin_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D skin_roughness : filter_linear_mipmap, repeat_enable;
uniform sampler2D skin_emission : source_color, filter_linear_mipmap, repeat_enable;
uniform float skin_tile = 0.5;

#include "res://view/skin_object_uv.gdshaderinc"
#include "res://xr/cockpit_plating.gdshaderinc"

// How bright a dash lamp glows; it lights nothing else (GFX-4).
const float LAMP_ENERGY = 1.5;
// Width of the bare band along a worn edge, metres: the base's `EDGE_M`.
const float PLATING_EDGE_M = 0.025;

varying vec2 face_uv;
varying vec2 face_size;
varying vec3 tint;
varying vec3 lamp;
varying vec2 wear_offset;
// `edge_axis` for this face: zero on a face shared with the next piece.
varying flat vec2 face_edge_axis;
// The piece's taper on the faces whose width it changes along `face_uv.y`.
varying flat float face_taper;

void vertex() {
	// The instance's scale along each local axis is its size in metres.
	vec3 scale = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	vec3 n = abs(NORMAL);
	face_taper = 0.0;
	float taper = joined_ends ? mix(INSTANCE_CUSTOM.w, INSTANCE_CUSTOM.z, VERTEX.z + 0.5) : 0.0;
	float spread = 1.0 + taper * VERTEX.y;
	if (n.z > 0.5) {
		face_taper = taper;
		face_uv = vec2(VERTEX.x * spread, VERTEX.y) + 0.5;
		face_size = scale.xy;
	} else if (n.x > 0.5) {
		face_uv = VERTEX.zy + 0.5;
		face_size = scale.zy;
	} else {
		face_uv = VERTEX.xz + 0.5;
		face_size = scale.xz;
	}
	tint = vec3(1.0);
	lamp = vec3(0.0);
	if (instance_tint) {
		tint = COLOR.rgb;
		lamp = INSTANCE_CUSTOM.rgb;
	}
	face_edge_axis = edge_axis;
	if (joined_ends) {
		// The rib runs along x where its long edges are the pitch edges, else y.
		float end = edge_axis.y > 0.5 ? NORMAL.x : NORMAL.y;
		if ((end < -0.5 && INSTANCE_CUSTOM.x > 0.5) || (end > 0.5 && INSTANCE_CUSTOM.y > 0.5)) {
			face_edge_axis = vec2(0.0);
		}
	}
	if (taper != 0.0) {
		VERTEX.x *= spread;
		if (n.x > 0.5) {
			// The side leans with the taper; divided by the scale, as the
			// instance's matrix multiplies the normal by it.
			NORMAL = vec3(NORMAL.x / scale.x, -0.5 * taper * scale.x / (scale.y * scale.y), 0.0);
		}
	}
	// Each piece wears differently, so the cells do not repeat one patch.
	wear_offset = vec2(float(INSTANCE_ID) * 7.31, float(INSTANCE_ID) * 3.17);
}

float hash2(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1030));
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x);
}

// Smooth value noise, 0..1, one cell per unit.
float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash2(i);
	float b = hash2(i + vec2(1.0, 0.0));
	float c = hash2(i + vec2(0.0, 1.0));
	float d = hash2(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

// Distance in metres from `uv` to the nearest panel border along one axis,
// with `size` metres of face and panels of about `scale` metres between the
// overlap margins. Inside a margin it is 0: a line.
float border_distance(float uv, float size, float scale) {
	float inner = 1.0 - 2.0 * overlap_margin;
	float t = (uv - overlap_margin) / inner;
	if (t <= 0.0 || t >= 1.0) {
		return 0.0;
	}
	float panels = max(1.0, round(size * inner / scale));
	float g = fract(t * panels);
	return min(g, 1.0 - g) * size * inner / panels;
}

void fragment() {
	vec2 metres = face_uv * face_size;
	vec2 pixel = fwidth(metres);
	float pixel_m = max(max(pixel.x, pixel.y), 1e-6);
	// Fade the pattern out where a panel spans fewer than about ten pixels.
	float detail = 1.0 - smoothstep(0.08, 0.2, pixel_m / pattern_scale_m);
	float contrast = pattern_contrast * detail;

	// `uv` and `size` follow a tapered face's own sides.
	vec2 uv = face_uv;
	vec2 size = face_size;
	float spread = 1.0;
	if (face_taper != 0.0) {
		spread = 1.0 + face_taper * (face_uv.y - 0.5);
		uv.x = (face_uv.x - 0.5) / spread + 0.5;
		size.x *= spread;
	}
	// The panels are counted at the face's middle width, so none appears part way.
	vec2 d = vec2(border_distance(uv.x, face_size.x, pattern_scale_m) * spread,
		border_distance(uv.y, face_size.y, pattern_scale_m));
	float bare_band = 0.0;
	if (plating_edge > 0.0 && face_edge_axis != vec2(0.0)) {
		vec2 to_edge = min(uv, 1.0 - uv) * size;
		float along = min(mix(1e3, to_edge.x, face_edge_axis.x), mix(1e3, to_edge.y, face_edge_axis.y));
		// A rim or pillar can be narrower than two of the base's bands;
		// it keeps a fifth of its width either side, not a bare face.
		float across = min(mix(1e3, size.x, face_edge_axis.x), mix(1e3, size.y, face_edge_axis.y));
		float band = min(PLATING_EDGE_M, 0.2 * across);
		float blur = max(fwidth(along), 1e-4);
		bare_band = 1.0 - smoothstep(band - blur, band + blur, along);
	}
	float line_half = pattern_scale_m * 0.035;
	float line = 1.0 - smoothstep(line_half, line_half + pixel_m, min(d.x, d.y));
	// On the bare metal only the panel lines along it are drawn (#2660).
	vec2 d_along = mix(vec2(1e3), d, face_edge_axis);
	float along_distance = min(d_along.x, d_along.y);
	line = mix(line, 1.0 - smoothstep(line_half, line_half + pixel_m, along_distance), bare_band);

	float rivet = 0.0;
	if (rivet_size > 0.0) {
		// A rivet near each panel corner, inset from both borders.
		vec2 inset = d - vec2(pattern_scale_m * 0.15);
		float radius = rivet_size * pattern_scale_m * 0.5;
		rivet = 1.0 - smoothstep(radius, radius + pixel_m, length(inset));
	}
	float tone = 1.0 - contrast * line + contrast * rivet * (1.0 - line);

	vec2 skin_uv = vec2(0.0);
	vec3 seat_normal = vec3(0.0, 0.0, 1.0);
	// The cockpit's frame in view space, to lean the normal map along the
	// image's own axes.
	mat3 cockpit_to_view = mat3(1.0);
	if (skin_use_albedo || skin_use_normal || skin_use_roughness || skin_use_emission) {
		// In fragment() MODEL_MATRIX is the part node's own transform, without
		// its multimesh instance's (unlike in vertex(), in all three
		// renderers). Each part sits at the frame's origin, so this is the
		// cockpit's frame: the eye point, -Z ahead, +Y up (`CockpitFrame`).
		mat4 view_to_cockpit = inverse(MODEL_MATRIX) * INV_VIEW_MATRIX;
		vec3 seat_metres = (view_to_cockpit * vec4(VERTEX, 1.0)).xyz;
		seat_normal = normalize(mat3(view_to_cockpit) * NORMAL);
		// Towards the seat, so the image reads right from inside the cockpit.
		if (dot(seat_normal, seat_metres) > 0.0) {
			seat_normal = -seat_normal;
		}
		skin_uv = skin_object_uv(seat_metres, seat_normal) / skin_tile;
		cockpit_to_view = mat3(VIEW_MATRIX) * mat3(MODEL_MATRIX);
	}
	vec3 base = skin_use_albedo ? texture(skin_albedo, skin_uv).rgb : base_color;
	vec3 color = base * tint * tone;
	float rough = skin_use_roughness ? texture(skin_roughness, skin_uv).g : roughness;
	float metal = metallic;
	if (wear > 0.0) {
		float n = value_noise(metres / wear_scale_m + wear_offset) * 0.65
			+ value_noise(metres / wear_scale_m * 2.7 + wear_offset.yx) * 0.35;
		float worn = smoothstep(1.0 - wear * 0.7, 1.05 - wear * 0.6, n) * detail;
		color *= 1.0 + 0.35 * worn;
		rough = mix(rough, rough * 0.45, worn);
		metal = mix(metal, 1.0, worn * 0.6);
	}
	if (plating_wear > 0.0 || plating_edge > 0.0) {
		// The point in the cockpit's own space: in fragment() MODEL_MATRIX is
		// the part node's transform (see the skin above), a rotation and an
		// offset, so its transpose undoes the rotation without an inverse.
		vec3 world = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
		vec3 p = transpose(mat3(MODEL_MATRIX)) * (world - MODEL_MATRIX[3].xyz);
		float n = plating_noise(p * 2.1) * 0.7 + plating_noise(p * 8.3) * 0.3;
		float worn = plating_wear > 0.0 ? smoothstep(1.0 - plating_wear - 0.12, 1.0 - plating_wear + 0.12, n) : 0.0;
		float bare = plating_edge * bare_band;
		color = mix(color * mix(1.0, 0.8, worn), max(color * 1.7, vec3(0.55)), bare);
		metal = mix(metal, 0.85, bare);
		rough = clamp(mix(rough + 0.18 * worn, 0.3, bare), 0.05, 1.0);
	}
	if (seam_depth_m > 0.0 || bolt_height_m > 0.0) {
		// A height in metres: seams pressed in with a bevel as wide as the
		// line, bolts domed. It fades out with the pattern, so it never shimmers.
		float seam = 1.0 - smoothstep(line_half, line_half * 2.5, min(d.x, d.y));
		float dome = 0.0;
		if (rivet_size > 0.0) {
			float radius = rivet_size * pattern_scale_m * 0.5;
			vec2 inset = d - vec2(pattern_scale_m * 0.15);
			dome = 1.0 - smoothstep(0.0, radius, length(inset));
			dome = dome * dome * (1.0 - seam);
		}
		float height = (bolt_height_m * dome - seam_depth_m * seam) * detail;
		// Bump from the screen-space slope of the height (Mikkelsen 2010).
		vec3 dpdx = dFdx(VERTEX);
		vec3 dpdy = dFdy(VERTEX);
		vec3 r1 = cross(dpdy, NORMAL);
		vec3 r2 = cross(NORMAL, dpdx);
		float det = dot(dpdx, r1);
		vec2 rise = vec2(dFdx(height), dFdy(height));
		if (face_edge_axis != vec2(0.0)) {
			// The bare metal's own height has no line across it (#2660). The two
			// slopes are mixed, not the heights: where a line stops at the band's
			// rim the height would jump, and draw a speck.
			float seam_along = 1.0 - smoothstep(line_half, line_half * 2.5, along_distance);
			float bare_height = (bolt_height_m * dome - seam_depth_m * seam_along) * detail;
			rise = mix(rise, vec2(dFdx(bare_height), dFdy(bare_height)), bare_band);
		}
		vec3 slope = sign(det) * (rise.x * r1 + rise.y * r2);
		vec3 bent = abs(det) * NORMAL - slope;
		if (dot(bent, bent) > 1e-20) {
			NORMAL = normalize(bent);
		}
	}
	if (edge_width_m > 0.0) {
		vec2 from_edge = min(uv, 1.0 - uv) * size;
		float far_away = 1e3;
		float nearest = min(mix(far_away, from_edge.x, face_edge_axis.x), mix(far_away, from_edge.y, face_edge_axis.y));
		float edge = 1.0 - smoothstep(edge_width_m, edge_width_m + pixel_m, nearest);
		color = mix(color, edge_color, edge);
	}
	if (skin_use_normal) {
		// A tangent-space normal (Godot's, green up) leans the face towards
		// the image's right by x and towards its top by y.
		vec3 skin_right;
		vec3 skin_up;
		skin_object_axes(seat_normal, skin_right, skin_up);
		vec2 lean = texture(skin_normal, skin_uv).xy * 2.0 - 1.0;
		NORMAL = normalize(NORMAL + lean.x * normalize(cockpit_to_view * skin_right)
			+ lean.y * normalize(cockpit_to_view * skin_up));
	}
	ALBEDO = color;
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = 0.3;
	EMISSION = color * glow + lamp * LAMP_ENERGY;
	if (skin_use_emission) {
		EMISSION += texture(skin_emission, skin_uv).rgb;
	}
}
