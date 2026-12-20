extends RefCounted

## A fallen rock heap fills the sphere that stops the ship (#2713; RUN-4, GFX-2,
## PRF-4), so the pilot never hits a rock he cannot see, and stays inside it.

## More heaps than the look ships, so the placing rule is held, not four lucky seeds.
const HEAPS: int = 24
const LEAST_COVER: float = 0.75
## Sampled points are this far apart across the unit disc.
const GRID: float = 0.05
## A view turns each heap about y by where it lies, to one of these turns (#2714), so each is tried.
const TURNS: int = HazardShapes.HEAP_TURNS


static func _look() -> Dictionary:
	return DebrisLook.parse(FileAccess.get_file_as_string(DebrisLook.DEFAULT_FILE))


static func _points(mesh: Mesh) -> PackedVector3Array:
	return mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]


## The share of the unit disc across `axis` that the triangles of `points` hide.
## A view from the other end of the axis sees the same outline.
static func _cover(points: PackedVector3Array, axis: int) -> float:
	var flat: PackedVector2Array = []
	for point: Vector3 in points:
		flat.append(Vector2(point[(axis + 1) % 3], point[(axis + 2) % 3]))
	var asked: int = 0
	var hidden: int = 0
	var steps: int = roundi(1.0 / GRID)
	for row: int in range(-steps, steps + 1):
		for column: int in range(-steps, steps + 1):
			var at: Vector2 = Vector2(column, row) * GRID
			if at.length() > 1.0:
				continue
			asked += 1
			for start: int in range(0, flat.size(), 3):
				if Geometry2D.point_is_inside_triangle(at, flat[start], flat[start + 1], flat[start + 2]):
					hidden += 1
					break
	return float(hidden) / float(asked)


## Criterion 1: out to 90% of the radius along each axis, never outside.
func test_every_heap_reaches_its_sphere_and_stays_inside() -> String:
	var look: Dictionary = _look()
	if int(look["rubble_variants"]) > HEAPS:
		return "the look ships %d heaps, only %d are tested" % [look["rubble_variants"], HEAPS]
	for variant: int in HEAPS:
		var mesh: Mesh = HazardShapes.rubble(look, variant)["mesh"]
		for turn: int in TURNS:
			var turned: Basis = Basis(Vector3.UP, TAU * float(turn) / float(TURNS))
			var problem: String = AcceptanceHazardPose.heap_problem(mesh, turned)
			if problem != "":
				return "heap %d, turn %d, %s" % [variant, turn, problem]
	return ""


## Criterion 2: from each axis the heap hides at least 75% of the sphere's disc.
func test_every_heap_covers_its_disc() -> String:
	for variant: int in HEAPS:
		var points: PackedVector3Array = _points(HazardShapes.rubble(_look(), variant)["mesh"])
		for axis: int in 3:
			var cover: float = _cover(points, axis)
			if cover < LEAST_COVER:
				return "heap %d covers %.2f of its disc along axis %d" % [variant, cover, axis]
	return ""


## It still reads as a heap: no rock is most of it, and it is not a full ball.
func test_a_heap_is_separate_rocks_not_a_ball() -> String:
	var look: Dictionary = _look()
	for variant: int in HEAPS:
		var built: Dictionary = HazardShapes.rubble(look, variant)
		var on_sphere: int = 0
		var points: PackedVector3Array = _points(built["mesh"])
		for point: Vector3 in points:
			on_sphere += 1 if point.length() > 0.99 else 0
		if on_sphere * 2 > points.size():
			return "heap %d has %d of %d corners on the sphere; it reads as a ball" % [variant, on_sphere, points.size()]
		for rock: AABB in built["parts"]["rocks"]:
			if rock.get_longest_axis_size() > 1.4:
				return "heap %d has a rock %.2f of the radius long" % [variant, rock.get_longest_axis_size()]
	return ""


## Pulling corners back onto the sphere must not turn a face inside out: it would be culled.
func test_a_heaps_faces_point_out_of_their_rocks() -> String:
	for variant: int in HEAPS:
		var built: Dictionary = HazardShapes.rubble(_look(), variant)
		var points: PackedVector3Array = _points(built["mesh"])
		var normals: PackedVector3Array = (built["mesh"] as Mesh).surface_get_arrays(0)[Mesh.ARRAY_NORMAL]
		var rocks: int = (built["parts"]["rocks"] as Array).size()
		var each: int = points.size() / rocks
		for rock: int in rocks:
			var middle: Vector3 = Vector3.ZERO
			for index: int in each:
				middle += points[rock * each + index] / float(each)
			for start: int in range(rock * each, (rock + 1) * each, 3):
				var a: Vector3 = points[start]
				var front: Vector3 = (points[start + 2] - a).cross(points[start + 1] - a)
				if front.dot(a - middle) <= 0.0 or front.dot(normals[start]) <= 0.0:
					return "heap %d, rock %d has a face turned inwards" % [variant, rock]
	return ""


## The check the acceptance step uses fails a heap that stops short and one that reaches out.
func test_a_short_and_an_oversized_heap_are_refused() -> String:
	for radius: float in [0.8, 1.05]:
		var ball: SphereMesh = SphereMesh.new()
		ball.radius = radius
		ball.height = radius * 2.0
		if AcceptanceHazardPose.heap_problem(ball, Basis.IDENTITY) == "":
			return "a ball of %.2f of the radius passed" % radius
	return ""


## The view turns a heap only to one of the turns tried above (#2714): a heap of
## seed 29 turned 40 degrees stopped short of its sphere. Heaps still differ.
func test_the_view_turns_a_heap_only_to_a_tested_turn() -> String:
	var seen: Dictionary[int, bool] = {}
	for index: int in 200:
		var at: Vector3 = Vector3(float(index) * 1.37, -float(index) * 0.29, float(index % 17) * 3.1)
		var steps: float = HazardShapes.heap_turn(at) / TAU * float(TURNS)
		if absf(steps - roundf(steps)) > 1e-4 or steps < 0.0 or steps > float(TURNS - 1) + 1e-4:
			return "a heap at %s is turned %.1f degrees, not a tested turn" % [at, rad_to_deg(HazardShapes.heap_turn(at))]
		seen[roundi(steps)] = true
	if seen.size() < TURNS:
		return "200 places use only %d of the %d turns" % [seen.size(), TURNS]
	return ""
