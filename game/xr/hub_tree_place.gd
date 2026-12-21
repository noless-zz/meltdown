class_name HubTreePlace
extends RefCounted

## Places the Workbench tree's kept pieces for `HubTreeView` (#1537, #1568,
## CRW-2, CMF-8): its nodes, the bars of its edges and the icons beside the
## screen's detail rows, each the piece kept for its key or a new one. Split
## from `HubTreeView` to keep that file short (#2716); the code moved as it
## was, `self` become `view`. It reads drawings only and writes no simulation
## state (MP-2).


## Places node `node`: the piece kept for its id and icon, or a new one,
## shown in its state and selection (#1568).
static func place_node(view: HubTreeView, node: Dictionary, size: float) -> void:
	var id: String = node["id"]
	var key: String = node_key(view, node, size)
	var spot: Node3D = view._kept.take(key)
	var made: bool = spot == null
	if made:
		spot = view._kept.keep(key, build(view, node, size))
	HubTreeNode.show_as(spot, node["state"])
	spot.position = Vector3((node["at"] as Vector2).x, (node["at"] as Vector2).y, 0.0)
	if made:  # Shaped and placed first: changes to a node in the tree each tell the renderer.
		view._drawn.add_child(spot)
	if node["selected"]:
		view.selected_node = id
	view.nodes[id] = spot
	view.states[id] = node["state"]


static func node_key(view: HubTreeView, node: Dictionary, size: float) -> String:
	return HubTreeReselect.node_key(view._keys, node, size)


static func build(view: HubTreeView, node: Dictionary, size: float) -> Node3D:
	var icon: Dictionary = node["icon"]
	return HubTreeNode.build(node["id"], size, view._screen, view._layers, func(across: float) -> HubIcon:
		return view._icon(icon, across))


static func place_edge(view: HubTreeView, from: Vector2, to: Vector2, width: float, lit: bool) -> void:
	var length: float = from.distance_to(to)
	if length < 0.0001:
		return
	var middle: Vector2 = (from + to) * 0.5
	var color: Color = edge_color(view._screen, lit)
	var bar: MeshInstance3D = view._kept.take("edge") as MeshInstance3D
	if bar == null:  # Edges are all one bar; the drawing turns, stretches and colours it.
		bar = view._kept.keep("edge", HubFlat.box(Vector3.ZERO, Vector3.ONE, color, view._layers)) as MeshInstance3D
		bar.name = "Edge%d" % view.edge_count
		view._drawn.add_child(bar)
	bar.material_override = HubFlat.material(color)
	view._bars.append(bar)
	var turned: Basis = Basis(Vector3.BACK, (to - from).angle())  # Set at once: each part set alone moves the bar again.
	bar.transform = Transform3D(turned.scaled_local(Vector3(length, width, HubIcon.THICK_M)), Vector3(middle.x, middle.y, HubTreeView.EDGE_Z_M))
	view.edge_count += 1
	view.lit_edges += 1 if lit else 0


static func edge_color(screen: Dictionary, lit: bool) -> Color:
	return screen["selected_color"] if lit else (screen["text_color"] as Color).darkened(0.45)


## Places the icons `icons` (the drawing's `row_icons`) beside `shown`, the
## screen's row lines of a window starting at row `first`, on a face of `face` metres.
static func place_row_icons(view: HubTreeView, icons: Array, shown: Array[Dictionary], first: int, face: Vector2) -> void:
	var row_size: float = minf(view._icons.numbers["size_m"], float(view._screen["row_step_m"]) * 0.8)
	for line: Dictionary in shown:
		var index: int = first + int(line["row"])
		if index < icons.size() and not (icons[index] as Dictionary).is_empty():
			var key: String = "row|%s|%s" % [icons[index], row_size]
			var drawn: HubIcon = view._kept.take(key) as HubIcon
			if drawn == null:
				drawn = view._kept.keep(key, view._icon(icons[index], row_size)) as HubIcon
				drawn.set_meta(&"icon", icons[index])
				view.add_child(drawn)
			drawn.position = Vector3(-face.x * 0.5 + HubStationScreen.MARGIN_M + row_size * 0.5, line["y"], HubTreeView.ICON_Z_M)
			view.row_icons.append(drawn)
