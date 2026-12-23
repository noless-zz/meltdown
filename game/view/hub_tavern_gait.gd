class_name HubTavernGait
extends RefCounted

## How a walking miner's legs go, and the moment of his stride as the figure
## shader is told it (#2790, part of #2521; CRW-2, PRF-1, ARC-4).
##
## The phase is counted in strides (two steps) of the ground he has covered, so
## whatever his speed a foot on the floor goes back under him exactly as fast as
## he goes on over it, and stays where it was put down. At phase 0 the left foot
## (-x) is on the floor right under him and the right one passes it in the air, so
## that is where he starts and where he ends. `leg`, `foot`, `dip` and `knee` are the
## same formulas as `hub_tavern_figure.gdshader`'s, kept here for the tests;
## `test_hub_tavern_gait_shader.gd` fails when the two differ (#2836).
##
## `code` puts phase and pace (0 stands, 1 strides in full) in one number below
## `CODES`, 0 for standing; `HubTavernBadges.pack` carries it below a seat
## height of 0, as nobody walks sitting down. Presentation only (ARC-3).

const PHASES: int = 256
const PACES: int = 8
const CODES: int = PHASES * PACES


static func code(phase: float, pace: float) -> int:
	var level: int = roundi(clampf(pace, 0.0, 1.0) * float(PACES - 1))
	if level == 0:
		return 0
	return posmod(roundi(phase * float(PHASES)), PHASES) * PACES + level


static func phase_of(from_code: int) -> float:
	@warning_ignore("integer_division")
	return float(from_code / PACES) / float(PHASES)


static func pace_of(from_code: int) -> float:
	return float(from_code % PACES) / float(PACES - 1)


## How far round its own stride the foot at `side` (-1 left, 1 right) is: 0 when
## it is on the floor under him.
static func leg(phase: float, side: int) -> float:
	return fposmod(phase + (0.0 if side < 0 else 0.5), 1.0)


static func is_down(leg_phase: float, motion: HubTavernMotionSpec) -> bool:
	return minf(leg_phase, 1.0 - leg_phase) < motion.stride_down * 0.5


## Where that foot is: (metres ahead of the hip, metres above the floor).
static func foot(leg_phase: float, pace: float, motion: HubTavernMotionSpec) -> Vector2:
	var down: float = motion.stride_down * 0.5
	if is_down(leg_phase, motion):
		return Vector2((-leg_phase if leg_phase < 0.5 else 1.0 - leg_phase) * motion.stride * pace, 0.0)
	var swung: float = (leg_phase - down) / (1.0 - 2.0 * down)
	return Vector2(lerpf(-down, down, smoothstep(0.0, 1.0, swung)) * motion.stride, sin(PI * swung) * motion.foot_lift) * pace


## How far the body is lowered: most with both feet on the floor.
static func dip(phase: float, pace: float, motion: HubTavernMotionSpec) -> float:
	var apart: float = sin(TAU * phase)
	return motion.step_dip * apart * apart * pace


## The knee between a hip at `hip_at` and a foot at `foot_at`, bent forward; on
## the straight line when the leg is stretched.
static func knee(hip_at: Vector2, foot_at: Vector2, thigh: float, shin: float) -> Vector2:
	var reach: float = hip_at.distance_to(foot_at)
	var along: Vector2 = (foot_at - hip_at) / reach
	if reach >= thigh + shin:
		return hip_at + along * reach * thigh / (thigh + shin)
	var down_it: float = (thigh * thigh - shin * shin + reach * reach) / (2.0 * reach)
	return hip_at + along * down_it + Vector2(-along.y, along.x) * sqrt(maxf(thigh * thigh - down_it * down_it, 0.0))
