class_name HubTreeView
extends Node3D

## The Workbench's tech tree on its station screen (#1367, CRF-3, CRF-6,
## CRW-2, CMF-8): each upgrade its icon (#1365), a thin line for each "needs",
## and the three states told apart by shape, not colour alone: a built node
## sits in a square frame, one that can be built now in a round one, and a
## locked one is drawn smaller with no frame. The selected node gets a wider
## ring in the selected colour and its edges are lit. The rows under it (cost,
## effect, unlocks) get their icons at the face's left edge.
##
## It draws the hub text's `drawing()` data and nothing else: it reads no profile,
## writes no simulation state (MP-2) and reads no comfort setting (ARC-3). The
## tree pans inside the screen when it is wider than the window; the pilot's
## view never moves (CMF-8). Hung on the station's `HubStationScreen`, so it
## comes forward and grows with the words.
##
## A drawing that shows a node built that the last drawing showed buildable
## plays the crafting moment over it (`HubCraftMoment`, #1402): the cost rows'
## component icons fly in, the node fills, and the nodes it unlocked glow up. When
## it starts and what flies: `HubCraftCue`. The aim's ray on the face: `HubTreeRay`.
##
## The Workbench's Parts Locker face (#1413) is drawn here too, as a drawing
## with no nodes and a `board` of component tiles for its `HubBoardView`.
##
## Nodes, edges and row icons are made once and kept (`HubKept`, #1537): a
## stick step only shows, hides and places them, so it costs no frame. Since
## #1568 a node holds all three of its states (`HubTreeNode`) and the moment
## keeps its pieces, so a craft makes nothing either.
##
## With nodes to draw, the tree fills the face (`HubTreePicture`, #1556): branch
## bands behind it and the screen's rows of words quiet. Since #1647 it fills
## the station template's picture side, the nodes moved by the picture's
## `offset_x`, and the selected node's card stands in the template's card box;
## the card's need icons are then the row icons.

const NODE_NAME: String = "TreeView"
## The node states the drawing names (the hub text's; `xr/` names no meta class).
const BUILT: String = "built"
const READY: String = "ready"
const LOCKED: String = "locked"
## In front of the face like the words: edges, then frames, then icons.
const EDGE_Z_M: float = 0.0012
const FRAME_Z_M: float = 0.0018
const ICON_Z_M: float = 0.0025
## Sizes against a node's: a locked icon, the square frame's side and bar,
## the round frame, the selection ring (one for the view, `HubTreeNode.choose`).
const LOCKED_SCALE: float = 0.68
const SQUARE: float = 1.3
const SQUARE_BAR: float = 0.12
const ROUND: float = 1.35
const SELECTED_RING: float = 1.75

## Node id to the node drawn for it.
var nodes: Dictionary[String, Node3D] = {}
## Node id to its state as drawn ("built", "ready", "locked").
var states: Dictionary[String, String] = {}
## The node ringed as selected, or "".
var selected_node: String = ""
## Edges drawn, and how many of them are lit.
var edge_count: int = 0
var lit_edges: int = 0
## Icons drawn beside detail rows.
var row_icons: Array[HubIcon] = []
## The crafting moment over the tree (#1402).
var moment: HubCraftMoment
## Draws the Parts Locker's component tiles.
var board: HubBoardView
## False draws every change at rest at once, with no moment (for tests).
var moments_enabled: bool = true
## The bands and caption that make the tree the screen's picture (#1556).
var picture: HubTreePicture
## Nodes placed and edges coloured again by the last drawing (#2509, `HubTreeReselect`).
var placed: int = 0
var recoloured: int = 0

var _icons: HubIcons
var _screen: Dictionary
var _layers: int
var _drawn: Node3D
var _kept: HubKept = HubKept.new()
## The one selection ring, hung on the selected node (#2470).
var _chosen: HubIcon
## The drawing shown last and its edges' bars, in order (#2509).
var _last: Dictionary = {}
var _bars: Array[MeshInstance3D] = []
## Node id to [icon, size, key] (`HubTreeReselect.node_key`).
var _keys: Dictionary = {}


func _init(icons: HubIcons, screen: Dictionary, layers: int = 1) -> void:
	name = NODE_NAME
	_icons = icons
	_screen = screen
	_layers = layers
	_drawn = Node3D.new()
	_drawn.name = "Tree"
	add_child(_drawn)
	picture = HubTreePicture.new(icons, screen, layers)
	add_child(picture)
	moment = HubCraftMoment.new(screen, LOCKED_SCALE)
	add_child(moment)
	moment.prepare(layers)
	board = HubBoardView.new(icons, screen, layers)
	board.visible = false
	add_child(board)


func _process(delta: float) -> void:
	ViewPartTimes.begin()
	advance(delta)
	ViewPartTimes.lap(&"hub_tree")


## Moves the crafting moment `seconds` on; once hidden it ends at once.
func advance(seconds: float) -> void:
	moment.advance(seconds if visible else INF, nodes)


## Draws `drawing` (the hub text's `drawing()`) on a face of `face` metres, with
## `shown` the screen's row lines (`HubStationScreen.shown_rows`) of a window
## starting at row `first`. A move that only changes the selection places no
## node again (`HubTreeReselect`, #2509).
func show_drawing(drawing: Dictionary, shown: Array[Dictionary], first: int, face: Vector2) -> void:
	if visible and HubTreeReselect.only_selection(_last, drawing, picture.visible):
		HubTreeReselect.show(self, drawing, face)
		return
	var before: Dictionary[String, String] = {}
	if visible:  # A view shown again after the hub closed starts afresh.
		before.assign(states)
	var spent: Array[Dictionary] = HubCraftCue.component_icons(row_icons)
	visible = true
	_begin()
	var size: float = drawing.get("node_size_m", 0.0)
	for edge: Dictionary in drawing.get("edges", []):
		_edge(edge["from"], edge["to"], drawing["edge_width_m"], edge["lit"])
	for node: Dictionary in drawing.get("nodes", []):
		_node(node, size)
	placed = nodes.size()
	_choose(size)
	moment.reserve_glows(nodes.size())  # Every node a craft could unlock in view.
	var tiles: Dictionary = drawing.get("board", {})
	board.visible = not tiles.is_empty()
	if board.visible:
		board.show_drawing(tiles, shown, first, face)
	picture.fit(drawing, face)
	_drawn.position.x = picture.offset_x if picture.visible else 0.0
	moment.position.x = _drawn.position.x
	if picture.visible:
		HubTreeReselect.quiet_words(self)
		row_icons.assign(picture.card.cost_icons)
		shown = []
	var icons: Array = drawing["row_icons"]
	var row_size: float = minf(_icons.numbers["size_m"], float(_screen["row_step_m"]) * 0.8)
	for line: Dictionary in shown:
		var index: int = first + int(line["row"])
		if index < icons.size() and not (icons[index] as Dictionary).is_empty():
			var key: String = "row|%s|%s" % [icons[index], row_size]
			var drawn: HubIcon = _kept.take(key) as HubIcon
			if drawn == null:
				drawn = _kept.keep(key, _icon(icons[index], row_size)) as HubIcon
				drawn.set_meta(&"icon", icons[index])
				add_child(drawn)
			drawn.position = Vector3(-face.x * 0.5 + HubStationScreen.MARGIN_M + row_size * 0.5, line["y"], ICON_Z_M)
			row_icons.append(drawn)
	HubCraftCue.reserve(moment, row_icons, _icon)
	_kept.end()
	if moments_enabled:  # The moment itself: `HubCraftCue.start`.
		HubCraftCue.start(moment, before, states, spent, size, _layers, _icon)
	moment.apply(nodes)
	_last = drawing


## Whether the aim can pick here now: a node, or a Parts Locker tile (#1771).
func can_point() -> bool:
	return visible and (not nodes.is_empty() or not tiles().is_empty())


## The Parts Locker's tiles drawn now, by item id; none on the tree.
func tiles() -> Dictionary[String, Node3D]:
	var none: Dictionary[String, Node3D] = {}
	return board.items if board.visible and board.tile_size_m != Vector2.ZERO else none


## The Parts Locker tile a ray from `origin` along `direction` (in the space
## of `ancestor`) falls on, or "": only the pointer picks a tile (#1771).
func tile_at(origin: Vector3, direction: Vector3, ancestor: Node) -> String:
	return HubTreeRay.tile_at(board, tiles(), origin, direction, ancestor)


## Where a ray from `origin` along `direction` (both in the space of
## `ancestor`, which holds this view) meets the face's plane, in the face's
## metres, or null when it runs along or away from it (`HubTreeRay.meet`).
func point_on(origin: Vector3, direction: Vector3, ancestor: Node) -> Variant:
	var hit: Variant = HubTreeRay.meet(_drawn, origin, direction, ancestor)
	return null if hit == null else Vector2((hit as Vector3).x, (hit as Vector3).y)


## Places node `node`: the piece kept for its id and icon, or a new one,
## shown in its state and selection (#1568).
func _node(node: Dictionary, size: float) -> void:
	var id: String = node["id"]
	var key: String = _node_key(node, size)
	var spot: Node3D = _kept.take(key)
	var made: bool = spot == null
	if made:
		spot = _kept.keep(key, _build(node, size))
	HubTreeNode.show_as(spot, node["state"])
	spot.position = Vector3((node["at"] as Vector2).x, (node["at"] as Vector2).y, 0.0)
	if made:  # Shaped and placed first: changes to a node in the tree each tell the renderer.
		_drawn.add_child(spot)
	if node["selected"]:
		selected_node = id
	nodes[id] = spot
	states[id] = node["state"]


## Makes and keeps, hidden, the nodes `drawing` will place, so its drawing
## only places them: the opening walk's step before the Workbench's first
## drawing (`HubStationKeep`, #2470).
func make_ahead(drawing: Dictionary) -> void:
	var size: float = drawing.get("node_size_m", 0.0)
	_kept.begin()
	for node: Dictionary in drawing.get("nodes", []):
		if _kept.take(_node_key(node, size)) == null:
			_drawn.add_child(_kept.keep(_node_key(node, size), _build(node, size)))
	_kept.end()


func _node_key(node: Dictionary, size: float) -> String:
	return HubTreeReselect.node_key(_keys, node, size)


func _build(node: Dictionary, size: float) -> Node3D:
	var icon: Dictionary = node["icon"]
	return HubTreeNode.build(node["id"], size, _screen, _layers, func(across: float) -> HubIcon:
		return _icon(icon, across))


func _edge(from: Vector2, to: Vector2, width: float, lit: bool) -> void:
	var length: float = from.distance_to(to)
	if length < 0.0001:
		return
	var middle: Vector2 = (from + to) * 0.5
	var color: Color = _edge_color(lit)
	var bar: MeshInstance3D = _kept.take("edge") as MeshInstance3D
	if bar == null:  # Edges are all one bar; the drawing turns, stretches and colours it.
		bar = _kept.keep("edge", HubFlat.box(Vector3.ZERO, Vector3.ONE, color, _layers)) as MeshInstance3D
		bar.name = "Edge%d" % edge_count
		_drawn.add_child(bar)
	bar.material_override = HubFlat.material(color)
	_bars.append(bar)
	var turned: Basis = Basis(Vector3.BACK, (to - from).angle())  # Set at once: each part set alone moves the bar again.
	bar.transform = Transform3D(turned.scaled_local(Vector3(length, width, HubIcon.THICK_M)), Vector3(middle.x, middle.y, EDGE_Z_M))
	edge_count += 1
	lit_edges += 1 if lit else 0


## Frees the pieces no drawing used since the last call (`HubKept.forget_unseen`).
func forget_unseen() -> int:
	_last = {}  # What it placed may be freed: the next drawing places afresh.
	return _kept.forget_unseen() + board.forget_unseen()


func kept_count() -> int:
	return _kept.count() + board.kept_count()


## Starts a drawing: nothing is shown yet, every kept piece may be taken again.
func _begin() -> void:
	_kept.begin()
	nodes.clear()
	states.clear()
	row_icons.clear()
	selected_node = ""
	edge_count = 0
	lit_edges = 0
	_bars.clear()
	_last = {}


func _edge_color(lit: bool) -> Color:
	return _screen["selected_color"] if lit else (_screen["text_color"] as Color).darkened(0.45)


## Hangs the selection ring on the selected node, or parks it hidden.
func _choose(size: float) -> void:
	if _chosen != null or selected_node != "":
		if _chosen == null:
			_chosen = HubTreeNode.chosen_ring(_screen, _layers)
		HubTreeNode.choose(_chosen, nodes.get(selected_node, null), size, _drawn)



func _icon(icon: Dictionary, size: float) -> HubIcon:
	if icon.is_empty():
		return HubIcon.new(_icons.fallback, size, _layers)
	return HubIcon.new(_icons.icon(str(icon["group"]), str(icon["id"])), size, _layers)


## An icon description of a single ring, in `HubIconParts`' parsed form.
static func _ring(color: Color, across: float) -> Dictionary:
	return {"color": color, "parts": [{"shape": "ring", "size": Vector2(across, across), "at": Vector2.ZERO,
		"turn_deg": 0.0, "color": color}]}
