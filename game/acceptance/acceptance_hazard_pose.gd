class_name AcceptanceHazardPose
extends RefCounted

## Where the `hazards_look` check looks at a meltdown hazard from (#2605, RUN-4,
## GFX-2, DEV-6), and what each kind of hazard must be built of (#2564).
##
## A hazard falls anywhere in a tunnel, shaft or doorway, so a fixed offset
## would often put the camera inside rock. The eye instead backs off from the
## hazard along the level's axes and takes the first way with room for the
## wanted distance, else the longest. A door is only looked at across its thin
## side, as its face is what makes it a door. The eye then rises a little when
## there is room, so a fire's bed and the top of a heap show.
##
## Plain geometry on the level's boxes, read only (ARC-1, MP-2).

const CAVE_IN: String = "cave_in"
const BLAST_DOOR: String = "blast_door"
const FIRE: String = "fire"
## A generated cave-in's slab across a tunnel, drawn as rock (#2714). `CAVE_IN`
## is the heap of fallen rock, named before slabs were told apart from doors.
const CAVE_IN_SLAB: String = "cave_in_slab"
const KINDS: Array[String] = [CAVE_IN, BLAST_DOOR, FIRE, CAVE_IN_SLAB]
## The parts of `DebrisView.entry_parts` each kind is built of.
const PARTS: Dictionary[String, Array] = {
	CAVE_IN: ["rocks"],
	BLAST_DOOR: ["panel", "frame", "ribs", "stripes"],
	FIRE: ["cards", "bed"],
	CAVE_IN_SLAB: ["rocks"],
}
## How far off the eye stands, as a share of the hazard's reach: all of it in view.
const DISTANCE_SHARE: float = 2.5
## Nearer than this share of its reach the eye would be in the hazard.
const NEAREST_SHARE: float = 1.3
const STEP_M: float = 0.25
## Room kept between the eye and a wall, in metres.
const CLEAR_M: float = 0.5
## How far the eye rises, as a share of its distance.
const RISE_SHARE: float = 0.2
## How far a heap's rocks must reach along each axis, as a share of the radius that stops the ship (#2713).
const LEAST_REACH: float = 0.9
## How finely a cave-in slab's face is sampled for holes, metres (#2714).
const SLAB_GRID_M: float = 0.1


static func kind_of(is_box: bool, is_fire: bool, is_cavein: bool = false) -> String:
	if is_fire:
		return FIRE
	if is_box:
		return CAVE_IN_SLAB if is_cavein else BLAST_DOOR
	return CAVE_IN


## Why a hazard of `kind` with `parts` (`DebrisView.entry_parts`) is not drawn
## in its built shape, or "".
static func parts_problem(kind: String, parts: Dictionary) -> String:
	var missing: PackedStringArray = []
	for part: String in PARTS[kind]:
		var found: Variant = parts.get(part, 0)
		var count: int = (found as Array).size() if found is Array else int(found)
		if count <= 0:
			missing.append(part)
	return "" if missing.is_empty() else "has no %s" % ", ".join(missing)


## Why the heap `mesh`, turned by `turned`, does not fill the unit sphere that
## stops the ship (#2713), or "": it must reach it along every axis, not pass it.
static func heap_problem(mesh: Mesh, turned: Basis) -> String:
	var low: Vector3 = Vector3.INF
	var high: Vector3 = -Vector3.INF
	for corner: Vector3 in mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		if corner.length() > 1.0 + 1e-4:
			return "reaches %.3f of its radius, outside what stops the ship" % corner.length()
		low = low.min(turned * corner)
		high = high.max(turned * corner)
	for axis: int in 3:
		var reach: float = minf(-low[axis], high[axis])
		if reach < LEAST_REACH:
			return "reaches only %.2f of its radius along %s" % [reach, "xyz"[axis]]
	return ""


## Why the cave-in slab `mesh`, drawn in the unit box scaled to `size_m`, does
## not fill the box it stops the ship with (#2714), or "": no corner may leave
## the box, and seen across its thin side no hole may open wider than `hole_m`
## metres, so the way never looks open where it is shut. The face is sampled
## every `SLAB_GRID_M`; the tunnel's walls close it round its rim.
static func slab_problem(mesh: Mesh, size_m: Vector3, hole_m: float) -> String:
	var thin: int = size_m.min_axis_index()
	var u: int = (thin + 1) % 3
	var v: int = (thin + 2) % 3
	var points: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var flat: PackedVector2Array = []
	for point: Vector3 in points:
		if absf(point.x) > 0.5 + 1e-4 or absf(point.y) > 0.5 + 1e-4 or absf(point.z) > 0.5 + 1e-4:
			return "has a corner at %s, outside what stops the ship" % [point]
		flat.append(Vector2((point[u] + 0.5) * size_m[u], (point[v] + 0.5) * size_m[v]))
	var columns: int = ceili(size_m[u] / SLAB_GRID_M)
	var rows: int = ceili(size_m[v] / SLAB_GRID_M)
	var covered: PackedByteArray = PackedByteArray()
	covered.resize(columns * rows)
	for start: int in range(0, flat.size(), 3):
		var a: Vector2 = flat[start]
		var b: Vector2 = flat[start + 1]
		var c: Vector2 = flat[start + 2]
		var low: Vector2 = a.min(b).min(c) / SLAB_GRID_M
		var high: Vector2 = a.max(b).max(c) / SLAB_GRID_M
		for row: int in range(maxi(floori(low.y), 0), mini(ceili(high.y), rows)):
			for column: int in range(maxi(floori(low.x), 0), mini(ceili(high.x), columns)):
				var at: Vector2 = (Vector2(column, row) + Vector2(0.5, 0.5)) * SLAB_GRID_M
				if covered[row * columns + column] == 0 and Geometry2D.point_is_inside_triangle(at, a, b, c):
					covered[row * columns + column] = 1
	var reach: int = ceili(hole_m * 0.5 / SLAB_GRID_M)
	for row: int in rows:
		for column: int in columns:
			if covered[row * columns + column] == 0 and _open_disc(covered, columns, rows, column, row, reach):
				return "leaves a hole over %.2f m wide at %.1f, %.1f m across its face" % [hole_m,
					(column + 0.5) * SLAB_GRID_M, (row + 0.5) * SLAB_GRID_M]
	return ""


## Whether every cell within `reach` cells of (`column`, `row`) is open and on the face.
static func _open_disc(covered: PackedByteArray, columns: int, rows: int, column: int, row: int,
		reach: int) -> bool:
	for down: int in range(-reach, reach + 1):
		for along: int in range(-reach, reach + 1):
			if down * down + along * along > reach * reach:
				continue
			var x: int = column + along
			var y: int = row + down
			if x < 0 or y < 0 or x >= columns or y >= rows or covered[y * columns + x] != 0:
				return false
	return true


## The eye's pose looking at a hazard at `centre` of half size `reach` metres,
## across `thin_axis` only when that is 0 to 2. `blockers` are the other solid
## things, each as a sphere (centre in xyz, radius in w). With no room anywhere
## the pose is null.
static func eye_pose(union: BoxUnion, centre: Vector3, reach: float, thin_axis: int,
		blockers: Array[Vector4]) -> Variant:
	var wanted: float = reach * DISTANCE_SHARE
	var best: float = 0.0
	var way: Vector3 = Vector3.ZERO
	for axis: int in [2, 0, 1]:
		if thin_axis >= 0 and axis != thin_axis:
			continue
		for side: float in [1.0, -1.0]:
			var direction: Vector3 = Vector3.ZERO
			direction[axis] = side
			var room: float = _room(union, centre, direction, wanted, blockers)
			if room > best:
				best = room
				way = direction
	if best < reach * NEAREST_SHARE:
		return null
	var eye: Vector3 = centre + way * best
	var up: Vector3 = Vector3.UP if way.y == 0.0 else Vector3.BACK
	var raised: Vector3 = eye + up * best * RISE_SHARE
	if _open(union, raised, blockers):
		eye = raised
	return Transform3D(Basis.IDENTITY, eye).looking_at(centre, up)


## How far the eye can back off from `centre` along `direction`, up to `wanted`.
static func _room(union: BoxUnion, centre: Vector3, direction: Vector3, wanted: float,
		blockers: Array[Vector4]) -> float:
	var room: float = 0.0
	while room < wanted:
		var next: float = minf(room + STEP_M, wanted)
		if not _open(union, centre + direction * next, blockers):
			break
		room = next
	return room


static func _open(union: BoxUnion, point: Vector3, blockers: Array[Vector4]) -> bool:
	for blocker: Vector4 in blockers:
		if point.distance_to(Vector3(blocker.x, blocker.y, blocker.z)) < blocker.w + CLEAR_M:
			return false
	return union.holds(point, CLEAR_M)
