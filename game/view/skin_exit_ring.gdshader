// The exit sign's ring (`ExitMarker`), the rim the exit iris stands in,
// dressed from outside by a skin pack's `exit` target (`ExitSkin`, #1989;
// SKN-1, SKN-2, proposed SKN-6). `ExitSkin.ring_uv` holds the same rule in
// GDScript for the tests; change both together.
//
// Without a pack, as under `default`, the ring draws as the plain unshaded
// material before skins did: the escape cue's colour. With a pack the colour
// image is laid round the ring as the ship's hull lays it round its body:
// left to right round the ring, clockwise seen from inside the mine, from its
// top; top to bottom over the tube from its outer edge, across its face, to
// its inner edge, so at the ring's top the picture stands upright and
// unmirrored to a pilot in the mine. It meets itself at the ring's bottom (a
// whole number of repeats round) and at the back of the tube, in the wall.
//
// The picture only sets the ring's brightness, between `skin_floor` at black
// and full at white, never its hue: the ring is the escape cue's light
// (`escape_cue_look.json`) and stays drawn over the pack (SKN-2). The normal,
// roughness and emission images never reach it: an unshaded ring has no
// surface for them.
shader_type spatial;
// The plain material's own mode, so `default` draws exactly as before.
render_mode unshaded;

uniform vec3 exit_color : source_color = vec3(0.35, 1.0, 0.45);
uniform float ring_radius = 2.0;
uniform float tube_radius = 0.04;
uniform bool skin_use_albedo = false;
uniform bool skin_use_normal = false;
uniform bool skin_use_roughness = false;
uniform bool skin_use_emission = false;
uniform sampler2D skin_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D skin_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D skin_roughness : filter_linear_mipmap, repeat_enable;
uniform sampler2D skin_emission : source_color, filter_linear_mipmap, repeat_enable;
uniform float skin_tile = 0.5;
// How dark the pack's colour image may make the ring, black in the picture.
uniform float skin_floor = 0.75;

// The ring mesh lies round its +Y; the sign turns it a quarter about X, so
// in the mesh's space the mine side is -Y, the ring's top -Z and the
// viewer's right at the top -X (`ExitSkin.RING_FRONT`, `RING_TOP`,
// `RING_RIGHT`).
const vec3 RING_FRONT = vec3(0.0, -1.0, 0.0);
const vec3 RING_TOP = vec3(0.0, 0.0, -1.0);
const vec3 RING_RIGHT = vec3(-1.0, 0.0, 0.0);

// The point in the ring mesh's own space, in metres.
varying vec3 ring_metres;

// An angle's step brought within half a turn, so the jump where an angle
// wraps does not reach the texture's level of detail.
float unwrapped(float angle_step) {
	return angle_step - TAU * round(angle_step / TAU);
}

void vertex() {
	ring_metres = VERTEX;
}

void fragment() {
	float brightness = 1.0;
	if (skin_use_albedo) {
		vec3 p = ring_metres;
		float turn = atan(dot(p, RING_RIGHT), dot(p, RING_TOP));
		vec3 outward = RING_TOP * cos(turn) + RING_RIGHT * sin(turn);
		vec3 off = p - outward * ring_radius;
		float over = atan(dot(off, -outward), dot(off, RING_FRONT));
		float repeats = max(1.0, round(TAU * ring_radius / skin_tile));
		vec2 skin_uv = vec2(turn / TAU * repeats, over * tube_radius / skin_tile);
		vec2 scale = vec2(repeats / TAU, tube_radius / skin_tile);
		vec2 dx = vec2(unwrapped(dFdx(turn)), unwrapped(dFdx(over))) * scale;
		vec2 dy = vec2(unwrapped(dFdy(turn)), unwrapped(dFdy(over))) * scale;
		vec3 seen = textureGrad(skin_albedo, skin_uv, dx, dy).rgb;
		float luma = dot(seen, vec3(0.2126, 0.7152, 0.0722));
		brightness = mix(skin_floor, 1.0, clamp(luma, 0.0, 1.0));
	}
	ALBEDO = exit_color * brightness;
}
