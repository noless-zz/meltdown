class_name OpeningWay
extends RefCounted

## How far a ship's straight way through an opening runs along the crossing axis
## (#3099, RUN-4). The region two boxes share is only a slice of it: a rock just
## in front of or just behind that slice can leave room beside itself there and
## still stand where the ship has to come in or go out.
##
## The way reaches from the shared region past the lips' depth and the ship's
## radius, with a little to spare, but never nearer to the far wall of its box
## than the radius: the points `LipPassage.opening_points` lines a bot up on. It
## depends on the walls and the ship alone, never on the debris, so whether one
## rock counts at an opening never hangs on another (`OpeningGraph.openings_near`).
## Whole millimetres (ARC-1, ARC-2).

## Room left between the ship and the back of a lip at the way's ends, in mm.
const PAST_LIP_MM: int = 250


## The way's lowest and highest place along `depth`, in mm, for the opening of
## the boxes `first_min`..`first_max` and `second_min`..`second_max`. Just the
## shared region when neither box lies lower than the other on that axis (one
## holds the other's span): there is then no front or back.
static func span(first_min: Vector3i, first_max: Vector3i, second_min: Vector3i,
		second_max: Vector3i, depth: int, ship_radius_mm: int) -> Vector2i:
	var low: int = maxi(first_min[depth], second_min[depth])
	var high: int = mini(first_max[depth], second_max[depth])
	var first_lower: bool = first_min[depth] < second_min[depth] and first_max[depth] < second_max[depth]
	var second_lower: bool = second_min[depth] < first_min[depth] and second_max[depth] < first_max[depth]
	if not first_lower and not second_lower:
		return Vector2i(low, high)
	var past: int = roundi(LevelLips.DEPTH_M * RobotSpawn.SCALE) + ship_radius_mm + PAST_LIP_MM
	var near_wall: int = mini(first_min[depth], second_min[depth]) + ship_radius_mm
	var far_wall: int = maxi(first_max[depth], second_max[depth]) - ship_radius_mm
	return Vector2i(mini(low, maxi(low - past, near_wall)), maxi(high, mini(high + past, far_wall)))


## The room to spare a ship of `ship_radius_mm` is asked to have beside debris in
## an opening `first_mm` by `second_mm` wide: `OpeningClearance.LEAST_ROOM_MM`, or what
## the bare opening leaves it where that is less, so that an opening a ship only
## just fits is judged on an exact fit and not passed over as too narrow.
static func spare_mm(first_mm: int, second_mm: int, ship_radius_mm: int) -> int:
	return clampi(mini(first_mm, second_mm) / 2 - ship_radius_mm, 0, OpeningClearance.LEAST_ROOM_MM)
