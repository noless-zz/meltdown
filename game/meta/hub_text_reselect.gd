class_name HubTextReselect
extends RefCounted

## The Workbench tree's drawing after a move that changes only which node is
## selected (#2509, PRF-1, PRF-2, CRW-2): the window stays where it was, so
## every node and edge stands where the last drawing put it. Working the
## drawing out again (`HubCraftTree.drawing`: every node's place on the face,
## each edge cut at the window's sides, the branch bands) was about a quarter of
## a Workbench row step. This turns the kept drawing into the new one instead:
## the nodes and edges whose selection did not change are the same dictionaries
## as before, so the tree view can tell what to place again by identity
## (`HubTreeView`), and the result equals a fresh drawing. Read only (MP-2).


## Whether `drawn` (a kept tree drawing) can be reselected onto node `chosen`:
## both a node, not a row with no node (`HubTreeCaption.of_row`).
static func can(drawn: Dictionary, chosen: String) -> bool:
	return chosen != "" and not drawn.is_empty() and str((drawn["caption"] as Dictionary).get("id", "")) != ""


## `drawn` with node `chosen` selected, its edges lit, its caption (from
## `captions`, as `HubCraftTree.drawing` takes it) and the row icons of `rows`.
static func reselect(model: HubModel, drawn: Dictionary, rows: Array[Dictionary], chosen: String,
		captions: Dictionary) -> Dictionary:
	var out: Dictionary = drawn.duplicate()
	var nodes: Array[Dictionary] = []
	for node: Dictionary in drawn["nodes"]:
		nodes.append(_with(node, "selected", node["id"] == chosen))
	var edges: Array[Dictionary] = []
	for edge: Dictionary in drawn["edges"]:
		edges.append(_with(edge, "lit", chosen in (edge["ends"] as Array)))
	var icons: Array[Dictionary] = []
	for row: Dictionary in rows:
		icons.append(row.get("icon", {}))
	if not captions.has(chosen):
		captions[chosen] = HubTreeCaption.of(model, chosen)
	out["nodes"] = nodes
	out["edges"] = edges
	out["row_icons"] = icons
	out["caption"] = captions[chosen]
	return out


## `entry` itself when its `key` is `value` already, else a copy with it set.
static func _with(entry: Dictionary, key: String, value: bool) -> Dictionary:
	if bool(entry[key]) == value:
		return entry
	var changed: Dictionary = entry.duplicate()
	changed[key] = value
	return changed
