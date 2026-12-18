class_name HubKeepRenew
extends RefCounted

## What a build from the Workbench's tree face reads again in `HubTextKeep`
## (#1993, PRF-2), moved out of it so that file stays under the size limit
## (#2488). The renewal is its own part: the keep's other functions read a set
## when asked, these renew sets a build made stale, in its frame or one a frame
## after. The state stays in the keep (`stale_nodes`, `_queue`, the kept sets),
## so `forget` still drops all of it; these functions only work on it.


## After upgrade `built` was built from the Workbench's tree face (#1993,
## PRF-2): renews the rows of `built`'s branch, the page shown, and the
## layout's node states; drops every other set kept and queues it for
## `renew_next`. False, having forgotten everything, when the tree's rows were
## not kept or a node's rows changed in number.
static func after_build(keep: HubTextKeep, model: HubModel, built: String) -> bool:
	if not keep._rows.has(HubTextKeep.TREE_KEY) or not model.tree.has_upgrade(built):
		keep.forget()
		return false
	keep.reads.clear()
	keep._queue.clear()
	keep._drop_drawn()  # What is held and built changed every caption.
	keep._drop_ahead()  # Read before the build.
	if keep._pages != null:
		keep._pages = null  # The Locker's tile lines follow what is held.
		keep._queue.append(["pages"])
	var dropped: Array[Array] = []
	for page: String in keep._page_rows.keys():
		dropped.append(["page", page])  # The pages count what is held and built too (#2584).
	keep._page_rows.clear()
	for wanted: String in keep._rows.keys():
		if wanted != HubTextKeep.TREE_KEY:
			keep._rows.erase(wanted)
			dropped.append(["rows", wanted])
	if not keep._layout.is_empty():
		keep._layout = HubTreeRenew.with_states(model, keep._layout)
		keep.reads.append("states")
	keep.stale_nodes = HubTreeRenew.nodes(keep._rows[HubTextKeep.TREE_KEY])
	if not renew_nodes(keep, model, HubTreeRenew.in_branch(model, keep.stale_nodes.keys(), model.tree.get_upgrade(built).branch)):
		keep.forget()
		return false
	for other: String in HubTreeRenew.branches(model, keep.stale_nodes.keys()):
		keep._queue.append(["branch", other])
	keep._queue.append_array(dropped)
	return true


## Reads tree nodes `ids`' rows afresh in the Workbench's kept rows; false,
## dropping those rows to be read whole, when their rows changed in number.
static func renew_nodes(keep: HubTextKeep, model: HubModel, ids: Array[String]) -> bool:
	if ids.is_empty() or not keep._rows.has(HubTextKeep.TREE_KEY):
		return true
	keep._drop_drawn()
	var fresh: Variant = HubTreeRenew.spliced(model, keep._rows[HubTextKeep.TREE_KEY], ids)
	if fresh == null:
		keep._rows.erase(HubTextKeep.TREE_KEY)
		keep.stale_nodes.clear()
		return false
	keep._rows[HubTextKeep.TREE_KEY] = fresh
	for id: String in ids:
		keep.stale_nodes.erase(id)
		keep.reads.append("node:" + id)
	return true


## The Workbench tree's rows `all` with every stale node a window of `reach` +
## 1 rows around selectable row `row` can show renewed (#1993), so nothing
## shown is stale; `all` itself when none was.
static func fresh_near(keep: HubTextKeep, model: HubModel, all: Array[Dictionary], row: int, reach: int) -> Array[Dictionary]:
	if keep.stale_nodes.is_empty():
		return all
	var stale: Array[String] = []
	for id: String in HubTreeRenew.near(all, row, reach):
		if keep.stale_nodes.has(id):
			stale.append(id)
	if stale.is_empty():
		return all
	renew_nodes(keep, model, stale)
	return keep.rows(model, HubCraftTree.STATION, "", false)


## One frame's share of what the last build made stale (#1993): reads the next
## queued set not read again yet. What it read ("rows:<key>", "page:<id>", "pages",
## "branch:<branch>"), or "" with nothing left.
static func renew_next(keep: HubTextKeep, model: HubModel) -> String:
	while not keep._queue.is_empty():
		var next: Array = keep._queue.pop_front()
		match str(next[0]):
			"pages":
				if keep._pages == null:
					keep.bench_pages(model)
					return "pages"
			"branch":
				var ids: Array[String] = HubTreeRenew.in_branch(model, keep.stale_nodes.keys(), str(next[1]))
				if not ids.is_empty():
					renew_nodes(keep, model, ids)
					return "branch:" + str(next[1])
			"page":
				if not keep._page_rows.has(str(next[1])):
					keep.page_rows(model, str(next[1]))
					return "page:" + str(next[1])
			"rows":
				var wanted: String = str(next[1])
				if not keep._rows.has(wanted):
					var parts: PackedStringArray = wanted.split("|")
					keep.rows(model, parts[0], parts[1], parts[2] == "true")
					return "rows:" + wanted
	return ""
