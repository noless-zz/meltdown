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
const KINDS: Array[String] = [CAVE_IN, BLAST_DOOR, FIRE]
## The parts of `DebrisView.entry_parts` each kind is built of.
const PARTS: Dictionary[String, Array] = {
	CAVE_IN: ["rocks"],
	BLAST_DOOR: ["panel", "frame", "ribs", "stripes"],
	FIRE: ["cards", "bed"],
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


static func kind_of(is_box: bool, is_fire: bool) -> String:
	if is_fire:
		return FIRE
	return BLAST_DOOR if is_box else CAVE_IN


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
