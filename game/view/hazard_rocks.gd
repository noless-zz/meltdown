class_name HazardRocks
extends RefCounted

## The rough rocks meltdown hazards are built of (RUN-4, GFX-2), and the slab of
## them a generated cave-in is drawn as (#2714). Moved out of `HazardShapes`
## (#2713 left it at 289 lines) so the cave-in could be added beside the heap.
##
## A cave-in comes down across a tunnel, a box covering the whole cross-section,
## so it was drawn with the blast door's frame, ribs and stripes, and a collapsed
## tunnel read as a shut door (`fire_debris`, g6). Now it is rocks in the
## rubble's colours filling the box: a grid of rocks about `cavein_rock_m`
## across over the face, every other row set half a rock along, each turned
## only about the slab's thin axis and cut back to the box. The rocks are laid
## out in metres for the entry's own size, so they stay round on a wide slab,
## then stored in the unit box every box mesh fills; the renderer scales the
## normals back. One surface, so still one draw an entry (PRF-4).
##
## Built from a seed of the size alone, so the same slab looks the same every
## run (ARC-1 does not bind the view, but the same level should look the same).

## How far a rock is stretched or squeezed per axis, at most.
const STRETCH: Vector2 = Vector2(0.8, 1.15)
## How far each corner of a rock moves in or out, as a share of its size.
const ROUGH: Vector2 = Vector2(0.8, 1.1)
## A slab's rock reaches this share of the distance to the far corner of its
## cell, so neighbours overlap and no gap opens between them (criterion 2).
const SLAB_REACH: float = 1.05
## How deep a slab's rock is, as a share of half the slab's thickness, and how
## far its middle moves off the slab's middle plane, so the face is uneven.
const SLAB_DEPTH: Vector2 = Vector2(0.75, 1.1)
const SLAB_SHIFT: float = 0.2
## How far a rock's middle moves off its place in the grid, as a share of a cell.
const SLAB_JITTER: float = 0.12
const PLAIN: Color = Color.WHITE

const _PHI: float = 1.618034
const _ICO: Array[Vector3] = [Vector3(-1, _PHI, 0), Vector3(1, _PHI, 0), Vector3(-1, -_PHI, 0),
	Vector3(1, -_PHI, 0), Vector3(0, -1, _PHI), Vector3(0, 1, _PHI), Vector3(0, -1, -_PHI),
	Vector3(0, 1, -_PHI), Vector3(_PHI, 0, -1), Vector3(_PHI, 0, 1), Vector3(-_PHI, 0, -1),
	Vector3(-_PHI, 0, 1)]
const _ICO_FACES: Array[Vector3i] = [
	Vector3i(0, 11, 5), Vector3i(0, 5, 1), Vector3i(0, 1, 7), Vector3i(0, 7, 10), Vector3i(0, 10, 11),
	Vector3i(1, 5, 9), Vector3i(5, 11, 4), Vector3i(11, 10, 2), Vector3i(10, 7, 6), Vector3i(7, 1, 8),
	Vector3i(3, 9, 4), Vector3i(3, 4, 2), Vector3i(3, 2, 6), Vector3i(3, 6, 8), Vector3i(3, 8, 9),
	Vector3i(4, 9, 5), Vector3i(2, 4, 11), Vector3i(6, 2, 10), Vector3i(8, 6, 7), Vector3i(9, 8, 1),
]


## A cave-in slab of `size_m` metres as rocks filling the unit box, its thin
## side along `size_m`'s smallest axis. Returns {"mesh", "parts"}, with "rocks"
## holding each rock's box in the mesh's own (unit) space, as `HazardShapes` does.
static func slab(look: Dictionary, size_m: Vector3) -> Dictionary:
	var thin: int = size_m.min_axis_index()
	var across: Array[int] = [(thin + 1) % 3, (thin + 2) % 3]
	var half: Vector3 = size_m * 0.5
	var wanted: float = float(look["cavein_rock_m"])
	var columns: int = maxi(1, ceili(size_m[across[0]] / wanted))
	var rows: int = maxi(1, ceili(size_m[across[1]] / wanted))
	var cell: Vector2 = Vector2(size_m[across[0]] / columns, size_m[across[1]] / rows)
	var reach: float = cell.length() * 0.5 * SLAB_REACH
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash([2714, Vector3i((size_m * 1000.0).round())])
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rocks: Array[AABB] = []
	for row: int in rows:
		var shifted: bool = row % 2 == 1
		# A shifted row needs one rock more, so its ends still reach the walls.
		for column: int in columns + (1 if shifted else 0):
			var u: float = -half[across[0]] + cell.x * (float(column) + (0.0 if shifted else 0.5))
			var v: float = -half[across[1]] + cell.y * (float(row) + 0.5)
			var centre: Vector3 = Vector3.ZERO
			centre[across[0]] = u + rng.randf_range(-SLAB_JITTER, SLAB_JITTER) * cell.x
			centre[across[1]] = v + rng.randf_range(-SLAB_JITTER, SLAB_JITTER) * cell.y
			centre[thin] = rng.randf_range(-SLAB_SHIFT, SLAB_SHIFT) * half[thin]
			var extent: Vector3 = stretch(rng) * reach
			extent[thin] = half[thin] * rng.randf_range(SLAB_DEPTH.x, SLAB_DEPTH.y)
			var axis: Vector3 = Vector3.ZERO
			axis[thin] = 1.0
			var placed: Array[Vector3] = []
			for corner: Vector3 in corners(rng, Basis(axis, rng.randf() * TAU), extent):
				placed.append((centre + corner).clamp(-half, half) / size_m)
			rocks.append(add(st, placed))
	return {"mesh": st.commit(), "parts": {"rocks": rocks}}


## How far a rock is stretched per axis, x then y then z.
static func stretch(rng: RandomNumberGenerator) -> Vector3:
	var x: float = rng.randf_range(STRETCH.x, STRETCH.y)
	var y: float = rng.randf_range(STRETCH.x, STRETCH.y)
	return Vector3(x, y, rng.randf_range(STRETCH.x, STRETCH.y))


static func random_turn(rng: RandomNumberGenerator) -> Basis:
	return Basis.from_euler(Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU))


## The corners of a rough rock round its own middle: an icosahedron's, each
## moved in or out, stretched by `size` and turned by `turn`.
static func corners(rng: RandomNumberGenerator, turn: Basis, size: Vector3) -> Array[Vector3]:
	var found: Array[Vector3] = []
	for base: Vector3 in _ICO:
		var rough: Vector3 = base.normalized() * rng.randf_range(ROUGH.x, ROUGH.y)
		found.append(turn * (rough * size))
	return found


## Adds the rock with these `corners` to `st`. Returns its box.
static func add(st: SurfaceTool, at: Array[Vector3]) -> AABB:
	var box: AABB = AABB(at[0], Vector3.ZERO)
	var middle: Vector3 = Vector3.ZERO
	for corner: Vector3 in at:
		box = box.expand(corner)
		middle += corner / float(at.size())
	for face: Vector3i in _ICO_FACES:
		var a: Vector3 = at[face.x]
		var b: Vector3 = at[face.y]
		var c: Vector3 = at[face.z]
		triangle(st, a, b, c, (a + b + c) / 3.0 - middle, PLAIN)
	return box


static func vertex(st: SurfaceTool, at: Vector3, normal: Vector3, uv: Vector2, color: Color) -> void:
	st.set_color(color)
	st.set_normal(normal)
	st.set_uv(uv)
	st.add_vertex(at)


## One flat-shaded triangle facing `outward`. Godot draws a face whose corners
## run clockwise as seen from the front, so the corners are put in that order.
static func triangle(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, outward: Vector3, color: Color) -> void:
	var normal: Vector3 = (b - a).cross(c - a)
	if normal.dot(outward) < 0.0:
		var swap: Vector3 = b
		b = c
		c = swap
		normal = -normal
	normal = normal.normalized()
	# a, b, c run anticlockwise seen from the front; a, c, b clockwise.
	for corner: Vector3 in [a, c, b]:
		vertex(st, corner, normal, Vector2(corner.x, corner.y), color)
