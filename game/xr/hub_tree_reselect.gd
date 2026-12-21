class_name HubTreeReselect
extends RefCounted

## Tells a Workbench tree drawing that differs from the last one only in its
## selection (#2509, PRF-1, PRF-2, CRW-2): the same nodes in the same places
## and states, the same edges, only which node is selected and which edges are
## lit changed. `HubTreeView` then moves its ring and colours the changed edges
## instead of placing every node and edge again, which was about a tenth of a
## Workbench row step. A reselected drawing (`HubTextReselect`) shares every
## entry that did not change, so most are told apart by identity alone. Split
## from `HubTreeView` to keep that file short; it reads drawings only.


## Whether `drawing` is the filled tree and differs from `last` (the drawing
## shown before, {} for none) only in selection; `filled` says whether the
## view's picture filled the face for `last`.
static func only_selection(last: Dictionary, drawing: Dictionary, filled: bool) -> bool:
	if last.is_empty() or not filled or not HubTreePicture.fills(drawing) \
			or drawing["node_size_m"] != last["node_size_m"] or drawing["edge_width_m"] != last["edge_width_m"]:
		return false
	var old_nodes: Array = last["nodes"]
	var new_nodes: Array = drawing["nodes"]
	var old_edges: Array = last["edges"]
	var new_edges: Array = drawing["edges"]
	if old_nodes.size() != new_nodes.size() or old_edges.size() != new_edges.size():
		return false
	for i: int in new_nodes.size():
		if not is_same(old_nodes[i], new_nodes[i]) and not _same_node(old_nodes[i], new_nodes[i]):
			return false
	for i: int in new_edges.size():
		var was: Dictionary = old_edges[i]
		var now: Dictionary = new_edges[i]
		if not is_same(was, now) and (was["from"] != now["from"] or was["to"] != now["to"]):
			return false
	return true


## Shows on `view` `drawing`, which differs from the one it showed last only
## in its selection (`only_selection`): the ring moves, the edges whose light
## changed are coloured again and the card shows the new caption. No node is
## placed, and no state changed, so no crafting moment starts.
static func show(view: HubTreeView, drawing: Dictionary, face: Vector2) -> void:
	view.selected_node = ""
	for node: Dictionary in drawing["nodes"]:
		if node["selected"]:
			view.selected_node = node["id"]
	view.placed = 0
	view.recoloured = 0
	var old_edges: Array = view._last["edges"]
	var new_edges: Array = drawing["edges"]
	for i: int in new_edges.size():
		var lit: bool = new_edges[i]["lit"]
		if lit != bool(old_edges[i]["lit"]):
			view._bars[i].material_override = HubFlat.material(HubTreePlace.edge_color(view._screen, lit))
			view.lit_edges += 1 if lit else -1
			view.recoloured += 1
	view._choose(drawing["node_size_m"])
	view.picture.fit(drawing, face)
	quiet_words(view)
	view.row_icons.assign(view.picture.card.cost_icons)
	HubCraftCue.reserve(view.moment, view.row_icons, view._icon)
	view.moment.apply(view.nodes)
	view._last = drawing


static func _same_node(was: Dictionary, now: Dictionary) -> bool:
	return was["id"] == now["id"] and was["at"] == now["at"] and was["state"] == now["state"] \
		and was["icon"] == now["icon"]


## Quiets the rows of words on the screen `view` hangs on: the tree is the picture.
static func quiet_words(view: HubTreeView) -> void:
	var words: HubStationScreen = view.get_parent() as HubStationScreen
	if words != null:
		words.quiet_rows()


## Tree node `node`'s key for the view's kept pieces at `size`, through
## `keys` (node id to [icon, size, key]): writing the icon dictionary out was
## dear on every placing, so the key is kept while the drawing hands over the
## same icon, the tree layout's (#2509).
static func node_key(keys: Dictionary, node: Dictionary, size: float) -> String:
	var known: Array = keys.get(node["id"], [])
	if known.is_empty() or not is_same(known[0], node["icon"]) or known[1] != size:
		known = [node["icon"], size, "node|%s|%s|%s" % [node["id"], node["icon"], size]]
		keys[node["id"]] = known
	return known[2]
