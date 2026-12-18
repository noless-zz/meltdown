class_name HubTreeCaption
extends RefCounted

## What the Workbench's filled tree says beside its selected node (#1556,
## CRW-2, GFX-2; the owner's "icon and graphics should be bigger design than
## text"): the upgrade's name, its cost as components with what is held of
## each, and what it does as the numbers the part file gives. The tree is the
## picture; this is its caption, and only the selected node has one. The
## branch bands say which branch each part of the window shows.
##
## Read only (ARC-3, MP-2): every word is the hub file's or a data file's
## (ARC-4, NAM-3), nothing here is saved, and crafting stays `HubModel.craft`.


## The caption of upgrade `id`: {"id", "name", "state" (`HubCraftTree.state`),
## "costs": [{"icon": a component icon, "have", "need", "short": fewer held
## than needed, "sources": where a short one comes from (`HubSourceList.of`),
## empty when enough is held}] in the upgrade file's order, none once it is
## built, "numbers": its effects as the hub file words them, "status": whether it can be built
## now in words (#1647: the card's last row), "can_craft": true when it can,
## "compare": its change against what is fitted and the default ship in words
## (`HubCardCompare.lines`, #1744)}; {} for an id the tree lacks.
static func of(model: HubModel, id: String) -> Dictionary:
	if not model.tree.has_upgrade(id):
		return {}
	var upgrade: UpgradeDef = model.tree.get_upgrade(id)
	var state: String = HubCraftTree.state(model, id)
	var costs: Array[Dictionary] = []
	if state != HubCraftTree.BUILT:
		for component: String in upgrade.cost:
			var have: int = int(model.profile.banked.get(component, 0))
			var need: int = int(upgrade.cost[component])
			var sources: Array[Dictionary] = []
			if have < need:
				sources = HubSourceList.of(model.parts.sources, model.config.words, component)
			costs.append({"icon": {"group": "component", "id": component}, "have": have, "need": need,
				"short": have < need, "sources": sources})
	var numbers: Array[String] = []
	for entry: Dictionary in model.parts.effects(upgrade):
		var shown: String = model.config.words.effect(entry["key"], HubCraftRows.number(entry["value"], entry["multiplier"]))
		if shown != "":
			numbers.append(shown)
	return {"id": id, "name": upgrade.display_name, "state": state, "costs": costs, "numbers": numbers,
		"status": status(model, id, state), "can_craft": state == HubCraftTree.READY,
		"compare": HubCardCompare.lines(model, id)}


## The card's last row for upgrade `id` in `state` (#1647): "Built", that it
## can be built now, or the one fact that stops it (`HubCraftRows.reason`).
static func status(model: HubModel, id: String, state: String) -> String:
	var words: HubWords = model.config.words
	match state:
		HubCraftTree.BUILT:
			return words.row("built_header")
		HubCraftTree.READY:
			return words.row("card_ready")
	return HubCraftRows.reason(model, id)


## The caption of a selected row that is no node (the Parts Locker's door):
## its words as the name, nothing else; {} when no row is selected.
static func of_row(rows: Array[Dictionary], selected: int) -> Dictionary:
	if selected < 0 or selected >= rows.size():
		return {}
	return {"id": "", "name": str(rows[selected]["text"]), "state": "", "costs": [], "numbers": [], "status": "",
		"can_craft": false, "compare": [] as Array[String]}


## One band per branch with a node on the face (`UpgradeDef.BRANCHES` order):
## {"branch", "left", "right"} in face metres, half a column beyond its outer
## nodes and cut at the window's sides, so branches are told apart by place
## (the `branch_gap_m` between bands) as well as by the colour the look gives
## each. `placed` is `HubCraftTree.on_face`.
static func bands(model: HubModel, placed: Dictionary[String, Vector2], half: float) -> Array[Dictionary]:
	var reach: Dictionary[String, Vector2] = {}
	for id: String in placed:
		var branch: String = model.tree.get_upgrade(id).branch
		var x: float = placed[id].x
		reach[branch] = Vector2(minf(reach[branch].x, x), maxf(reach[branch].y, x)) if reach.has(branch) else Vector2(x, x)
	return bands_of(model, reach, half)


## `bands` from each branch's outer nodes' x on the face, `reach` (left, right):
## the tree's layout keeps them (`HubCraftTree.layout_of`), so a scroll asks no
## node for its branch (#2509).
static func bands_of(model: HubModel, reach: Dictionary[String, Vector2], half: float) -> Array[Dictionary]:
	var side: float = model.config.craft_tree.column_step_m * 0.5
	var out: Array[Dictionary] = []
	for branch: String in UpgradeDef.BRANCHES:
		if not reach.has(branch):
			continue
		var left: float = maxf(reach[branch].x - side, -half)
		var right: float = minf(reach[branch].y + side, half)
		if right > left:
			out.append({"branch": branch, "left": left, "right": right})
	return out
