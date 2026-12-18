extends RefCounted

## The ship marker on the held map is the skiff (#2648, NAM-3, GFX-2) and turns
## with the ship (#679, MAP-1, ARC-4): its basis follows the ship's orientation,
## its nose points along the ship's forward, its top side along the ship's up, it
## keeps to the ship's own silhouette limits, and it is sized from the look file
## and in the marker colour.

const EPSILON: float = 0.01
## Cells along each side of the square an outline is sampled on (`_outline`).
const CELLS: int = 40
## Half that square's side, in marker lengths: wider than the half span.
const REACH: float = 0.65
## The least share of an outline that must change when it is mirrored for the two
## ways round to be told apart at a glance.
const LEAST_DIFFERENCE: float = 0.2


func _one_box() -> BoxUnion:
	var boxes: Array[BoxBounds] = [BoxBounds.new(Vector3(-2, -3, -4), Vector3(2, 3, 4))]
	return BoxUnion.new(boxes)


func _built() -> MapHologram:
	var map: MapHologram = MapHologram.new()
	var explored: Array[int] = [0]
	map.build(_one_box(), explored)
	return map


## Yaw 90°, pitch 45°, roll 90°, applied in that order in the ship's own axes.
func _turned() -> Basis:
	var basis: Basis = Basis.IDENTITY
	basis = basis.rotated(basis.y, deg_to_rad(90.0))
	basis = basis.rotated(basis.x.normalized(), deg_to_rad(45.0))
	basis = basis.rotated(basis.z.normalized(), deg_to_rad(90.0))
	return basis


func _marker_basis(map: MapHologram) -> Basis:
	return (map.get_node(MapHologram.MARKER_NAME) as Node3D).basis


func _basis_close(a: Basis, b: Basis) -> bool:
	return (a.x - b.x).length() < EPSILON and (a.y - b.y).length() < EPSILON \
		and (a.z - b.z).length() < EPSILON


func test_marker_basis_follows_the_ship_orientation() -> String:
	var map: MapHologram = _built()
	var ship: Basis = _turned()
	map.set_ship_orientation(ship)
	var got: Basis = _marker_basis(map)
	map.free()
	if not _basis_close(got, ship):
		return "marker basis %s, ship %s" % [got, ship]
	return ""


func test_nose_points_along_the_ship_forward_and_top_along_up() -> String:
	var map: MapHologram = _built()
	var ship: Basis = _turned()
	map.set_ship_orientation(ship)
	var nose: Vector3 = _marker_basis(map) * MapShipMarker.NOSE
	var top: Vector3 = _marker_basis(map) * MapShipMarker.TOP
	map.free()
	var forward: Vector3 = -ship.z
	if (nose - forward).length() > EPSILON:
		return "nose %s, ship forward %s" % [nose, forward]
	if (top - ship.y).length() > EPSILON:
		return "top %s, ship up %s" % [top, ship.y]
	return ""


func test_marker_keeps_turning_with_later_orientations() -> String:
	var map: MapHologram = _built()
	map.set_ship_orientation(_turned())
	map.set_ship_orientation(Basis.IDENTITY)
	var got: Basis = _marker_basis(map)
	map.set_zoom(2.0)
	var zoomed: Basis = _marker_basis(map)
	map.free()
	if not _basis_close(got, Basis.IDENTITY):
		return "after resetting, marker basis %s" % got
	if not _basis_close(zoomed, Basis.IDENTITY):
		return "zoom changed the marker basis to %s" % zoomed
	return ""


func _bounds(points: PackedVector3Array) -> AABB:
	var box: AABB = AABB(points[0], Vector3.ZERO)
	for point: Vector3 in points:
		box = box.expand(point)
	return box


## The marker's filled outline seen along one axis, `across` and `along` being
## the two axes of the picture: one byte a cell, 1 where a triangle covers it.
func _outline(across: int, along: int) -> PackedByteArray:
	var points: PackedVector3Array = MapShipMarker.points(1.0)
	var cells: PackedByteArray = PackedByteArray()
	for row: int in CELLS:
		for column: int in CELLS:
			var at: Vector2 = (Vector2(column, row) + Vector2(0.5, 0.5)) * (2.0 * REACH / CELLS) - Vector2(REACH, REACH)
			cells.append(1 if _covered(points, at, across, along) else 0)
	return cells


func _covered(points: PackedVector3Array, at: Vector2, across: int, along: int) -> bool:
	for i: int in range(0, points.size(), 3):
		var a: Vector2 = Vector2(points[i][across], points[i][along])
		var b: Vector2 = Vector2(points[i + 1][across], points[i + 1][along])
		var c: Vector2 = Vector2(points[i + 2][across], points[i + 2][along])
		# Edge on a triangle has no area, and every point would count as inside.
		if absf((b - a).cross(c - a)) > 1e-6 and Geometry2D.point_is_inside_triangle(at, a, b, c):
			return true
	return false


## How much of the outline differs from its mirror picture along `along`, as a
## share of the cells either of them covers.
func _mirror_difference(across: int, along: int) -> float:
	var cells: PackedByteArray = _outline(across, along)
	var either: int = 0
	var differ: int = 0
	for row: int in CELLS:
		for column: int in CELLS:
			var here: int = cells[row * CELLS + column]
			var mirrored: int = cells[(CELLS - 1 - row) * CELLS + column]
			either += here | mirrored
			differ += here ^ mirrored
	return float(differ) / float(maxi(either, 1))


func test_shape_is_wide_and_low_like_the_ship() -> String:
	var limits: Dictionary = ShipLook.load_file().look[ShipLook.SILHOUETTE]
	if limits.is_empty():
		return "view/ship_look.json gives no silhouette to hold the marker to"
	var size: Vector3 = _bounds(MapShipMarker.points(1.0)).size
	if size.x <= size.z or size.x < size.z * float(limits["span_per_length"]):
		return "span %.2f, length %.2f: not wider than long" % [size.x, size.z]
	if size.y >= size.x * 0.35 or size.y > size.x * float(limits["height_per_span"]):
		return "height %.2f is too much for the span %.2f" % [size.y, size.x]
	return ""


func test_a_pod_sits_at_each_tip_and_reaches_ahead_of_the_wing() -> String:
	var limits: Dictionary = ShipLook.load_file().look[ShipLook.SILHOUETTE]
	var points: PackedVector3Array = MapShipMarker.points(1.0)
	var pod_x: float = _bounds(points).size.x * 0.5 * float(limits["pod_at"])
	for side: float in [-1.0, 1.0]:
		var pod: PackedVector3Array = PackedVector3Array()
		for point: Vector3 in points:
			if point.x * side >= pod_x:
				pod.append(point)
		if pod.is_empty():
			return "nothing at the tip on side %d" % int(side)
		var box: AABB = _bounds(pod)
		if box.size.z <= box.size.x:
			return "the tip on side %d is %s: not a pod along the ship" % [int(side), box.size]
		# Half way between body and pod there is only wing.
		var wing_front: float = INF
		for i: int in 100:
			var z: float = -0.5 + float(i) * 0.01
			if _covered(points, Vector2(0.35 * side, z), Vector3.AXIS_X, Vector3.AXIS_Z):
				wing_front = minf(wing_front, z)
		if wing_front == INF:
			return "no wing on side %d" % int(side)
		if box.position.z > wing_front - 0.1:
			return "pod front %.2f, wing front %.2f: the pod does not reach ahead" % [box.position.z, wing_front]
	return ""


func test_the_nose_is_blunt_and_ahead_on_the_centre_line() -> String:
	var points: PackedVector3Array = MapShipMarker.points(1.0)
	var front: float = _bounds(points).position.z
	var left: float = INF
	var right: float = -INF
	for point: Vector3 in points:
		if point.z < front + EPSILON:
			left = minf(left, point.x)
			right = maxf(right, point.x)
	if absf(left + right) > EPSILON:
		return "the front runs from %.2f to %.2f: not on the centre line" % [left, right]
	if right - left < 0.05 or right - left > 0.25:
		return "the front is %.2f wide: want a blunt nose, not a point or a slab" % (right - left)
	return ""


func test_the_bubble_is_forward_and_there_is_no_dorsal_fin() -> String:
	var points: PackedVector3Array = MapShipMarker.points(1.0)
	var highest: Vector3 = points[0]
	var lowest: float = INF
	var pod_front: float = -INF
	var pod_back: float = -INF
	for point: Vector3 in points:
		highest = point if point.y > highest.y else highest
		lowest = minf(lowest, point.y)
		if absf(point.x) < 0.25 and point.z > 0.2 and point.y > EPSILON:
			return "something stands on the body's tail at %s" % point
		if absf(point.x) > 0.4 and point.z < 0.0:
			pod_front = maxf(pod_front, point.y)
		elif absf(point.x) > 0.4:
			pod_back = maxf(pod_back, point.y)
	if absf(highest.x) > EPSILON or highest.z >= 0.0:
		return "the highest point is %s: want the bubble, forward on the centre line" % highest
	if highest.y < 2.0 * absf(lowest):
		return "top reaches %.2f, bottom %.2f: the sides look alike" % [highest.y, lowest]
	if pod_back < pod_front + 0.05:
		return "pod top %.2f in front, %.2f behind: no fin on its rear" % [pod_front, pod_back]
	return ""


func test_the_marker_is_not_its_own_mirror_picture() -> String:
	var above: float = _mirror_difference(Vector3.AXIS_X, Vector3.AXIS_Z)
	if above < LEAST_DIFFERENCE:
		return "from above, nose and tail differ by only %.2f of the outline" % above
	var ahead: float = _mirror_difference(Vector3.AXIS_X, Vector3.AXIS_Y)
	if ahead < LEAST_DIFFERENCE:
		return "from ahead, top and bottom differ by only %.2f of the outline" % ahead
	var beside: float = _mirror_difference(Vector3.AXIS_Z, Vector3.AXIS_Y)
	if beside < LEAST_DIFFERENCE:
		return "from the side, top and bottom differ by only %.2f of the outline" % beside
	return ""


func test_the_marker_is_one_mesh_within_its_triangle_budget() -> String:
	var map: MapHologram = _built()
	var marker: MeshInstance3D = map.get_node(MapHologram.MARKER_NAME) as MeshInstance3D
	var children: int = marker.get_child_count()
	var mesh: Mesh = marker.mesh
	map.free()
	if children != 0 or mesh.get_surface_count() != 1:
		return "%d child nodes and %d surfaces: want one draw call" % [children, mesh.get_surface_count()]
	var corners: int = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size()
	if corners % 3 != 0 or corners / 3 > 60:
		return "%d corners: want at most 60 triangles" % corners
	return ""


func test_marker_is_sized_from_the_look_and_in_the_marker_colour() -> String:
	var map: MapHologram = _built()
	var mesh: ArrayMesh = map.get_node(MapHologram.MARKER_NAME).mesh as ArrayMesh
	var look: Dictionary = map.look()
	map.free()
	if mesh == null:
		return "the marker is not an array mesh"
	var span: AABB = mesh.get_aabb()
	var want: float = MapShipMarker.length_for(float(look["marker_radius_m"]))
	if absf(span.size.z - want) > 1e-5:
		return "marker length %.4f, want %.4f from the look" % [span.size.z, want]
	var material: StandardMaterial3D = mesh.surface_get_material(0) as StandardMaterial3D
	if material == null or not material.emission.is_equal_approx(look["marker_color"]):
		return "marker material is not in the marker colour"
	if material.cull_mode != BaseMaterial3D.CULL_DISABLED:
		return "the marker must render both faces"
	return ""
