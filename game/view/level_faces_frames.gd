class_name LevelFrames
extends RefCounted

## Frames around the openings of a box-union level (#1323, GFX-2): where one
## box opens into another, the wall around the opening gets a collar as deep
## as the wall is thick, so an opening reads as a hole through rock with mass
## rather than a cut in a sheet of paper (owner's note on #1292).
##
## Where the collar lies is `LipPlan`'s, in core: the simulation keeps the
## same bands solid (`LevelLips`, #1859), so a pilot sees exactly what a ship
## or a shot hits, and the collar's size is core's `LevelLips.DEPTH_M` and
## `LevelLips.WIDTH_M`. This class only draws each band as a short box sunk
## into the space behind the opening: a front quad in the wall's plane, a back
## quad `depth` behind it, and its sides (`LevelFrameSides`): a reveal along
## its inner edge and, where open space lies beyond it, its outer edge too
## (#1849), all in the `LevelFaces` quad layout, so `LevelView` draws them
## with the walls. It never changes what the simulation does (ARC-3, MP-2).

const EPSILON_M: float = LipPlan.EPSILON_M
const MAX_SHARE: float = LipPlan.MAX_SHARE
const MAX_DEPTH_SHARE: float = LipPlan.MAX_DEPTH_SHARE

const WALL: int = LipPlan.WALL
const FRAME: int = LipPlan.FRAME
const OPEN: int = LipPlan.OPEN


## Every frame quad of `union` for frames `depth` deep and `width` wide.
## Listed box by box, face by face, like `LevelFaces.quads`.
static func quads(union: BoxUnion, depth: float, width: float) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if depth <= EPSILON_M or width <= EPSILON_M:
		return result
	var near: Array[PackedInt32Array] = LipCells.neighbours(union)
	for index: int in union.boxes.size():
		var box: BoxBounds = union.boxes[index]
		for axis: int in 3:
			result.append_array(face_frame(union, index, axis, box.min_corner[axis], 1.0, depth, width, near))
			result.append_array(face_frame(union, index, axis, box.max_corner[axis], -1.0, depth, width, near))
	return result


## The frame quads of one face of box `index`: the face at `plane` on `axis`,
## with `facing` +1 for the min side and -1 for the max side. `near`, when
## given, is `LipCells.neighbours(union)`, which only makes the plan quicker.
static func face_frame(union: BoxUnion, index: int, axis: int, plane: float, facing: float,
		depth: float, width: float, near: Array[PackedInt32Array] = []) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var plan: Dictionary = LipPlan.face_plan(union, index, axis, plane, facing, depth, width, near)
	if plan.is_empty():
		return result
	var kinds: Array[Array] = plan["kinds"]
	var fine_us: Array[float] = plan["us"]
	var fine_vs: Array[float] = plan["vs"]
	var frame_cells: Array[Array] = []
	for row: Array in kinds:
		var flags: Array[bool] = []
		for kind: int in row:
			flags.append(kind == FRAME)
		frame_cells.append(flags)
	var back: float = plane - facing * float(plan["reach"])
	result.append_array(LevelFaces.merge(frame_cells, fine_us, fine_vs, index, axis, plane, facing))
	result.append_array(LevelFaces.merge(frame_cells, fine_us, fine_vs, index, axis, back, -facing))
	result.append_array(LevelFrameSides.sides(union, kinds, fine_us, fine_vs, index, axis,
			minf(plane, back), maxf(plane, back)))
	return result
