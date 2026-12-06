class_name ShipHullUV
extends RefCounted

## The hull pieces' texture layout, laid along the ship (#1905, SKN-1, GFX-2).
## A skin pack's hull image used to be laid triplanar in each piece's own
## unscaled space, so on the turned, squashed body its lines ran round the
## ship as rings and smeared where three projections blended. Here each hull
## piece gets UVs in the ship's own space, in metres:
##
## - `u` is the distance along the ship, nose (-Z) to tail (+Z): the image's
##   left-to-right runs nose to tail.
## - `v` on a round piece (the body) is the distance round its cross-section,
##   0 on the spine and growing down the right side (+X), with the seam under
##   the belly; on a flat piece (a wing, `FLAT_SHARE`) it is the distance
##   across from left to right, as seen from above.
##
## `SkinStandard` then scales the UVs by 1 / `tile_m`, so one repeat of the
## image covers `tile_m` metres each way. The geometry and normals are the
## piece's primitive's own, so a hull with no texture (the `default` pack)
## draws exactly as before (SKN-3). View only: nothing here reads or writes
## simulation state (ARC-3).

## A piece whose height is under this share of its width is laid from above.
const FLAT_SHARE: float = 0.25
## Samples of the quarter ellipse used to measure the distance round a body.
const ARC_SAMPLES: int = 64

## One laid mesh per shape and piece placement, shared by every ship model.
static var _meshes: Dictionary[String, ArrayMesh] = {}


## The mesh of `shape` placed by `placed` (the piece's transform in the ship)
## with its UVs laid along the ship.
static func mesh_for(shape: String, placed: Transform3D) -> ArrayMesh:
	var key: String = "%s %s" % [shape, placed]
	if not _meshes.has(key):
		_meshes[key] = laid(ShipModel.mesh_for(shape), placed)
	return _meshes[key]


## `mesh` with UV1 laid along the ship for a piece placed by `placed`, and
## tangents to match, so a normal map lies the same way as the colour.
static func laid(mesh: Mesh, placed: Transform3D) -> ArrayMesh:
	var arrays: Array = mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	if indices.is_empty():
		indices.resize(points.size())
		for index: int in points.size():
			indices[index] = index
	var in_ship: PackedVector3Array = PackedVector3Array()
	for point: Vector3 in points:
		in_ship.append(placed * point)
	var box: AABB = AABB(in_ship[0], Vector3.ZERO)
	for point: Vector3 in in_ship:
		box = box.expand(point)
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var flat: bool = box.size.y < FLAT_SHARE * box.size.x
	var round_m: float = perimeter(box.size.x * 0.5, box.size.y * 0.5)
	# Each triangle gets its own corners, so one that crosses the belly seam or
	# touches a pole can be mended without touching its neighbours.
	for first: int in range(0, indices.size() - 2, 3):
		var corners: Array[int] = [indices[first], indices[first + 1], indices[first + 2]]
		var uvs: Array[Vector2] = []
		var poles: Array[bool] = []
		for corner: int in corners:
			var at: Vector3 = in_ship[corner]
			poles.append(not flat and _on_axis(at, box))
			uvs.append(Vector2(at.z, at.x - box.get_center().x if flat else around(at, box)))
		_mend(uvs, poles, round_m)
		for side: int in 3:
			tool.set_normal(normals[corners[side]])
			tool.set_uv(uvs[side])
			tool.add_vertex(points[corners[side]])
	tool.index()
	tool.generate_tangents()
	return tool.commit()


## The distance in metres round the cross-section of `box` from the spine (top
## centre) to `at`, positive down the right side (+X), negative down the left.
static func around(at: Vector3, box: AABB) -> float:
	var half: Vector3 = box.size * 0.5
	var centre: Vector3 = box.get_center()
	var side: float = (at.x - centre.x) / maxf(half.x, 0.0001)
	var up: float = (at.y - centre.y) / maxf(half.y, 0.0001)
	var angle: float = atan2(side, up)
	return signf(angle) * arc(half.x, half.y, absf(angle))


## The length of the ellipse of half-width `wide` and half-height `high` from
## its top to the point at parametric angle `angle` (0..PI) round it.
static func arc(wide: float, high: float, angle: float) -> float:
	var steps: int = maxi(1, ceili(ARC_SAMPLES * angle / (PI * 0.5)))
	var step: float = angle / steps
	var length: float = 0.0
	for index: int in steps:
		var middle: float = (index + 0.5) * step
		length += Vector2(wide * cos(middle), high * sin(middle)).length() * step
	return length


## The full distance round an ellipse of half-width `wide` and half-height `high`.
static func perimeter(wide: float, high: float) -> float:
	return 2.0 * arc(wide, high, PI)


static func _on_axis(at: Vector3, box: AABB) -> bool:
	var half: Vector3 = box.size * 0.5
	var centre: Vector3 = box.get_center()
	return absf(at.x - centre.x) < half.x * 0.001 and absf(at.y - centre.y) < half.y * 0.001


## A triangle whose corners lie on both sides of the belly seam has its
## negative side moved up by one full round, and a corner on the nose or tail
## pole (where the distance round has no single value) takes the mean of the
## other two, so neither smears the image across the triangle.
static func _mend(uvs: Array[Vector2], poles: Array[bool], round_m: float) -> void:
	var low: float = INF
	var high: float = -INF
	for side: int in 3:
		if not poles[side]:
			low = minf(low, uvs[side].y)
			high = maxf(high, uvs[side].y)
	if high - low > round_m * 0.5:
		for side: int in 3:
			if not poles[side] and uvs[side].y < 0.0:
				uvs[side].y += round_m
	for side: int in 3:
		if poles[side]:
			var others: Array[float] = []
			for other: int in 3:
				if not poles[other]:
					others.append(uvs[other].y)
			if not others.is_empty():
				uvs[side].y = (others[0] + others[-1]) * 0.5
