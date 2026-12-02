class_name HubTreeNode
extends RefCounted

## One Workbench tree node with every look it can take, made once (#1568,
## PRF-1, CRF-3, CRW-2): the square frame of a built node, the round frame of
## one that can be built now, the full icon and the smaller one of a locked
## node, and the selection ring. A craft turns nodes from locked to buildable
## to built on the frame its moment starts on; with every state already made,
## that frame and every step after only show, hide and name pieces.
##
## The pieces in use are named "Frame" and "Icon" (a locked node has no
## "Frame"), so the crafting moment and the checks find them by name as
## before; the spare ones carry the names below and stay hidden.

const FRAME: String = "Frame"
const ICON: String = "Icon"
const SELECTED: String = "Selected"
const SQUARE_SPARE: String = "SquareFrame"
const ROUND_SPARE: String = "RoundFrame"
const FULL_SPARE: String = "FullIcon"
const SMALL_SPARE: String = "SmallIcon"
const PIECES: Array[String] = ["square", "ring", "full", "small", "chosen"]


## Node `id`'s spot, its node `size` across, in the screen look `screen`, its
## icon made at a size by `make_icon` (a HubIcon).
static func build(id: String, size: float, screen: Dictionary, layers: int, make_icon: Callable) -> Node3D:
	var ring: HubIcon = HubIcon.new(HubTreeView._ring(screen["frame_color"], 1.0), size * HubTreeView.ROUND, layers)
	ring.position.z = HubTreeView.FRAME_Z_M
	var full: HubIcon = make_icon.call(size)
	var small: HubIcon = make_icon.call(size * HubTreeView.LOCKED_SCALE)
	full.position.z = HubTreeView.ICON_Z_M
	small.position.z = HubTreeView.ICON_Z_M
	var chosen: HubIcon = HubIcon.new(HubTreeView._ring(screen["selected_color"], 1.0), size * HubTreeView.SELECTED_RING, layers)
	chosen.position.z = HubTreeView.FRAME_Z_M * 0.5
	return make(id, square(size * HubTreeView.SQUARE, screen["text_color"], layers), ring, full, small, chosen)


## A square frame `side` across: four bars, so it reads as a shape.
static func square(side: float, color: Color, layers: int) -> Node3D:
	var frame: Node3D = Node3D.new()
	var bar: float = side * HubTreeView.SQUARE_BAR
	var half: float = (side - bar) * 0.5
	for at: Vector2 in [Vector2(0.0, half), Vector2(0.0, -half), Vector2(half, 0.0), Vector2(-half, 0.0)]:
		var long: Vector2 = Vector2(side, bar) if at.y != 0.0 else Vector2(bar, side)
		frame.add_child(HubFlat.box(Vector3(at.x, at.y, HubTreeView.FRAME_Z_M), Vector3(long.x, long.y, HubIcon.THICK_M),
			color, layers))
	return frame


## Node `id`'s spot holding `square` and `ring` (the frames), `full` and
## `small` (the icons) and `chosen` (the selection ring), all hidden.
static func make(id: String, square: Node3D, ring: Node3D, full: Node3D, small: Node3D, chosen: Node3D) -> Node3D:
	var spot: Node3D = Node3D.new()
	spot.name = "Node_%s" % id
	var names: Array[String] = [SQUARE_SPARE, ROUND_SPARE, FULL_SPARE, SMALL_SPARE, SELECTED]
	var pieces: Array[Node3D] = [square, ring, full, small, chosen]
	for index: int in pieces.size():
		pieces[index].name = names[index]
		pieces[index].visible = false
		spot.add_child(pieces[index])
		spot.set_meta(StringName(PIECES[index]), pieces[index])
	return spot


## Shows `spot` as a node in `state` (`HubTreeView.BUILT`, `READY` or
## `LOCKED`), ringed when `selected`, at rest: a crafting moment may have left
## its frame and icon part grown.
static func show_as(spot: Node3D, state: String, selected: bool) -> void:
	var square: Node3D = spot.get_meta(&"square")
	var ring: Node3D = spot.get_meta(&"ring")
	var full: Node3D = spot.get_meta(&"full")
	var small: Node3D = spot.get_meta(&"small")
	var frame: Node3D = null
	match state:
		HubTreeView.BUILT:
			frame = square
		HubTreeView.READY:
			frame = ring
	var icon: Node3D = small if state == HubTreeView.LOCKED else full
	if str(spot.get_meta(&"state", "")) != state:
		# The names are freed first, so the pieces taking them never meet a namesake.
		square.name = SQUARE_SPARE
		ring.name = ROUND_SPARE
		full.name = FULL_SPARE
		small.name = SMALL_SPARE
		if frame != null:
			frame.name = FRAME
		icon.name = ICON
		spot.set_meta(&"state", state)
	for piece: Node3D in [square, ring, full, small]:
		piece.visible = piece == frame or piece == icon
		piece.scale = Vector3.ONE
	(spot.get_meta(&"chosen") as Node3D).visible = selected
