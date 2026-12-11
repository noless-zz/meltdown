class_name HubCraftTreeOrder
extends RefCounted

## Where the Workbench tree's nodes go (#1367, CRF-3, CRF-6, CRF-7, ARC-4): the
## depth-first order the stick walks and each node's place in tree metres,
## worked out from the upgrade files alone. Kept apart from `HubCraftTree`
## (#2119) so that file stays under the line limit; `HubCraftTree` extends
## this, so `HubCraftTree.order`, `children` and `positions` still work.


## Upgrade ids depth first: branch by branch (`UpgradeDef.BRANCHES`), each
## root by tier then id, then what it unlocks the same way. An upgrade that
## needs several is visited under the first it needs.
static func order(model: HubModel) -> Array[String]:
	var out: Array[String] = []
	for branch: String in UpgradeDef.BRANCHES:
		for upgrade: UpgradeDef in _sorted(model, func(each: UpgradeDef) -> bool:
				return each.branch == branch and (each.requires.is_empty() or not model.tree.has_upgrade(each.requires[0]))):
			_visit(model, upgrade.id, out)
	for upgrade: UpgradeDef in _sorted(model, func(_each: UpgradeDef) -> bool: return true):
		if not out.has(upgrade.id):
			_visit(model, upgrade.id, out)  # A branch outside BRANCHES still shows.
	return out


## The upgrades visited under `id`: those whose first need is `id`.
static func children(model: HubModel, id: String) -> Array[String]:
	var out: Array[String] = []
	for upgrade: UpgradeDef in _sorted(model, func(each: UpgradeDef) -> bool:
			return not each.requires.is_empty() and each.requires[0] == id):
		out.append(upgrade.id)
	return out


## Every node's place in tree metres: x from the first leaf's column, y by tier.
static func positions(model: HubModel) -> Dictionary[String, Vector2]:
	var layout: HubTreeLayout = model.config.craft_tree
	var placed: Dictionary[String, Vector2] = {}
	var column: Array[float] = [0.0]
	var last_branch: Array[String] = [""]
	for id: String in order(model):
		var upgrade: UpgradeDef = model.tree.get_upgrade(id)
		if upgrade.requires.is_empty() or not model.tree.has_upgrade(upgrade.requires[0]):
			_place(model, layout, id, placed, column, last_branch)
	return placed

## Places `id` and what it unlocks: a leaf takes the next column, a parent
## sits over the middle of its children.
static func _place(model: HubModel, layout: HubTreeLayout, id: String, placed: Dictionary[String, Vector2],
		column: Array[float], last_branch: Array[String]) -> void:
	var upgrade: UpgradeDef = model.tree.get_upgrade(id)
	var y: float = layout.top_y_m - float(upgrade.tier - 1) * layout.tier_step_m
	var kids: Array[String] = children(model, id)
	if kids.is_empty():
		if last_branch[0] != "" and last_branch[0] != upgrade.branch:
			column[0] += layout.branch_gap_m
		last_branch[0] = upgrade.branch
		placed[id] = Vector2(column[0], y)
		column[0] += layout.column_step_m
		return
	var low: float = INF
	var high: float = -INF
	for kid: String in kids:
		_place(model, layout, kid, placed, column, last_branch)
		low = minf(low, placed[kid].x)
		high = maxf(high, placed[kid].x)
	placed[id] = Vector2((low + high) * 0.5, y)


static func _visit(model: HubModel, id: String, out: Array[String]) -> void:
	if out.has(id):
		return
	out.append(id)
	for kid: String in children(model, id):
		_visit(model, kid, out)


## The upgrades `keep` accepts, by tier then id.
static func _sorted(model: HubModel, keep: Callable) -> Array[UpgradeDef]:
	var out: Array[UpgradeDef] = []
	for upgrade: UpgradeDef in model.tree.upgrades:
		if keep.call(upgrade):
			out.append(upgrade)
	out.sort_custom(func(a: UpgradeDef, b: UpgradeDef) -> bool: return a.tier < b.tier if a.tier != b.tier else a.id < b.id)
	return out
