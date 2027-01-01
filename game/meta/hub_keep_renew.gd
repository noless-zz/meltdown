class_name HubKeepRenew
extends RefCounted

## What a build from the Workbench's tree face reads again in `HubTextKeep`
## (#1993, PRF-2), moved out of it so that file stays under the size limit
## (#2488). The renewal is its own part: the keep's other functions read a set
## when asked, these renew sets a build made stale, in its frame or one a frame
## after. The state stays in the keep (`stale_nodes`, `_queue`, the kept sets),
## so `forget` still drops all of it; these functions only work on it.


## After upgrade `built` was built from the Workbench's tree face (#1993,
## PRF-2): renews `built`'s own rows and caption, all its frame shows of any
## row, and the layout's node states. Every other set kept is dropped and queued
## for `renew_next`, as is every other node, the page shown first: reading the
## whole page here was the largest part of the build's long frame (#2585).
## False, having forgotten everything, when the tree's rows were not kept or
## `built`'s changed in number.
static func after_build(keep: HubTextKeep, model: HubModel, built: String) -> bool:
	if not keep._rows.has(HubTextKeep.TREE_KEY) or not model.tree.has_upgrade(built):
		keep.forget()
		return false
	var old_captions: Dictionary = keep._captions
	var queued: Array[Array] = _drop(keep, model)
	if not renew_nodes(keep, model, [built]):
		keep.forget()
		return false
	var others: Array[String] = HubTreeRenew.in_branch(model, keep.stale_nodes.keys(), model.tree.get_upgrade(built).branch)
	_queue_again(keep, old_captions, others, queued)
	return true


## After a deal changed what is banked and who is in the crew (#3338, COOP-8): everything
## `text` shows is right from now on, and no frame reads it all again. As after a build, with
## no node to read in this frame; all is dropped when the tree's rows were not kept.
static func after_deal(text: HubText) -> void:
	text.model.forget_crew()
	_make_stale(text.keep, text.model)
	text._reselect(0)


static func _make_stale(keep: HubTextKeep, model: HubModel) -> void:
	if not keep._rows.has(HubTextKeep.TREE_KEY):
		keep.forget()
		return
	var old_captions: Dictionary = keep._captions
	var queued: Array[Array] = _drop(keep, model)
	_queue_again(keep, old_captions, [], queued)


## Drops every set kept but the tree's rows, whose nodes are all stale then, and its
## layout, which gets its new states. What is to be read again besides the nodes, in order.
static func _drop(keep: HubTextKeep, model: HubModel) -> Array[Array]:
	keep.reads.clear()
	var unread: Array[Array] = keep._queue.filter(func(each: Array) -> bool: return str(each[0]) != "node")
	keep._queue.clear()
	keep._captions = {}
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
			dropped.append(["rows", wanted, keep._rows[wanted]])  # Held so it is freed on its own frame (#2585).
			keep._rows.erase(wanted)
	if not keep._layout.is_empty():
		keep._layout = HubTreeRenew.with_states(model, keep._layout)
		keep.reads.append("states")
	keep.stale_nodes = HubTreeRenew.nodes(keep._rows[HubTextKeep.TREE_KEY])
	return dropped + unread  # A second build soon after the first still has the first's sets to read.


## Queues the old captions to be freed, the stale nodes with those in `first` ahead, and `sets`.
static func _queue_again(keep: HubTextKeep, old_captions: Dictionary, first: Array[String], sets: Array[Array]) -> void:
	keep._queue.append(["captions", old_captions])  # Let go of on a later frame: freeing them all took as long as a card (#2585).
	for other: String in first + keep.stale_nodes.keys():
		keep._queue.append(["node", other])  # A node met again is fresh by then and passed over.
	keep._queue.append_array(sets)


## Reads tree nodes `ids`' rows and captions afresh in the Workbench's kept
## rows; false, dropping those rows to be read whole, when their rows changed
## in number. Captions read since the build stay: only the build changed what
## they say, so a later step onto a node just looks its caption up (#2585).
static func renew_nodes(keep: HubTextKeep, model: HubModel, ids: Array[String]) -> bool:
	if ids.is_empty() or not keep._rows.has(HubTextKeep.TREE_KEY):
		return true
	keep._drop_drawing()
	var old: Array[Dictionary] = keep._rows[HubTextKeep.TREE_KEY]
	var fresh: Variant = HubTreeRenew.spliced(model, old, ids)
	if fresh == null:
		keep._rows.erase(HubTextKeep.TREE_KEY)
		keep.stale_nodes.clear()
		return false
	keep._rows[HubTextKeep.TREE_KEY] = fresh
	if keep._owners != null and keep._owners.of(old):
		keep._owners.renewed(fresh)  # The same nodes and details in the same places.
	for id: String in ids:
		keep.stale_nodes.erase(id)
		keep._captions[id] = HubTreeCaption.of(model, id)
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
## "node:<id>": one node, not a branch of them, #2585), or "" with nothing left.
static func renew_next(keep: HubTextKeep, model: HubModel) -> String:
	while not keep._queue.is_empty():
		var next: Array = keep._queue.pop_front()
		match str(next[0]):
			"pages":
				if keep._pages == null:
					keep.bench_pages(model)
					return "pages"
			"node":
				if keep.stale_nodes.has(str(next[1])):
					renew_nodes(keep, model, [str(next[1])])
					return "node:" + str(next[1])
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
