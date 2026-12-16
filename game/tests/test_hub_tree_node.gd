extends RefCounted

## A Workbench tree node is few meshes, so the Workbench's first drawing in the
## opening walk builds less (#2470, PRF-1, PRF-2, CRW-2): one frame mesh that
## takes the square's or the ring's shape, the locked icon the full one drawn
## smaller, and one selection ring for the whole view. About 15 meshes a node
## before; at most 7 now, whatever icon the tree hangs on it.

const Bench: GDScript = preload("res://tests/test_hub_tree_view.gd")
const Stations: GDScript = preload("res://tests/test_hub_stations.gd")
const MAX_MESHES: int = 7
## The icon groups a tree node can draw (`HubFitBay.ICON_GROUPS`).
const TREE_GROUPS: Array[String] = ["weapon", "utility", "part_family"]
const STATES: Array[String] = [HubTreeView.BUILT, HubTreeView.READY, HubTreeView.LOCKED]
const SIZE_M: float = 0.05


static func _screen() -> Dictionary:
	return {"text_color": Color(0.9, 0.9, 0.9), "frame_color": Color(0.4, 0.8, 1.0),
		"selected_color": Color(1.0, 0.8, 0.2)}


static func _node(icon: Dictionary) -> Node3D:
	return HubTreeNode.build("n", SIZE_M, _screen(), 1, func(across: float) -> HubIcon:
		return HubIcon.new(icon, across, 1))


func test_every_tree_icon_makes_a_node_of_at_most_seven_meshes() -> String:
	var icons: HubIcons = HubIcons.load_file()
	var drawn: Array[Dictionary] = [icons.fallback]
	for group: String in TREE_GROUPS:
		for id: String in icons.ids(group):
			drawn.append(icons.icon(group, id))
	var most: int = 0
	for icon: Dictionary in drawn:
		var spot: Node3D = _node(icon)
		for state: String in STATES:
			HubTreeNode.show_as(spot, state)
			most = maxi(most, HubTreeNode.mesh_count(spot))
		spot.free()
	return "" if most <= MAX_MESHES else "a tree node holds %d meshes, over %d" % [most, MAX_MESHES]


func test_the_drawn_tree_keeps_to_seven_meshes_a_node_and_one_ring() -> String:
	var opened: Array = Bench._on_the_bench()
	var stations: HubStations = opened[1]
	var view: HubTreeView = stations.tree_view(HubCraftTree.STATION)
	var result: String = ""
	for id: String in view.nodes:
		var count: int = HubTreeNode.mesh_count(view.nodes[id])
		if result == "" and count > MAX_MESHES:
			result = "node %s holds %d meshes, over %d" % [id, count, MAX_MESHES]
	var ringed: Array[String] = []
	for id: String in view.nodes:
		var ring: Node3D = view.nodes[id].get_node_or_null(HubTreeNode.SELECTED) as Node3D
		if ring != null and ring.visible:
			ringed.append(id)
	if result == "" and (view.selected_node == "" or ringed != [view.selected_node]):
		result = "the nodes ringed are %s, the selected node %s" % [ringed, view.selected_node]
	Stations._free(stations)
	return result


func test_each_state_takes_its_frame_and_icon_size() -> String:
	var icons: HubIcons = HubIcons.load_file()
	var spot: Node3D = _node(icons.icon("weapon", icons.ids("weapon")[0]))
	var icon: HubIcon = spot.get_node(HubTreeNode.ICON) as HubIcon
	var first: Array[Transform3D] = []
	for part: Node in icon.get_children():
		first.append((part as Node3D).transform)
	var result: String = ""
	# Round the states twice: a resized icon must come back to its own parts.
	for state: String in STATES + STATES + [HubTreeView.BUILT]:
		HubTreeNode.show_as(spot, state)
		var kind: String = HubTreeNode.frame_kind(spot)
		var want: String = {HubTreeView.BUILT: HubTreeFrame.SQUARE_KIND, HubTreeView.READY: HubTreeFrame.ROUND_KIND}.get(state, "")
		var across: float = SIZE_M * (HubTreeView.LOCKED_SCALE if state == HubTreeView.LOCKED else 1.0)
		if result == "" and kind != want:
			result = "%s shows the frame %s, not %s" % [state, kind, want]
		elif result == "" and not is_equal_approx(icon.size_m, across):
			result = "%s draws the icon %.4f across, not %.4f" % [state, icon.size_m, across]
	for index: int in first.size():
		if result == "" and not (icon.get_child(index) as Node3D).transform.is_equal_approx(first[index]):
			result = "after the states the icon's part %d is not where it was made" % index
	spot.free()
	return result


func test_the_square_frame_faces_the_pilot_at_its_old_size() -> String:
	var mesh: ArrayMesh = HubTreeFrame.square_mesh()
	var box: AABB = mesh.get_aabb()
	if not is_equal_approx(box.size.x, 1.0) or not is_equal_approx(box.size.y, 1.0):
		return "the square frame is %s across, not one metre" % box.size
	var points: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for start: int in range(0, points.size(), 3):
		var turn: float = (points[start + 1] - points[start]).cross(points[start + 2] - points[start]).z
		if turn >= 0.0:
			return "triangle %d of the square frame faces away from the pilot" % (start / 3)
	return ""
