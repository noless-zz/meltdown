class_name RoomPropShapes
extends RefCounted

## The triangles of each `RoomProps` shape, kept apart from the mesh building
## so each file stays small. Every shape is a few large flat faces (#1715: big
## readable pieces, not many small bright marks), original and plain (NAM-3).
## A shape is a list of convex parts; each part is a list of corners, three a
## triangle, wound so Godot draws the side facing out of the part.

## Sides of a pipe or tank: enough to read round, few enough to stay cheap.
const CYLINDER_SIDES: int = 10
## A beam's flanges, as a share of its height, and its web, as a share of its width.
const FLANGE_SHARE: float = 0.2
const WEB_SHARE: float = 0.25
## How far a rock's corners sink below its round hull, at most.
const ROCK_DENT: float = 0.3


## The parts of `shape` filling the space from `low` to `high`, long along
## axis `axis` (0, 1 or 2). `salt` varies a rock's dents from prop to prop;
## the same salt always gives the same rock.
static func parts(shape: String, low: Vector3, high: Vector3, axis: int, salt: int) -> Array[PackedVector3Array]:
	match shape:
		"beam":
			return _beam(low, high, axis)
		"cylinder":
			return [_cylinder(low, high, axis)]
		"rock":
			return [_rock(low, high, salt)]
	return [_box(low, high)]


## An I-beam: two flanges across the axis after `axis`, joined by a web.
static func _beam(low: Vector3, high: Vector3, axis: int) -> Array[PackedVector3Array]:
	# A beam along y stands as a column: its flanges face along x.
	var tall: int = 1 if axis != 1 else 0
	var wide: int = 3 - axis - tall
	var height: float = high[tall] - low[tall]
	var flange: float = height * FLANGE_SHARE
	var bottom_high: Vector3 = high
	bottom_high[tall] = low[tall] + flange
	var top_low: Vector3 = low
	top_low[tall] = high[tall] - flange
	var web_low: Vector3 = low
	var web_high: Vector3 = high
	var middle: float = (low[wide] + high[wide]) * 0.5
	var web: float = (high[wide] - low[wide]) * WEB_SHARE * 0.5
	web_low[wide] = middle - web
	web_high[wide] = middle + web
	web_low[tall] = low[tall] + flange
	web_high[tall] = high[tall] - flange
	return [_box(low, bottom_high), _box(top_low, high), _box(web_low, web_high)]


static func _box(low: Vector3, high: Vector3) -> PackedVector3Array:
	var corners: Array[Vector3] = []
	for index: int in 8:
		corners.append(Vector3(high.x if index & 1 else low.x, high.y if index & 2 else low.y,
				high.z if index & 4 else low.z))
	var faces: Array[Array] = [[0, 2, 6, 4], [1, 5, 7, 3], [0, 4, 5, 1], [2, 3, 7, 6], [0, 1, 3, 2],
			[4, 6, 7, 5]]
	var triangles: PackedVector3Array = PackedVector3Array()
	for face: Array in faces:
		triangles.append_array([corners[face[0]], corners[face[1]], corners[face[2]]])
		triangles.append_array([corners[face[0]], corners[face[2]], corners[face[3]]])
	return outward(triangles, (low + high) * 0.5)


static func _cylinder(low: Vector3, high: Vector3, axis: int) -> PackedVector3Array:
	var u: int = (axis + 1) % 3
	var v: int = (axis + 2) % 3
	var centre: Vector3 = (low + high) * 0.5
	var ring: Array[Vector3] = []
	for side: int in CYLINDER_SIDES:
		var angle: float = TAU * float(side) / float(CYLINDER_SIDES)
		var point: Vector3 = centre
		point[u] += cos(angle) * (high[u] - low[u]) * 0.5
		point[v] += sin(angle) * (high[v] - low[v]) * 0.5
		ring.append(point)
	var triangles: PackedVector3Array = PackedVector3Array()
	for side: int in CYLINDER_SIDES:
		var a: Vector3 = ring[side]
		var b: Vector3 = ring[(side + 1) % CYLINDER_SIDES]
		var a_low: Vector3 = a
		var b_low: Vector3 = b
		var a_high: Vector3 = a
		var b_high: Vector3 = b
		a_low[axis] = low[axis]
		b_low[axis] = low[axis]
		a_high[axis] = high[axis]
		b_high[axis] = high[axis]
		triangles.append_array([a_low, b_low, b_high, a_low, b_high, a_high])
		var cap_low: Vector3 = centre
		cap_low[axis] = low[axis]
		var cap_high: Vector3 = centre
		cap_high[axis] = high[axis]
		triangles.append_array([cap_low, a_low, b_low, cap_high, b_high, a_high])
	return outward(triangles, centre)


## An outcrop: an octahedron cut once more into 32 faces, each corner sunk a
## little below the round hull by a hash of `salt`. Its six tips are never
## sunk, so a rock at a wall or floor still meets it.
static func _rock(low: Vector3, high: Vector3, salt: int) -> PackedVector3Array:
	var centre: Vector3 = (low + high) * 0.5
	var half: Vector3 = (high - low) * 0.5
	var tips: Array[Vector3] = [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.BACK,
			Vector3.FORWARD]
	var faces: Array[Array] = []
	for x: int in [0, 1]:
		for y: int in [2, 3]:
			for z: int in [4, 5]:
				faces.append([tips[x], tips[y], tips[z]])
	var triangles: PackedVector3Array = PackedVector3Array()
	for face: Array in faces:
		var a: Vector3 = face[0]
		var b: Vector3 = face[1]
		var c: Vector3 = face[2]
		var ab: Vector3 = (a + b).normalized()
		var bc: Vector3 = (b + c).normalized()
		var ca: Vector3 = (c + a).normalized()
		for corner: Array in [[a, ab, ca], [ab, b, bc], [ca, bc, c], [ab, bc, ca]]:
			for point: Vector3 in corner:
				triangles.append(_rock_point(point, centre, half, salt))
	return outward(triangles, centre)


static func _rock_point(direction: Vector3, centre: Vector3, half: Vector3, salt: int) -> Vector3:
	var key: int = hash([salt, snappedf(direction.x, 0.001), snappedf(direction.y, 0.001),
			snappedf(direction.z, 0.001)])
	var dent: float = 1.0 - ROCK_DENT * float(absi(key) % 1000) / 1000.0
	if maxf(absf(direction.x), maxf(absf(direction.y), absf(direction.z))) > 0.99:
		dent = 1.0
	return centre + direction * half * dent


## `triangles` with each one's corners ordered so the side facing away from
## `centre` is the one drawn: Godot draws the side from which corners run clockwise.
static func outward(triangles: PackedVector3Array, centre: Vector3) -> PackedVector3Array:
	var result: PackedVector3Array = PackedVector3Array()
	for start: int in range(0, triangles.size(), 3):
		var a: Vector3 = triangles[start]
		var b: Vector3 = triangles[start + 1]
		var c: Vector3 = triangles[start + 2]
		var turn: Vector3 = (b - a).cross(c - a)
		if turn.length_squared() < 1e-12:
			continue
		# Counter-clockwise seen from where `turn` points: flip so that is inward.
		if turn.dot((a + b + c) / 3.0 - centre) > 0.0:
			result.append_array([a, c, b])
		else:
			result.append_array([a, b, c])
	return result
