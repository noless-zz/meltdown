class_name HubTreeRenew
extends RefCounted

## Renewing the Workbench tree's kept rows a part at a time after a build
## (#1993, PRF-2, CRF-3, CRW-2). Reading every node's rows and working the
## tree out again took about 19 ms in the build's frame; a build only changes
## node states, held counts and reasons, never how many rows a node has nor
## where it sits, so the rows are renewed node by node in place
## (`HubCraftRows.tree_node`) and the layout keeps its order and places and
## only takes the new states. Reads the model and changes nothing (MP-2).


## The tree node ids among `rows`, as a set.
static func nodes(rows: Array[Dictionary]) -> Dictionary[String, bool]:
	var out: Dictionary[String, bool] = {}
	for row: Dictionary in rows:
		if row.has("node"):
			out[str(row["node"])] = true
	return out


## Those of `ids` on branch `branch`, in the order given.
static func in_branch(model: HubModel, ids: Array, branch: String) -> Array[String]:
	var out: Array[String] = []
	for id: Variant in ids:
		if model.tree.has_upgrade(str(id)) and model.tree.get_upgrade(str(id)).branch == branch:
			out.append(str(id))
	return out


## The branches of `ids`, each once, in the order first met.
static func branches(model: HubModel, ids: Array) -> Array[String]:
	var out: Array[String] = []
	for id: Variant in ids:
		var branch: String = model.tree.get_upgrade(str(id)).branch if model.tree.has_upgrade(str(id)) else ""
		if not out.has(branch):
			out.append(branch)
	return out


## A copy of `rows` with the rows of each node in `ids` read afresh, or null
## when a node's rows changed in number: then the whole set must be read again.
static func spliced(model: HubModel, rows: Array[Dictionary], ids: Array[String]) -> Variant:
	var out: Array[Dictionary] = rows.duplicate()
	var at: int = 0
	var left: int = ids.size()
	while at < out.size() and left > 0:
		if not out[at].has("node") or not ids.has(out[at]["node"]):
			at += 1
			continue
		var id: String = out[at]["node"]
		left -= 1
		var count: int = 1
		while at + count < out.size() and not out[at + count].has("node") and str(out[at + count].get("detail_of", "")) == id:
			count += 1
		var fresh: Array[Dictionary] = HubCraftRows.tree_node(model, id)
		if fresh.size() != count:
			return null
		for i: int in count:
			out[at + i] = fresh[i]
		at += count
	return out


## The node ids of the selectable rows of `rows` within `reach` selectable rows
## of selectable row `row`: every node row a window of `reach` + 1 rows that
## holds the selected one can show (only the selected node's detail rows are
## listed, and they cannot be selected).
static func near(rows: Array[Dictionary], row: int, reach: int) -> Array[String]:
	var out: Array[String] = []
	var index: int = 0
	for entry: Dictionary in rows:
		if not entry["selectable"]:
			continue
		if absi(index - row) <= reach and entry.has("node"):
			out.append(str(entry["node"]))
		index += 1
	return out


## `layout` (`HubCraftTree.layout_of`) with every node's state read afresh;
## the order, places, icons, branches and edges depend on no profile and stay.
static func with_states(model: HubModel, layout: Dictionary) -> Dictionary:
	var out: Dictionary = layout.duplicate()
	var states: Dictionary[String, String] = {}
	for id: String in layout["order"]:
		states[id] = HubCraftTree.state(model, id)
	out["states"] = states
	return out
