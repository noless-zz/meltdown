class_name HubCraftTree
extends HubCraftTreeOrder

## The Workbench station as a drawn tech tree (#1367, CRF-3, CRF-6, CRF-7,
## CRW-2, CMF-8, ARC-4): each upgrade a node with its icon (#1365), an edge
## for each "needs", and three states told apart by shape and frame: built,
## can build now, locked. Laid out from the upgrade files and the hub file's
## `craft_tree` section (`HubTreeLayout`), so a new upgrade file is a new node
## and nothing here changes.
##
## These are rows for `HubText`, one per node in the order `order` walks the
## tree (a node, then what it unlocks, depth first, branch by branch), so the
## stick steps along the edges, and pressing a node goes through the same
## `HubModel.craft` and `Crafting` as the flat panel's Workbench page (MP-2).
## Under the selected node its cost, effect and unlocks show one fact per line
## (`HubCraftRows.details`), each with its icon. The drawing is described here
## as data, so `xr/hub_tree_view.gd` only draws it. The node order and places
## come from the base `HubCraftTreeOrder` (#2119).

## The station that shows the tree (`HubStationPages.STATIONS`).
const STATION: String = "craft"
const BUILT: String = "built"
const READY: String = "ready"
const LOCKED: String = "locked"
## Room the window keeps beyond the outer nodes' centres, in node sizes.
const EDGE_ROOM: float = 0.5
## A window "node" naming a whole branch: a Workbench page (`HubBenchPages`, #1771).
const BRANCH_PREFIX: String = "branch:"

## How many times `layout_of` has worked the tree out, for the tests (#1568).
static var layouts_made: int = 0


## Whether station `station` draws the tree.
static func shows(model: HubModel, station: String) -> bool:
	return station == STATION and model.config.craft_tree.has_tree()


## "built", "ready" (can build now) or "locked".
static func state(model: HubModel, id: String) -> String:
	if model.profile.crafted.has(id):
		return BUILT
	return READY if model.tree.missing(id, model.profile.crafted, model.profile.banked) == "" else LOCKED


## The station's rows: one per node, with its detail rows under it
## (`HubCraftRows.tree_node`). A node in `ahead` (id to its rows, read
## already on an earlier frame by `HubTextKeep.read_ahead`, #2236) is not read again.
static func rows(model: HubModel, ahead: Dictionary = {}) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id: String in order(model):
		out.append_array(ahead[id] if ahead.has(id) else HubCraftRows.tree_node(model, id))
	return out


## Everything about the tree that only a profile change can change (#1568):
## {"order", "placed" (`positions`), "states", "icons" and "branches" by node,
## "needs": [need, id] per edge, "low" and "high": the outer nodes' x, "reach":
## each branch's outer nodes' x (left, right)}. A stick
## step reuses it (`HubText` keeps it until a press or a new opening), so the
## step only moves the selection, the lit edges and the window.
static func layout_of(model: HubModel) -> Dictionary:
	layouts_made += 1
	var ids: Array[String] = order(model)
	var placed: Dictionary[String, Vector2] = positions(model)
	var states: Dictionary[String, String] = {}
	var icons: Dictionary[String, Dictionary] = {}
	var branches: Dictionary[String, String] = {}
	var reach: Dictionary[String, Vector2] = {}
	var low: float = INF
	var high: float = -INF
	for id: String in ids:
		states[id] = state(model, id)
		icons[id] = HubFitBay.upgrade_icon(model, id)
		branches[id] = model.tree.get_upgrade(id).branch
		low = minf(low, placed[id].x)
		high = maxf(high, placed[id].x)
		var ends: Vector2 = reach.get(branches[id], Vector2(INF, -INF))
		reach[branches[id]] = Vector2(minf(ends.x, placed[id].x), maxf(ends.y, placed[id].x))
	var needs: Array[Array] = []
	for upgrade: UpgradeDef in model.tree.upgrades:
		for need: String in upgrade.requires:
			needs.append([need, upgrade.id])
	return {"order": ids, "placed": placed, "states": states, "icons": icons, "branches": branches,
		"needs": needs, "low": low, "high": high, "reach": reach}


## Where the window's middle sits in tree metres, with node `selected` in view,
## or branch `BRANCH_PREFIX` + branch as a whole as far as the tree allows;
## `laid` is the tree's `layout_of`, worked out here when not given.
static func window_middle(model: HubModel, selected: String, laid: Dictionary = {}) -> float:
	var layout: HubTreeLayout = model.config.craft_tree
	if laid.is_empty():
		laid = layout_of(model)
	var placed: Dictionary[String, Vector2] = laid["placed"]
	if placed.is_empty():
		return 0.0
	var low: float = laid["low"]
	var high: float = laid["high"]
	var room: float = layout.node_size_m * EDGE_ROOM
	var half: float = layout.window_m * 0.5
	if high - low + room * 2.0 <= layout.window_m:
		return (low + high) * 0.5
	if selected.begins_with(BRANCH_PREFIX):  # A Workbench page: the whole branch (#1771).
		var ends: Vector2 = Vector2(INF, -INF)
		for id: String in placed:
			if str(laid["branches"][id]) == selected.trim_prefix(BRANCH_PREFIX):
				ends = Vector2(minf(ends.x, placed[id].x), maxf(ends.y, placed[id].x))
		if ends.x <= ends.y:
			return clampf((ends.x + ends.y) * 0.5, low - room + half, high + room - half)
	if not placed.has(selected):
		return low - room + half
	return clampf(placed[selected].x, low - room + half, high + room - half)


## What the station draws for `rows` (its current rows) with `selected` the
## index of the selected one: {"kind": "tree", "nodes": [{"id", "at", "icon",
## "state", "selected", "branch"}] for the nodes inside the window, "edges":
## [{"from", "to", "lit", "ends": the two node ids}] cut at the window's sides, "node_size_m",
## "edge_width_m", "text_floor_m", "row_icons": one icon ({} for none) per row,
## "bands": the branches' places (`HubTreeCaption.bands`), "caption": the
## selected node's (`HubTreeCaption.of`) or row's (`of_row`), #1556}. `at` is metres
## on the screen's face. {} when the hub file draws no tree. The window is
## scrolled to the selected node, or to node `window_on` when one is given
## (`HubText` holds it still while the aim selects, #1710). `laid` is the
## tree's `layout_of` as kept since the last profile change; without one it is
## worked out afresh, and either gives the same drawing (#1568). `captions`
## holds node captions by id as kept since then (`HubTextKeep`, #2405): one
## found there is not worked out again, and one worked out is put there.
static func drawing(model: HubModel, rows: Array[Dictionary], selected: int, window_on: Variant = null,
		laid: Dictionary = {}, captions: Dictionary = {}) -> Dictionary:
	var layout: HubTreeLayout = model.config.craft_tree
	if not layout.has_tree():
		return {}
	if laid.is_empty():
		laid = layout_of(model)
	var chosen: String = selected_node(rows, selected)
	var middle: float = window_middle(model, chosen if window_on == null else str(window_on), laid)
	var placed: Dictionary[String, Vector2] = laid["placed"]  # In tree metres: only what the window shows is moved (#2509).
	var node_icons: Dictionary[String, Dictionary] = laid["icons"]
	var states: Dictionary[String, String] = laid["states"]
	var branches: Dictionary[String, String] = laid["branches"]
	var half: float = layout.window_m * 0.5
	var nodes: Array[Dictionary] = []
	for id: String in laid["order"]:
		var at: Vector2 = Vector2(placed[id].x - middle, placed[id].y)
		if absf(at.x) <= half + 0.0001:
			nodes.append({"id": id, "at": at, "icon": node_icons[id], "state": states[id],
				"selected": id == chosen, "branch": branches[id]})
	var edges: Array[Dictionary] = []
	for pair: Array in laid["needs"]:
		var need: Vector2 = placed[pair[0]]
		var unlocked: Vector2 = placed[pair[1]]
		var cut: Array = _clip(Vector2(need.x - middle, need.y), Vector2(unlocked.x - middle, unlocked.y), half)
		if not cut.is_empty():
			edges.append({"from": cut[0], "to": cut[1], "lit": chosen in pair, "ends": pair})
	var icons: Array[Dictionary] = []
	for row: Dictionary in rows:
		icons.append(row.get("icon", {}))
	var reach: Dictionary[String, Vector2] = {}
	for branch: String in (laid["reach"] as Dictionary):
		var ends: Vector2 = laid["reach"][branch]
		reach[branch] = Vector2(ends.x - middle, ends.y - middle)
	return {"kind": "tree", "nodes": nodes, "edges": edges, "node_size_m": layout.node_size_m,
		"edge_width_m": layout.edge_width_m, "text_floor_m": layout.text_floor_m, "row_icons": icons,
		"bands": HubTreeCaption.bands_of(model, reach, half), "caption": _caption(model, chosen, captions) if chosen != "" else HubTreeCaption.of_row(rows, selected)}


## Node `id`'s caption from `captions`, or worked out and put there.
static func _caption(model: HubModel, id: String, captions: Dictionary) -> Dictionary:
	if not captions.has(id):
		captions[id] = HubTreeCaption.of(model, id)
	return captions[id]


## Every node's place on the face with the window scrolled to `selected`
## (`laid` as for `drawing`).
static func on_face(model: HubModel, selected: String, laid: Dictionary = {}) -> Dictionary[String, Vector2]:
	if laid.is_empty():
		laid = layout_of(model)
	var middle: float = window_middle(model, selected, laid)
	var placed: Dictionary[String, Vector2] = {}
	for id: String in (laid["placed"] as Dictionary):
		placed[id] = Vector2(laid["placed"][id].x - middle, laid["placed"][id].y)
	return placed


## The node of the selected row, or of the node row it is a detail of; "".
static func selected_node(rows: Array[Dictionary], selected: int) -> String:
	if selected < 0 or selected >= rows.size():
		return ""
	return str(rows[selected].get("node", rows[selected].get("detail_of", "")))


## The node drawn nearest `at` (metres on the face) within the pick radius,
## with the window scrolled to `selected` (`laid` as for `drawing`); "".
static func node_at(model: HubModel, selected: String, at: Vector2, laid: Dictionary = {}) -> String:
	var layout: HubTreeLayout = model.config.craft_tree
	var best: String = ""
	var best_miss: float = layout.pick_radius_m
	var placed: Dictionary[String, Vector2] = on_face(model, selected, laid)
	for id: String in placed:
		var miss: float = placed[id].distance_to(at)
		if absf(placed[id].x) <= layout.window_m * 0.5 + 0.0001 and miss <= best_miss:
			best = id
			best_miss = miss
	return best


## Index among the selectable `rows` of node `id`'s row, or -1.
static func selectable_index(rows: Array[Dictionary], id: String) -> int:
	var index: int = 0
	for row: Dictionary in rows:
		if not row["selectable"]:
			continue
		if str(row.get("node", "")) == id:
			return index
		index += 1
	return -1


## The part of the line `a`..`b` with x within -`half`..`half`, or [].
static func _clip(a: Vector2, b: Vector2, half: float) -> Array:
	if (a.x < -half and b.x < -half) or (a.x > half and b.x > half):
		return []
	var from: Vector2 = a
	var to: Vector2 = b
	for edge: float in [-half, half]:
		if (from.x - edge) * (to.x - edge) < 0.0:
			var cut: Vector2 = from.lerp(to, (edge - from.x) / (to.x - from.x))
			if absf(from.x) > half:
				from = cut
			else:
				to = cut
	return [from, to]
