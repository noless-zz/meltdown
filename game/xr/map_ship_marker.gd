class_name MapShipMarker
extends RefCounted

## The ship marker on the held map (#679, #2648, MAP-1, GFX-2, NAM-3): the ship
## the pilot flies rather than a ball, so he can read heading and roll from the
## map alone.
##
## The outline is "the skiff" of `docs/art-direction.md`, in its plainest form:
## wider than long, a blunt nose, a straight wing aft with a gun pod at each tip,
## a low bubble forward and a small fin on the rear of each pod. The glow is one
## flat colour, so only the outline reads: from above the nose and the gaps
## between it and the pods' front ends give the heading; from the front or the
## side the bubble and the fins stand on the top side only, which gives the roll.
## Built from a handful of triangles here rather than from `view/ship_look.json`'s
## pieces, whose 600 or so triangles and several materials would be lost on
## something a few millimetres across (PRF-2); the unit tests hold it to that
## file's `silhouette` limits, so the two cannot drift apart.
##
## Ship space is Godot's: forward is -Z, up is +Y, right is +X. The marker node
## takes the ship's orientation as its basis, so these axes follow the ship.

## Unit vector along which the nose points, in the marker's own space.
const NOSE: Vector3 = Vector3(0.0, 0.0, -1.0)
## Unit vector out of the top side (towards the bubble), in the marker's own space.
const TOP: Vector3 = Vector3(0.0, 1.0, 0.0)
## Nose-to-tail length as a multiple of the look's `marker_radius_m`. Unchanged
## from the first marker: its corners lie as far out as that one's did.
const LENGTH_PER_RADIUS: float = 3.0

## Everything below is in lengths: nose to tail = 1 along Z, centred on the
## origin, with the wing plane at Y = 0. Points are given for the right side and
## mirrored (`_side`).
const _NOSE_EDGE: Vector3 = Vector3(0.06, 0.0, -0.5)
const _SHOULDER: Vector3 = Vector3(0.2, 0.0, -0.15)
const _TAIL: Vector3 = Vector3(0.2, 0.0, 0.5)
## A shallow keel along the centre line, so the body has depth seen edge on.
const _KEEL_FRONT: Vector3 = Vector3(0.0, -0.07, -0.15)
const _KEEL_BACK: Vector3 = Vector3(0.0, -0.07, 0.5)

const _BUBBLE_FRONT: Vector3 = Vector3(0.0, 0.0, -0.36)
const _BUBBLE_SIDE: Vector3 = Vector3(0.14, 0.0, -0.12)
const _BUBBLE_BACK: Vector3 = Vector3(0.0, 0.0, 0.14)
const _BUBBLE_TOP_FRONT: Vector3 = Vector3(0.0, 0.22, -0.18)
const _BUBBLE_TOP_BACK: Vector3 = Vector3(0.0, 0.22, -0.06)

## The wing's front and back edges and the low line between them (Y, Z), from
## inside the body, whose edge is too thin to meet it, to the pod's centre.
const _WING_ROOT_X: float = 0.08
const _WING_FRONT_Z: float = 0.06
const _WING_BACK_Z: float = 0.34
const _WING_LOW: Vector2 = Vector2(-0.04, 0.2)

const _POD_X: float = 0.51
const _POD_RADIUS: float = 0.07
const _POD_FRONT_Z: float = -0.26
const _POD_BACK_Z: float = 0.36
## The fin on the pod: its front on the pod's top line, its back as wide as
## `_FIN_HALF_WIDTH` each way so it still shows from straight ahead.
const _FIN_FRONT_Z: float = 0.14
const _FIN_TOP_Y: float = 0.18
const _FIN_HALF_WIDTH: float = 0.025


## The marker's triangles, three points each, `length_m` from nose to tail. Both
## faces render (see `mesh`), so the winding does not matter.
static func points(length_m: float) -> PackedVector3Array:
	var shape: PackedVector3Array = _body()
	for side: float in [-1.0, 1.0]:
		shape.append_array(_wing(side))
		shape.append_array(_pod(side))
		shape.append_array(_fin(side))
	var out: PackedVector3Array = PackedVector3Array()
	for point: Vector3 in shape:
		out.append(point * length_m)
	return out


## Nose-to-tail length for a look's `marker_radius_m`.
static func length_for(radius_m: float) -> float:
	return radius_m * LENGTH_PER_RADIUS


## The marker as one glowing mesh in `color`, sized from the look's `radius_m`.
static func mesh(color: Color, radius_m: float, energy: float) -> ArrayMesh:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points(length_for(radius_m))
	var result: ArrayMesh = ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var material: StandardMaterial3D = MapShapes.glow(color, energy)
	# The triangles are not wound one way: every face must show from either side,
	# or parts of the marker vanish when it rolls.
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	result.surface_set_material(0, material)
	return result


## `point` on the right side (`side` 1) or mirrored to the left (-1).
static func _side(point: Vector3, side: float) -> Vector3:
	return Vector3(point.x * side, point.y, point.z)


## The flat-topped body with its blunt nose, the keel under it and the bubble
## forward on it: 18 triangles.
static func _body() -> PackedVector3Array:
	var nose_l: Vector3 = _side(_NOSE_EDGE, -1.0)
	var shoulder_l: Vector3 = _side(_SHOULDER, -1.0)
	var tail_l: Vector3 = _side(_TAIL, -1.0)
	var out: PackedVector3Array = PackedVector3Array([
		# The top, then the keel's two ends.
		nose_l, _NOSE_EDGE, _SHOULDER, nose_l, _SHOULDER, shoulder_l,
		shoulder_l, _SHOULDER, _TAIL, shoulder_l, _TAIL, tail_l,
		nose_l, _NOSE_EDGE, _KEEL_FRONT, tail_l, _TAIL, _KEEL_BACK,
	])
	for side: float in [-1.0, 1.0]:
		var shoulder: Vector3 = _side(_SHOULDER, side)
		var bubble: Vector3 = _side(_BUBBLE_SIDE, side)
		out.append_array(PackedVector3Array([
			_side(_NOSE_EDGE, side), shoulder, _KEEL_FRONT,
			shoulder, _side(_TAIL, side), _KEEL_BACK, shoulder, _KEEL_BACK, _KEEL_FRONT,
			_BUBBLE_FRONT, bubble, _BUBBLE_TOP_FRONT,
			bubble, _BUBBLE_TOP_BACK, _BUBBLE_TOP_FRONT, bubble, _BUBBLE_BACK, _BUBBLE_TOP_BACK,
		]))
	return out


## One half of the wing, a thin three-sided bar: 6 triangles.
static func _wing(side: float) -> PackedVector3Array:
	var section: Array[Vector2] = [Vector2(0.0, _WING_FRONT_Z), Vector2(0.0, _WING_BACK_Z), _WING_LOW]
	var out: PackedVector3Array = PackedVector3Array()
	for i: int in section.size():
		var a: Vector2 = section[i]
		var b: Vector2 = section[(i + 1) % section.size()]
		out.append_array(_quad(Vector3(_WING_ROOT_X * side, a.x, a.y), Vector3(_POD_X * side, a.x, a.y),
			Vector3(_POD_X * side, b.x, b.y), Vector3(_WING_ROOT_X * side, b.x, b.y)))
	return out


## One gun pod, a four-sided bar standing on its edge, closed at both ends: 12
## triangles.
static func _pod(side: float) -> PackedVector3Array:
	var ring: Array[Vector3] = [Vector3(0.0, _POD_RADIUS, 0.0), Vector3(_POD_RADIUS, 0.0, 0.0),
		Vector3(0.0, -_POD_RADIUS, 0.0), Vector3(-_POD_RADIUS, 0.0, 0.0)]
	var front: Vector3 = Vector3(_POD_X * side, 0.0, _POD_FRONT_Z)
	var back: Vector3 = Vector3(_POD_X * side, 0.0, _POD_BACK_Z)
	var out: PackedVector3Array = PackedVector3Array()
	for i: int in ring.size():
		var a: Vector3 = ring[i]
		var b: Vector3 = ring[(i + 1) % ring.size()]
		out.append_array(_quad(front + a, back + a, back + b, front + b))
	for end: Vector3 in [front, back]:
		out.append_array(_quad(end + ring[0], end + ring[1], end + ring[2], end + ring[3]))
	return out


## The small upright fin on the rear of one pod: 3 triangles.
static func _fin(side: float) -> PackedVector3Array:
	var x: float = _POD_X * side
	var front: Vector3 = Vector3(x, _POD_RADIUS, _FIN_FRONT_Z)
	var left: Vector3 = Vector3(x - _FIN_HALF_WIDTH, _POD_RADIUS - _FIN_HALF_WIDTH, _POD_BACK_Z)
	var right: Vector3 = Vector3(x + _FIN_HALF_WIDTH, _POD_RADIUS - _FIN_HALF_WIDTH, _POD_BACK_Z)
	var top: Vector3 = Vector3(x, _FIN_TOP_Y, _POD_BACK_Z)
	return PackedVector3Array([front, left, top, front, right, top, left, right, top])


static func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> PackedVector3Array:
	return PackedVector3Array([a, b, c, a, c, d])
