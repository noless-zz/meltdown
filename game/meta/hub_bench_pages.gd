class_name HubBenchPages
extends RefCounted

## The Workbench's pages for the stick (#1771, playtest of 3 Dec, CRW-2,
## CRF-3, PLT-5). The owner: "right thumb should scroll between pages and
## pointer to select so it stops moving when trying to select". The stick's
## left and right flip between pages and the pointer picks the item on one.
## The pages are the tree's branches in `UpgradeDef.BRANCHES` order (only
## those with a node), then the Parts Locker (#1413), one page per line of
## component tiles, because the Locker draws only the line holding the
## selected kind. A page is {"face", "first"}: the Workbench face it shows and
## the node or item (`HubLocker.ITEM_PREFIX`) flipping onto it selects ("" for
## an empty Locker). Reads the model and changes nothing (MP-2).


## Every page of the Workbench on `model`, in stick order; [] without the tree.
static func pages(model: HubModel) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not HubCraftTree.shows(model, HubLocker.STATION):
		return out
	var seen: Array[String] = []
	for id: String in HubCraftTree.order(model):
		var branch: String = model.tree.get_upgrade(id).branch
		if not seen.has(branch):
			seen.append(branch)
			out.append({"face": HubLocker.TREE, "first": id, "branch": branch,
				"window": HubCraftTree.BRANCH_PREFIX + branch})
	if not HubLocker.shows(model, HubLocker.STATION):
		return out
	var kinds: Array[Dictionary] = HubLocker.kinds(model)
	var columns: int = maxi(1, model.config.locker.tile_columns)
	if kinds.is_empty():
		out.append({"face": HubLocker.LOCKER, "first": "", "line": 0})
	for i: int in range(0, kinds.size(), columns):
		out.append({"face": HubLocker.LOCKER, "first": HubLocker.ITEM_PREFIX + str(kinds[i]["id"]),
			"line": i / columns})
	return out


## Index into `all` (`pages`) of the page face `face` shows with `chosen`
## selected: the branch of a node, the tile line of a Locker item; the face's
## first page for anything else (the face switch row).
static func current(model: HubModel, all: Array[Dictionary], face: String, chosen: String) -> int:
	var branch: String = ""
	if face == HubLocker.TREE and model.tree.has_upgrade(chosen):
		branch = model.tree.get_upgrade(chosen).branch
	var line: int = 0
	if face == HubLocker.LOCKER and chosen.begins_with(HubLocker.ITEM_PREFIX):
		var kinds: Array[Dictionary] = HubLocker.kinds(model)
		for i: int in kinds.size():
			if HubLocker.ITEM_PREFIX + str(kinds[i]["id"]) == chosen:
				line = i / maxi(1, model.config.locker.tile_columns)
	for i: int in all.size():
		if all[i]["face"] != face:
			continue
		if face == HubLocker.TREE and (branch == "" or all[i]["branch"] == branch):
			return i
		if face == HubLocker.LOCKER and int(all[i]["line"]) == line:
			return i
	return 0


## Index among the selectable `rows` of the row of `id`: a tree node or a
## Locker item; -1 when none.
static func selectable_index(rows: Array[Dictionary], id: String) -> int:
	var index: int = 0
	for row: Dictionary in rows:
		if not row["selectable"]:
			continue
		if id != "" and (str(row.get("node", "")) == id or str(row.get("item", "")) == id):
			return index
		index += 1
	return -1


## Flips hub text `text` `delta` pages on, selecting the new page's first node
## or item. False, changing nothing, when there is no page before the first,
## so stick left leaves the station; past the last page it stays put.
static func flip(text: HubText, delta: int) -> bool:
	var all: Array[Dictionary] = text.keep.bench_pages(text.model)
	if all.is_empty():
		return false
	var now: int = shown(text)
	var at: int = mini(now + delta, all.size() - 1)
	if at < 0:
		return false
	if at != now:
		turn_to(text, all[at])
	return true


## Index into `pages` of the page hub text `text` shows now.
static func shown(text: HubText) -> int:
	return current(text.model, text.keep.bench_pages(text.model), text.face, HubBoard.item_of(text.selected_row()))


## Shows page `page` (one of `pages`) on hub text `text`.
static func turn_to(text: HubText, page: Dictionary) -> void:
	text.show_on(str(page["face"]), str(page["first"]), page.get("window", null))
