class_name CockpitViewBlock
extends RefCounted

## How much of the forward view a cockpit's dash pieces cover (#1546, GFX-2,
## CMF-1, ARC-4). Most cockpits keep every piece outside the window. The
## minimal glass canopy of preset 4 has no frame around its window to hang
## anything on, so a file may let its dash pieces into the window by giving
## them a budget: the optional key `max_view_blocked`, the share of the
## forward cone they may cover. Without the key the budget is 0 and the old
## rule holds, so the other files mean what they meant before.
##
## The budget is a measure, not a parse check: sampling the cone casts about
## 43,000 rays (120 rings by 360 spokes), too much for a preset switch on the headset,
## so `test_cockpit_view_block.gd` measures every shipped file in CI.
## View only (ARC-3, CMF-6).

## The optional key of a cockpit file.
const KEY: String = "max_view_blocked"
## Allowed range of the key, inclusive. A fifth of the forward view would no
## longer be a minimal canopy.
const RANGE: Vector2 = Vector2(0.0, 0.2)
## Half-angle of the forward cone the budget is measured over, degrees: the
## 60 degree cone around straight ahead.
const CONE_HALF_DEG: float = 30.0
## Nothing may lie this close to straight ahead, degrees, whatever the budget.
const CLEAR_AHEAD_DEG: float = 20.0
## Sampling steps of the measure, degrees: from the cone's axis, and around it.
const STEP_FROM_AXIS_DEG: float = 0.25
const STEP_AROUND_DEG: float = 1.0
## Angle reported when no piece is seen in the cone, degrees.
const NOTHING_SEEN_DEG: float = 180.0


## The budget in `data`, a cockpit file's top-level object: 0 without the
## key, the number when it is valid, or a message naming the key.
static func parse(data: Dictionary) -> Variant:
	if not data.has(KEY):
		return 0.0
	var value: Variant = data[KEY]
	# A bool must not pass as 0 or 1.
	if typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_INT:
		return "key \"%s\" must be a number" % KEY
	if float(value) < RANGE.x or float(value) > RANGE.y:
		return "key \"%s\" is %s, must be within %s..%s" % [KEY, value, RANGE.x, RANGE.y]
	return float(value)


## What `pieces` cover of the forward cone: x is the share of its solid angle
## they block, 0..1; y the smallest angle from straight ahead at which any is
## seen, degrees (`NOTHING_SEEN_DEG` when none is). Each sample direction is
## weighted by the solid angle it stands for.
static func measure(pieces: Array[CockpitDashPiece]) -> Vector2:
	var near: Array[Transform3D] = []
	for piece: CockpitDashPiece in pieces:
		if _may_reach_cone(piece.placed()):
			near.append(piece.placed().affine_inverse())
	var total: float = 0.0
	var blocked: float = 0.0
	var nearest: float = NOTHING_SEEN_DEG
	var rings: int = ceili(CONE_HALF_DEG / STEP_FROM_AXIS_DEG)
	var spokes: int = ceili(360.0 / STEP_AROUND_DEG)
	for ring: int in rings:
		var from_axis: float = (ring + 0.5) * STEP_FROM_AXIS_DEG
		var weight: float = sin(deg_to_rad(from_axis))
		for spoke: int in spokes:
			var around: float = deg_to_rad((spoke + 0.5) * STEP_AROUND_DEG)
			total += weight
			var ray: Vector3 = _direction(from_axis, around)
			for inverse: Transform3D in near:
				if _hits_unit_box(inverse, ray):
					blocked += weight
					nearest = minf(nearest, from_axis)
					break
	return Vector2(blocked / total if total > 0.0 else 0.0, nearest)


## Unit vector `from_axis` degrees off straight ahead (-Z), turned `around`
## radians about it.
static func _direction(from_axis: float, around: float) -> Vector3:
	var off: float = deg_to_rad(from_axis)
	return Vector3(sin(off) * cos(around), sin(off) * sin(around), -cos(off))


## False when the unit box placed by `placed` lies wholly outside the cone:
## its nearest corner direction, less the box's own angular radius, is
## beyond the cone. A cheap cull before the ray tests.
static func _may_reach_cone(placed: Transform3D) -> bool:
	var centre: Vector3 = placed.origin.normalized()
	var radius: float = 0.0
	for corner: Vector3 in CockpitGeometry.corners(placed, true):
		radius = maxf(radius, centre.angle_to(corner.normalized()))
	return rad_to_deg(centre.angle_to(Vector3.FORWARD) - radius) <= CONE_HALF_DEG


## True when the ray from the eye along `ray` meets the unit box whose
## placement's inverse is `inverse` (the slab test in the box's own space).
static func _hits_unit_box(inverse: Transform3D, ray: Vector3) -> bool:
	var origin: Vector3 = inverse.origin
	var along: Vector3 = inverse.basis * ray
	var enter: float = 0.0
	var leave: float = INF
	for axis: int in 3:
		if absf(along[axis]) < 1e-9:
			if absf(origin[axis]) > 0.5:
				return false
			continue
		var a: float = (-0.5 - origin[axis]) / along[axis]
		var b: float = (0.5 - origin[axis]) / along[axis]
		enter = maxf(enter, minf(a, b))
		leave = minf(leave, maxf(a, b))
		if enter > leave:
			return false
	return true
