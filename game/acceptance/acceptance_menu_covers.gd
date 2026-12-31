class_name AcceptanceMenuCovers
extends RefCounted

## Whether anything in sight still draws over the open menu's plate from behind it
## (#1548, #3302, CRW-2, CMF-8, DEV-6): one judge for the shaft choice, the end screens
## and the base. It walks the whole scene and takes a label's own box once that is
## drawn, so it does not ask `DevMenuCover` what it knows of or how wide words are.


## The first node in sight that falls behind the plate and is drawn over it, or "".
static func problem(menu: DevMenu) -> String:
	var top: Node = DevMenuCover.top_of(menu)
	var rig: Node3D = menu.get_parent() as Node3D
	var eye: Vector3 = (HubScreenMeasure.in_space_of(rig, top) * menu.eye()).origin
	var plate: Transform3D = HubScreenMeasure.in_space_of(menu.plate(), top)
	for child: Node in top.find_children("*", "GeometryInstance3D", true, false):
		var node: GeometryInstance3D = child as GeometryInstance3D
		if node.layers == 0 or menu.is_ancestor_of(node) or not HubScreenMeasure.shown_under(node, top) \
				or not DevMenuCover.draws_over(node):
			continue
		var words: String = (node as Label3D).text if node is Label3D else ""
		if node is Label3D and words == "":
			continue
		if DevMenuCover.falls_behind(eye, plate, DevMenuCover.corners_in(node, top, _box(node))):
			return "%s%s falls behind the menu's plate and still draws over it" % [_path(node, top),
				" \"%s\"" % words if words != "" else ""]
	return ""


static func _box(node: GeometryInstance3D) -> AABB:
	var own: AABB = node.get_aabb()
	return DevMenuCoverBox.of_words(node as Label3D) if node is Label3D and own.size == Vector3.ZERO else own


## `Node.get_path` for a scene that is in no tree.
static func _path(node: Node, top: Node) -> String:
	return str(top.get_path_to(node))
