// The surface and detail uniforms of the mine walls (`level_wall.gdshader`),
// kept apart so the wall shader stays under the size limit (#2027). It is
// included where they were declared, so their order is unchanged.
// On top of the plating lies a physically based surface per theme (#1292, GFX-2,
// `LevelWallMaterial`): value noise in world space, projected on the three
// axis planes and blended by the normal (triplanar, so the boxes need no UVs),
// varies colour and roughness and dents the normal; a share of the plates is
// bare metal; plate edges are chamfered in the normal so seams read as cut
// edges. With every strength at 0 the walls draw exactly as before. Noise and
// bevels fade out where they get too small on screen, like the plating, so
// nothing shimmers far away.
// Wall centres (#1645, GFX-2): the middle of a large face was bare and black,
// so the shape of a corridor only read at its edge strips. Level strata on
// the side walls dent the normal and shade the colour, so whatever light there
// is shows form; thin veins on every face and a dim dot on some wall plates
// are self-lit, faintly, so a face reads as a surface before its edge does.
// All of it is worked out on the same two axes as the plating, costs no light
// and no screen pass, and is off at the neutral values.
// Calmer detail (#1715, CMF-1): the owner found the veins and dots close to
// motion sickness after minutes of fast flight, many small bright marks
// streaming past in the edge of view. Veins can be wider, dimmer, sparser and
// stretched along the walls (level, the way a tunnel runs), the wall itself
// can glow faintly so it reads without them, and `fine_detail`, set each
// frame by `WallDetailFade` from how fast the view moves, dims veins and dots
// in fast flight. View only: nothing here reaches the simulation (ARC-3).

// Surface per theme (`LevelWallMaterial`); these defaults are its NEUTRAL values.
uniform float noise_scale = 1.0;
uniform float albedo_noise = 0.0;
uniform float roughness_noise = 0.0;
uniform float metallic_value = 0.0;
uniform float metal_share = 0.0;
uniform float metal_roughness = 0.5;
uniform float normal_strength = 0.0;
uniform float bevel_strength = 0.0;
uniform float bevel_width = 0.05;
uniform float triplanar_sharpness = 4.0;
// Wall centres (#1645, `LevelWallMaterial`); these defaults are its NEUTRAL values.
uniform float strata_strength = 0.0;
uniform float strata_spacing = 0.6;
uniform float vein_glow = 0.0;
uniform float vein_scale = 3.0;
uniform float dot_glow = 0.0;
uniform float dot_share = 0.0;
uniform float detail_red = 1.0;
uniform float detail_green = 1.0;
uniform float detail_blue = 1.0;
// Calmer detail (#1715, `LevelWallMaterial`); these defaults are its NEUTRAL values.
uniform float vein_width = 0.03;
uniform float vein_stretch = 1.0;
uniform float vein_share = 0.5;
uniform float surface_glow = 0.0;
// The speed fade's values: `WallDetailFade` reads them here, so a skin pack
// carries them with the rest; the shader itself only sees `fine_detail`.
uniform float fine_fade_start = 10.0;
uniform float fine_fade_span = 10.0;
uniform float fine_fade_floor = 1.0;
uniform float fine_fade_smooth = 0.5;
// How much of the veins and dots shows now, 1 at rest (`WallDetailFade`).
uniform float fine_detail = 1.0;
// Rock soften (#2274, CMF-1, GFX-6, `WallDetailFade.rock_detail`): a dev test,
// 0 unless its switch is on. Lowers rock grain, dents, strata and veins in
// fast flight, more at the edges of each eye's view; metal plates keep theirs.
// It weakens detail in the material and reads nothing from the screen.
uniform float rock_soften = 0.0;
const float ROCK_CENTRE = 0.8;  // `WallDetailFade.ROCK_CENTRE` (#2517).
const float ROCK_EDGE_FROM = 0.3;
const float ROCK_EDGE_TO = 0.9;

// The share of rock detail kept at `screen_uv` (0..1 across this eye's view).
float rock_keep(vec2 screen_uv, bool metal) {
	if (metal || rock_soften <= 0.0) {
		return 1.0;
	}
	float edge = smoothstep(ROCK_EDGE_FROM, ROCK_EDGE_TO, length(screen_uv * 2.0 - 1.0));
	return 1.0 - clamp(rock_soften, 0.0, 1.0) * mix(ROCK_CENTRE, 1.0, edge);
}
