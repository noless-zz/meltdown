shader_type spatial;

// One rescued miner per instance in the home base's tavern (#1769). Built by
// `HubTavernFigureMesh`: UV.x is the vertex's paint (7 = the miner's role
// colour, from INSTANCE_CUSTOM.rgb; 8 = that colour at `role_dark_share`, the
// uniform's trousers; 9 = the colour of the miner's rank) and UV.y its part (0 upper body, 1 thigh, 2 shin,
// 3 stool). UV2.x is the number of the role badge the vertex belongs to, 0 off
// the badges (#2539), and UV2.y the lowest rank that shows the vertex, 0 for
// all (#2593). INSTANCE_CUSTOM.a is the seat height in metres plus
// `badge_stride` times the miner's marks: its badge number plus `rank_stride`
// times its rank, plus `moment_stride` times its own moment, less the stride of
// one who walks (`HubTavernBadges.pack`). A badge piece not the miner's own
// folds to nothing, and so do a bar above its rank and the stool when the seat
// is 0, the miner standing. Seated, the upper body drops
// onto the seat, the thighs swing forward about the hip and the shins reach
// from the knees to the floor. One mesh and one material for the whole crowd,
// so it costs one draw call (PRF-4).
//
// The figures move here alone (#2790, `HubTavernMotionSpec`). A walker's feet
// follow `HubTavernGait`'s formulas and his legs lean between hip, knee and
// foot with their ends kept level, so no joint opens and no sole dips into the
// floor; his arms swing against his legs. Everyone else shifts his weight over
// his feet, or over his seat, and now and then turns his head, by `clock` and
// a moment of his own. A material not told these numbers draws still figures.
//
// A skin pack's `miners` target dresses the suit (#1990, SKN-1): the pieces
// whose paint's bit is set in `suit_paints`. The picture is laid by the object
// rule (`skin_object_uv`, `SkinObjectUV`) in the figure's own space, standing:
// in mesh units (metres before the figure's small height jitter), its feet at
// the origin, facing -Z. So on its front, back and sides the picture's top is
// the figure's head and it reads unmirrored from outside, and a seated thigh
// carries the picture it had standing, as a part's rest transform does. On a
// role-coloured piece only the colour image's brightness reaches the suit,
// from `suit_floor` at black to full, so each role keeps its colour (CRW-1);
// on the other suit pieces the colour image stands in for the paint. Skin,
// helmet, boots and stool never take the pack. With no `skin_use_` flag set,
// as under `default`, the figure draws as before.

uniform vec3 paints[8];
// By rank, from 1; `HubTavernRanks.MAX_RANKS` and one.
uniform vec3 rank_paints[7];
uniform float hip_m = 0.9;
uniform float thigh_m = 0.45;
uniform float sit_lift_m = 0.08;
uniform float role_dark_share = 1.0;
uniform float badge_stride = 2.0;
uniform float rank_stride = 8.0;
uniform float moment_stride = 64.0;
uniform float stride_m = 0.0;
uniform float stride_down = 0.6;
uniform float foot_lift_m = 0.0;
uniform float step_dip_m = 0.0;
uniform float arm_swing = 0.0;
uniform float arm_from_m = 1.0;
uniform float shoulder_m = 1.4;
uniform float sway_m = 0.0;
uniform float sway_cycles = 1.0;
uniform float look_turn = 0.0;
uniform float look_cycles = 1.0;
uniform float neck_m = 1.5;
// 0 to 1 over `HubTavernMotionSpec.LOOP_S`.
uniform float clock = 0.0;
uniform int suit_paints = 0;
uniform float suit_floor = 0.5;
uniform bool skin_use_albedo = false;
uniform bool skin_use_normal = false;
uniform bool skin_use_roughness = false;
uniform bool skin_use_emission = false;
uniform sampler2D skin_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D skin_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D skin_roughness : filter_linear_mipmap, repeat_enable;
uniform sampler2D skin_emission : source_color, filter_linear_mipmap, repeat_enable;
uniform float skin_tile = 1.0;

#include "res://view/skin_object_uv.gdshaderinc"

varying vec3 tint;
// 1 on a suit piece, 2 on a role-coloured suit piece, 0 elsewhere.
varying float suit;
// The point and its outward normal in the standing figure's frame.
varying vec3 object_metres;
varying vec3 object_normal;
// The standing figure's axes in view space as this vertex is drawn, so the
// normal map leans along the picture's own axes on a swung thigh too.
varying vec3 view_x;
varying vec3 view_y;
varying vec3 view_z;

// The gait. `test_hub_tavern_gait_shader.gd` reads these four functions out of this
// file and holds them against `HubTavernGait`'s, so each keeps to one plain
// statement a line and to the operations the test knows (#2836).
// `HubTavernGait.leg`.
float gait_leg(float phase, float side) {
	return fract(phase + (side < 0.0 ? 0.0 : 0.5));
}

// `HubTavernGait.dip`.
float gait_dip(float phase, float pace) {
	float apart = sin(TAU * phase);
	return step_dip_m * apart * apart * pace;
}

// `HubTavernGait.foot`: (metres ahead of the hip, metres above the floor).
vec2 gait_foot(float leg, float pace) {
	float down = stride_down * 0.5;
	if (min(leg, 1.0 - leg) < down) {
		return vec2((leg < 0.5 ? -leg : 1.0 - leg) * stride_m * pace, 0.0);
	}
	float swung = (leg - down) / (1.0 - 2.0 * down);
	return vec2(mix(-down, down, smoothstep(0.0, 1.0, swung)) * stride_m, sin(PI * swung) * foot_lift_m) * pace;
}

// `HubTavernGait.knee`.
vec2 gait_knee(vec2 hip, vec2 foot, float thigh, float shin) {
	float reach = distance(hip, foot);
	vec2 along = (foot - hip) / reach;
	if (reach >= thigh + shin) {
		return hip + along * reach * thigh / (thigh + shin);
	}
	float down_it = (thigh * thigh - shin * shin + reach * reach) / (2.0 * reach);
	return hip + along * down_it + vec2(-along.y, along.x) * sqrt(max(thigh * thigh - down_it * down_it, 0.0));
}

void vertex() {
	int paint = int(round(UV.x));
	float part = UV.y;
	float own_marks = floor(INSTANCE_CUSTOM.a / badge_stride + 0.25);
	float seat = INSTANCE_CUSTOM.a - badge_stride * own_marks;
	float own_moment = floor((own_marks + 0.5) / moment_stride);
	float own_rank = floor((own_marks - moment_stride * own_moment + 0.5) / rank_stride);
	float own_badge = own_marks - moment_stride * own_moment - rank_stride * own_rank;
	// `HubTavernGait.code`, as `HubTavernBadges.gait_of` reads it.
	float gait = max(0.0, floor(0.5 - seat * 4096.0));
	float phase = floor(gait / 8.0) / 256.0;
	float pace = mod(gait, 8.0) / 7.0;
	if (paint == 9) {
		tint = rank_paints[int(own_rank)];
	} else if (paint == 8) {
		tint = INSTANCE_CUSTOM.rgb * role_dark_share;
	} else if (paint == 7) {
		tint = INSTANCE_CUSTOM.rgb;
	} else {
		tint = paints[paint];
	}
	suit = ((suit_paints >> paint) & 1) == 1 ? (paint >= 7 ? 2.0 : 1.0) : 0.0;
	object_metres = VERTEX;
	object_normal = NORMAL;
	// Where the standing axes go as drawn: a seated thigh is turned a quarter
	// about x, (x, y, z) to (x, -z, y).
	mat3 bend = mat3(1.0);
	if (seat <= 0.0) {
		if (part > 2.5) {
			VERTEX = vec3(0.0);
		} else if (pace > 0.0) {
			float leg = gait_leg(phase, VERTEX.x);
			float hip_line = hip_m - gait_dip(phase, pace);
			if (part < 0.5) {
				if (abs(VERTEX.x) > arm_from_m) {
					float swing = arm_swing * sin(TAU * leg) * pace;
					float c = cos(swing);
					float s = sin(swing);
					bend = mat3(vec3(1.0, 0.0, 0.0), vec3(0.0, c, s), vec3(0.0, -s, c));
					VERTEX = bend * (VERTEX - vec3(0.0, shoulder_m, 0.0)) + vec3(0.0, shoulder_m, 0.0);
					NORMAL = bend * NORMAL;
				}
				VERTEX.y -= hip_m - hip_line;
			} else {
				float shin_m = hip_m - thigh_m;
				vec2 hip = vec2(0.0, hip_line);
				vec2 foot = gait_foot(leg, pace);
				vec2 knee = gait_knee(hip, foot, thigh_m, shin_m);
				bool is_thigh = part < 1.5;
				vec2 low = is_thigh ? knee : foot;
				vec2 rise = ((is_thigh ? hip : knee) - low) / (is_thigh ? thigh_m : shin_m);
				vec2 at = low + rise * (VERTEX.y - (is_thigh ? shin_m : 0.0));
				VERTEX.y = at.y;
				VERTEX.z -= at.x;
				NORMAL = normalize(vec3(NORMAL.x, (NORMAL.y + rise.x * NORMAL.z) / max(rise.y, 0.2), NORMAL.z));
				bend = mat3(vec3(1.0, 0.0, 0.0), vec3(0.0, rise.y, -rise.x), vec3(0.0, 0.0, 1.0));
			}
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
			bend = mat3(vec3(1.0, 0.0, 0.0), vec3(0.0, 0.0, 1.0), vec3(0.0, -1.0, 0.0));
		} else if (part < 2.5) {
			VERTEX.y *= hip_line / (hip_m - thigh_m);
			VERTEX.z -= thigh_m;
		} else {
			VERTEX.y *= seat;
		}
	}
	float still = 1.0 - pace;
	if (part < 0.5 && look_turn > 0.0 && object_metres.y > neck_m) {
		// One look in each cycle, to a side and as far as that cycle has it.
		float looks = clock * look_cycles + fract(own_marks * 0.754878);
		float now = fract(looks);
		float which = fract(sin(mod(floor(looks), look_cycles) * 12.9898 + own_marks) * 437.585);
		float turn = look_turn * (2.0 * which - 1.0) * smoothstep(0.0, 0.06, now) * (1.0 - smoothstep(0.24, 0.32, now)) * still;
		float c = cos(turn);
		float s = sin(turn);
		mat3 look = mat3(vec3(c, 0.0, -s), vec3(0.0, 1.0, 0.0), vec3(s, 0.0, c));
		VERTEX = look * VERTEX;
		NORMAL = look * NORMAL;
		bend = look * bend;
	}
	if (sway_m > 0.0) {
		float lean = sin(TAU * (clock * sway_cycles + fract(own_marks * 0.618034)));
		// Slower at the ends than a plain wave: he rests on one leg, then on the other.
		lean = sway_m * lean * (1.5 - 0.5 * lean * lean) * still;
		if (seat <= 0.0) {
			VERTEX.x += lean * min(VERTEX.y / hip_m, 1.0);
		} else if (part < 0.5) {
			VERTEX.x += lean * max(object_metres.y - hip_m, 0.0) / hip_m;
		}
	}
	float badge = round(UV2.x);
	if ((badge > 0.5 && abs(badge - own_badge) > 0.5) || UV2.y > own_rank + 0.5) {
		VERTEX = vec3(0.0);
	}
	view_x = (MODELVIEW_MATRIX * vec4(bend * vec3(1.0, 0.0, 0.0), 0.0)).xyz;
	view_y = (MODELVIEW_MATRIX * vec4(bend * vec3(0.0, 1.0, 0.0), 0.0)).xyz;
	view_z = (MODELVIEW_MATRIX * vec4(bend * vec3(0.0, 0.0, 1.0), 0.0)).xyz;
}

void fragment() {
	ALBEDO = tint;
	ROUGHNESS = 0.8;
	METALLIC = 0.0;
	if (suit > 0.5) {
		vec3 outward = normalize(object_normal);
		vec2 skin_uv = skin_object_uv(object_metres, outward) / skin_tile;
		if (skin_use_albedo) {
			vec3 picture = texture(skin_albedo, skin_uv).rgb;
			float light = dot(picture, vec3(0.2126, 0.7152, 0.0722));
			ALBEDO = suit > 1.5 ? tint * mix(suit_floor, 1.0, light) : picture;
		}
		if (skin_use_roughness) {
			ROUGHNESS = texture(skin_roughness, skin_uv).g;
		}
		if (skin_use_emission) {
			EMISSION = texture(skin_emission, skin_uv).rgb;
		}
		if (skin_use_normal) {
			// A tangent-space normal (Godot's, green up) leans the face towards
			// the picture's right by x and towards its top by y.
			vec3 skin_right;
			vec3 skin_up;
			skin_object_axes(outward, skin_right, skin_up);
			vec3 right_view = normalize(skin_right.x * view_x + skin_right.y * view_y + skin_right.z * view_z);
			vec3 up_view = normalize(skin_up.x * view_x + skin_up.y * view_y + skin_up.z * view_z);
			vec2 lean = texture(skin_normal, skin_uv).xy * 2.0 - 1.0;
			NORMAL = normalize(NORMAL + lean.x * right_view + lean.y * up_view);
		}
	}
}
