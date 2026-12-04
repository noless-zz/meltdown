class_name HubTreeRay
extends RefCounted

## Where the aim's ray meets the Workbench's face (#1367, #1771, CMF-8), split
## from `HubTreeView` to keep that file short (#1818). Only geometry: a ray in
## the space of an ancestor node meets the plane z = 0 of a node under it. It
## reads no comfort setting (ARC-3) and changes nothing it is given.

## A ray this close to running along the face never meets it.
const PARALLEL: float = 0.000001


## Where a ray from `origin` along `direction` (both in the space of
## `ancestor`) meets the plane z = 0 of `node`, in `node`'s space, or null when
## it runs along or away from it.
static func meet(node: Node3D, origin: Vector3, direction: Vector3, ancestor: Node) -> Variant:
	var to_node: Transform3D = HubScreenMeasure.in_space_of(node, ancestor).affine_inverse()
	var from: Vector3 = to_node * origin
	var along: Vector3 = to_node.basis * direction
	if absf(along.z) < PARALLEL:
		return null
	var distance: float = -from.z / along.z
	if distance <= 0.0:
		return null
	return from + along * distance


## The tile of `shown` (item id to tile, on `board`) the ray falls on, or "".
static func tile_at(board: HubBoardView, shown: Dictionary[String, Node3D], origin: Vector3, direction: Vector3,
		ancestor: Node) -> String:
	if shown.is_empty():
		return ""
	var hit: Variant = meet(board, origin, direction, ancestor)
	if hit == null:
		return ""
	var at_board: Vector3 = hit
	var half: Vector2 = board.tile_size_m * 0.5
	for id: String in shown:
		var at: Vector3 = shown[id].position
		if absf(at_board.x - at.x) <= half.x and absf(at_board.y - at.y) <= half.y:
			return id
	return ""
