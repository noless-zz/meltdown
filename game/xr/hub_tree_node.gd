class_name HubTreeNode
extends RefCounted

## One Workbench tree node with every look it can take, made once (#1568,
## PRF-1, CRF-3, CRW-2): the square frame of a built node, the round frame of
## one that can be built now, the full icon and the smaller one of a locked
## node. A craft turns nodes from locked to buildable to built on the frame its
## moment starts on; with every state already made, that frame and every step
## after only show, hide, reshape and resize pieces.
##
## Since #2470 a node is few meshes, so the Workbench's first drawing in the
## opening walk builds less: the two frames are one mesh that takes the
## square's or the ring's shape (`HubTreeFrame`), the locked icon is the full
## one drawn smaller, and the selection ring is one piece the view moves to the
## selected node (`chosen_ring`, `choose`).
##
## The pieces in use are named "Frame" and "Icon" (a locked node has no
## "Frame"), so the crafting moment and the checks find them by name as
## before; a locked node's frame carries the spare name and stays hidden.

const FRAME: String = "Frame"
const ICON: String = "Icon"
const SELECTED: String = "Selected"
const FRAME_SPARE: String = "SpareFrame"


## Node `id`'s spot, its node `size` across, in the screen look `screen`, its
## icon made at a size by `make_icon` (a HubIcon).
static func build(id: String, size: float, screen: Dictionary, layers: int, make_icon: Callable) -> Node3D:
	var spot: Node3D = Node3D.new()
	spot.name = "Node_%s" % id
	var frame: HubTreeFrame = HubTreeFrame.new(size, screen["text_color"], screen["frame_color"], layers)
	frame.name = FRAME_SPARE
	frame.visible = false
	spot.add_child(frame)
	var icon: HubIcon = make_icon.call(size)
	icon.name = ICON
	icon.position.z = HubTreeView.ICON_Z_M
	icon.visible = false
	spot.add_child(icon)
	var full: Array[Transform3D] = []
	for part: Node in icon.get_children():
		full.append((part as Node3D).transform)
	spot.set_meta(&"frame", frame)
	spot.set_meta(&"icon", icon)
	spot.set_meta(&"full", full)
	return spot


## Shows `spot` as a node in `state` (`HubTreeView.BUILT`, `READY` or
## `LOCKED`) at rest: a crafting moment may have left its frame and icon part
## grown. The selection ring is the view's (`choose`).
static func show_as(spot: Node3D, state: String) -> void:
	var frame: HubTreeFrame = spot.get_meta(&"frame")
	var icon: HubIcon = spot.get_meta(&"icon")
	var locked: bool = state == HubTreeView.LOCKED
	if str(spot.get_meta(&"state", "")) != state:
		if not locked:
			frame.shape_as(state)
		frame.name = FRAME_SPARE if locked else FRAME
		_resize(icon, spot.get_meta(&"full"), frame.size_m * (HubTreeView.LOCKED_SCALE if locked else 1.0), frame.size_m)
		spot.set_meta(&"state", state)
	frame.visible = not locked
	frame.scale = Vector3.ONE
	icon.visible = true
	icon.scale = Vector3.ONE


## The selection ring the view hangs on its selected node: one for the view,
## a unit ring in the screen's selected colour (`choose` sizes it).
static func chosen_ring(screen: Dictionary, layers: int) -> HubIcon:
	var ring: HubIcon = HubIcon.new(HubTreeView._ring(screen["selected_color"], 1.0), 1.0, layers)
	ring.name = SELECTED
	ring.position.z = HubTreeView.FRAME_Z_M * 0.5
	return ring


## Hangs `ring` (`chosen_ring`) on `spot`, a node `size` across, or parks it
## hidden under `park` when `spot` is null.
static func choose(ring: Node3D, spot: Node3D, size: float, park: Node3D) -> void:
	var holder: Node3D = spot if spot != null else park
	if ring.get_parent() != holder:
		if ring.get_parent() != null:
			ring.get_parent().remove_child(ring)
		holder.add_child(ring)
	ring.visible = spot != null
	var across: float = size * HubTreeView.SELECTED_RING
	ring.scale = Vector3(across, across, 1.0)


## Which frame `spot` shows: `HubTreeFrame.SQUARE_KIND`, `ROUND_KIND`, or "" for none.
static func frame_kind(spot: Node3D) -> String:
	var frame: HubTreeFrame = spot.get_node_or_null(FRAME) as HubTreeFrame
	return frame.kind() if frame != null else ""


## How many meshes `spot` holds, the view's selection ring aside.
static func mesh_count(spot: Node3D) -> int:
	var ring: Node = spot.get_node_or_null(SELECTED)
	var found: int = 0
	for each: Node in spot.find_children("*", "MeshInstance3D", true, false):
		if ring == null or not ring.is_ancestor_of(each):
			found += 1
	return found


## Draws `icon`, made `full_size` across with its parts at `full`, `size`
## across. From the parts as made, so going back and forth never drifts.
static func _resize(icon: HubIcon, full: Array[Transform3D], size: float, full_size: float) -> void:
	var share: float = size / full_size
	var parts: Array[Node] = icon.get_children()
	for index: int in parts.size():
		var at: Transform3D = full[index]
		at.basis = Basis.from_scale(Vector3(share, share, 1.0)) * at.basis
		at.origin = Vector3(at.origin.x * share, at.origin.y * share, at.origin.z)
		(parts[index] as Node3D).transform = at
	icon.size_m = size
