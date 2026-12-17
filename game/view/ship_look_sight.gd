class_name ShipLookSight
extends RefCounted

## Whether a fitting slot's mount can be seen past the ship's own hull, and
## how far up its mark must stand on a stalk to be (#2531, CRF-4, CRF-5, CRW-2,
## DEV-7). The owner could reach only the guns on the Fitting Bay's side: the
## far ones sat behind the fuselage and the wing. Seen from one eye, a mark
## that the hull hides stands on a stalk, up or leaning, a step at a time
## longer, until the line from the eye to it passes no hull piece.
##
## The hull is a list of boxes, each a transform taking the unit cube
## (-1..1 on every axis, `RobotMeshes`' size) onto one drawn piece's bounds,
## all in ship space, and a list of balls, transforms taking the unit sphere
## onto a round piece (the canopy's glass). A box holds its whole piece and a
## ball is its piece, so a line clear of both is clear of the hull; a round
## piece's box would hide far more than the piece does. Pure geometry: no
## nodes, no state.

## Steps a lift is tried in, from none to the look's `lift_max_m`.
const LIFT_STEPS: int = 24
## The ways a stalk may stand, in ship space, tried in this order at each
## length: straight up, then leaning half over towards the nose, the tail
## and either side. A seated eye sees the far side past the nose or the tail
## long before it sees over the canopy, so a lean keeps the stalk short.
const LEANS: Array[Vector3] = [Vector3(0, 1, 0), Vector3(0, 1, -1), Vector3(0, 1, 1), Vector3(-1, 1, 0), Vector3(1, 1, 0)]


## Whether the segment from `from` to `to` passes through any of `boxes` or `balls`.
static func blocked(boxes: Array[Transform3D], balls: Array[Transform3D], from: Vector3, to: Vector3) -> bool:
	for box: Transform3D in boxes:
		if _crosses(box, from, to):
			return true
	for ball: Transform3D in balls:
		if _pierces(ball, from, to):
			return true
	return false


## Whether a mark of radius `radius` at `at` can be seen from `eye`: the line
## to the mark's near side passes no hull box. A mark inside a piece cannot.
static func seen(boxes: Array[Transform3D], balls: Array[Transform3D], eye: Vector3, at: Vector3, radius: float) -> bool:
	var to_eye: Vector3 = eye - at
	if to_eye.length() <= radius:
		return true
	return not blocked(boxes, balls, eye, at + to_eye.normalized() * radius)


## Where the mark of radius `radius` at `at` must stand, as an offset from
## `at`, to be seen from `eye`: zero when it is seen where it is; otherwise the
## shortest stalk, in `LIFT_STEPS` even steps up to `most`, along one of
## `LEANS` (straight up first) that clears it; straight up by `most` when none
## does.
static func lift(boxes: Array[Transform3D], balls: Array[Transform3D], eye: Vector3, at: Vector3, radius: float,
		most: float) -> Vector3:
	if most <= 0.0 or seen(boxes, balls, eye, at, radius):
		return Vector3.ZERO
	for step: int in range(1, LIFT_STEPS + 1):
		var length: float = most * float(step) / float(LIFT_STEPS)
		for lean: Vector3 in LEANS:
			var offset: Vector3 = lean.normalized() * length
			if seen(boxes, balls, eye, at + offset, radius):
				return offset
	return Vector3.UP * most


## The box of a mesh with bounds `bounds` drawn at `placed` (ship space).
static func box_of(bounds: AABB, placed: Transform3D) -> Transform3D:
	return placed * Transform3D(Basis.from_scale(bounds.size * 0.5), bounds.get_center())


## Slab test of the segment against the unit cube in `box`'s own space.
static func _crosses(box: Transform3D, from: Vector3, to: Vector3) -> bool:
	if absf(box.basis.determinant()) < 1e-9:
		return false
	var inverse: Transform3D = box.affine_inverse()
	var start: Vector3 = inverse * from
	var delta: Vector3 = inverse * to - start
	var enter: float = 0.0
	var leave: float = 1.0
	for axis: int in 3:
		if absf(delta[axis]) < 1e-9:
			if absf(start[axis]) > 1.0:
				return false
			continue
		var t1: float = (-1.0 - start[axis]) / delta[axis]
		var t2: float = (1.0 - start[axis]) / delta[axis]
		enter = maxf(enter, minf(t1, t2))
		leave = minf(leave, maxf(t1, t2))
		if enter > leave:
			return false
	return true


## Whether the segment meets the unit sphere in `ball`'s own space.
static func _pierces(ball: Transform3D, from: Vector3, to: Vector3) -> bool:
	if absf(ball.basis.determinant()) < 1e-9:
		return false
	var inverse: Transform3D = ball.affine_inverse()
	var start: Vector3 = inverse * from
	var delta: Vector3 = inverse * to - start
	var length_sq: float = delta.length_squared()
	var nearest: float = 0.0 if length_sq < 1e-12 else clampf(-start.dot(delta) / length_sq, 0.0, 1.0)
	return (start + delta * nearest).length_squared() < 1.0
