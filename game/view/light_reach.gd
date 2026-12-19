class_name LightReach
extends RefCounted

## How many dynamic lights each wall piece of a level pays for (#2622, GFX-4,
## PRF-2). The renderer lights a mesh with every light whose range box touches
## the mesh's box, and works each of them out on every pixel of that mesh,
## whether the light reaches the pixel or not (#2377). So a long wall piece can
## pay for lights that only reach its far end, or none of it.
##
## A wall piece is one box's `Walls` mesh (`LevelView.walls_of`): the walls and
## frames of one room or tunnel, drawn in one call. The lights are the caller's:
## a level's own (`SceneLights`, the reactor's), or every light of a frame. A
## hidden light is not counted, nor one the `LightBudget` holds dark (#2634); any
## other shown one is, even at zero energy, since the renderer still works it
## out (measured for #2622). A light whose cull mask leaves the piece's layer out
## is not: the cockpit's lamp on every wall (#2621).
##
## `LevelView` does not cut its walls along light ranges, as `TestTunnel` does:
## the only light a generated mine has of its own is the reactor's, and every
## other one moves with a ship, a shot or a flare, so no cut could follow it.
## `test_light_reach.gd` fails if the mines get lights enough to need a cut.
## Reads the scene and changes nothing (MP-2).

## The most of a level's own lights a wall piece may take before the walls
## need cutting along the light ranges (#2377, #2622).
const MAX_LEVEL_LIGHTS_PER_PIECE: int = 2


## The box the renderer pairs `light` by, in the space above its parents: the
## engine's own box round its range (a cube for an omni light, a box round the
## cone for a spot), turned with the light and squared up to the axes.
static func range_box(light: Light3D) -> AABB:
	return _placed(light) * light.get_aabb()


## The box the renderer pairs the mesh `piece` by, in the same space.
static func piece_box(piece: MeshInstance3D) -> AABB:
	return _placed(piece) * piece.get_aabb()


## True when the boxes overlap or only touch. Counting a shared face is
## stricter than the renderer may be, so a count is never too low.
static func touches(a: AABB, b: AABB) -> bool:
	for axis: int in 3:
		if a.position[axis] > b.end[axis] or b.position[axis] > a.end[axis]:
			return false
	return true


## For each box of `view`, how many of the shown `lights` its wall piece pays
## for; -1 for a box that draws no walls, so it is not taken for an unlit piece.
static func lights_per_piece(view: LevelView, lights: Array[Light3D]) -> PackedInt32Array:
	var light_boxes: Array[AABB] = []
	var masks: PackedInt64Array = PackedInt64Array()
	for light: Light3D in lights:
		if LightBudgetDraw.drawn(light):
			light_boxes.append(range_box(light))
			masks.append(light.light_cull_mask)
	var counts: PackedInt32Array = PackedInt32Array()
	for index: int in view.box_count():
		var piece: MeshInstance3D = view.walls_of(index)
		if piece == null or piece.mesh == null:
			counts.append(-1)
			continue
		var box: AABB = piece_box(piece)
		var count: int = 0
		for i: int in light_boxes.size():
			if masks[i] & piece.layers != 0 and touches(light_boxes[i], box):
				count += 1
		counts.append(count)
	return counts


static func _placed(node: Node3D) -> Transform3D:
	var at: Transform3D = node.transform
	var parent: Node = node.get_parent()
	while parent is Node3D:
		at = (parent as Node3D).transform * at
		parent = parent.get_parent()
	return at
