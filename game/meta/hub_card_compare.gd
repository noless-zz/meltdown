class_name HubCardCompare
extends RefCounted

## What an upgrade would change, in numbers, against what is fitted now and
## against the default ship, for the Workbench's card (#1744, follow-up of
## #1709; the owner: "maybe different from what I'm currently using or maybe
## some more statistic information about the change from normal default").
##
## - A shield, hull or engine part is compared as the ship's own numbers: the
##   ship file with the fitted parts applied (`ShipPartDef.apply`, as the run
##   start does) against the same with this part in its slot instead; and the
##   bare ship file against the ship file with only this part.
## - A weapon or secondary is compared with the weapon in the slot it would
##   take (the slot it already holds, else the first of its kind) as fitted now
##   (`Fitting.loadout`) and as the ship file has it. A number only one of the
##   two has is 0 for the other (`HubPartInfo.beside`, #3304).
## - A module is compared with any fitted module, or the ship file's own,
##   that gives the same number.
##
## Crew benefits are left out on both sides: the card is about the item. Read
## only (ARC-3, MP-2): numbers come from the part, weapon, module and ship files
## (ARC-4); words from the hub file. Nothing here changes the fitting.

const FITTED: String = "fitted"
const DEFAULT: String = "default"
const WEAPON_SLOTS: Dictionary[String, String] = {"weapon": Fitting.PRIMARY, "secondary": Fitting.SECONDARY}


## Upgrade `id`'s changes: {"fitted": [...], "default": [...]}, each entry
## {"key", "before", "after", "had"}, where `had` is false when the other side
## has no such number (no weapon in the slot, no such module); `before` is then 0.
## Entries in the upgrade's own order, a replaced part's other numbers after.
## {} for an id the tree lacks or an upgrade with no numbers on file.
static func changes(model: HubModel, id: String) -> Dictionary:
	if not model.tree.has_upgrade(id):
		return {}
	var upgrade: UpgradeDef = model.tree.get_upgrade(id)
	var sides: Array[Dictionary] = []
	if Fitting.PART_KEYS.has(upgrade.kind):
		sides = _part_sides(model, upgrade)
	elif WEAPON_SLOTS.has(upgrade.kind):
		sides = _weapon_sides(model, upgrade)
	else:
		sides = _module_sides(model, upgrade)
	if sides.is_empty() or (sides[2] as Dictionary).is_empty():
		return {}
	return {FITTED: _entries(sides[0], sides[2], sides[3]), DEFAULT: _entries(sides[1], sides[2], sides[4])}


## The card's comparison lines for upgrade `id`, as the hub file words them,
## one changed number a line so each fits the card's width: against what is
## fitted, then against the default ship, then the next number the same way,
## so a card short of room gives up the least telling lines (its last) first.
## When both sides say the same, one line a number says so. [] when there is
## nothing to compare.
static func lines(model: HubModel, id: String) -> Array[String]:
	var out: Array[String] = []
	var found: Dictionary = changes(model, id)
	if found.is_empty():
		return out
	var words: HubWords = model.config.words
	var fitted: Array[String] = said(words, found[FITTED])
	var stock: Array[String] = said(words, found[DEFAULT])
	for i: int in maxi(fitted.size(), stock.size()):
		if fitted == stock:
			out.append(words.row("compare_both", {"changes": fitted[i]}))
			continue
		if i < fitted.size():
			out.append(words.row("compare_fitted", {"changes": fitted[i]}))
		if i < stock.size():
			out.append(words.row("compare_default", {"changes": stock[i]}))
	return out


## `entries` in words: each changed number as its effect name with "before to
## after (change)"; only the hub file's "no change" when none differs.
static func said(words: HubWords, entries: Array) -> Array[String]:
	var parts: Array[String] = []
	for entry: Dictionary in entries:
		if is_equal_approx(float(entry["before"]), float(entry["after"])) and entry["had"]:
			continue
		var value: String = words.row("compare_value", {"before": number(entry["before"]),
			"after": number(entry["after"]), "change": signed(float(entry["after"]) - float(entry["before"]))}) \
			if entry["had"] else words.row("compare_new", {"after": number(entry["after"])})
		var shown: String = words.effect(entry["key"], value)
		if shown != "":
			parts.append(shown)
	if parts.is_empty():
		parts.append(words.row("compare_same"))
	return parts


## A number as the card gives it: whole when it is, else two places below 10
## (a shield's energy cost of 0.85) and one above, trailing zeros dropped.
static func number(value: float) -> String:
	if is_equal_approx(value, roundf(value)):
		return str(roundi(value))
	var text: String = ("%.2f" if absf(value) < 10.0 else "%.1f") % value
	return text.rstrip("0").rstrip(".")


static func signed(value: float) -> String:
	return ("+" if value >= 0.0 or is_equal_approx(value, 0.0) else "") + number(value)


## Each `_*_sides` gives [fitted now, default ship, the upgrade's own numbers
## (for their order), fitted with the upgrade, default ship with the upgrade]
## as key-to-number dictionaries, or [] when the upgrade has no numbers on file.
## A part's sides are the ship's numbers that it or the part it replaces change.
static func _part_sides(model: HubModel, upgrade: UpgradeDef) -> Array[Dictionary]:
	var own: Dictionary = model.parts.parts.get(upgrade.grants, {})
	if own.is_empty():
		return []
	var fitted: Array[String] = []
	var replaced: String = ""
	for slot: String in Fitting.PART_KEYS:
		var held: String = model.fitting.parts[slot]
		if held == "" or not model.tree.has_upgrade(held):
			continue
		if slot == upgrade.kind:
			replaced = model.tree.get_upgrade(held).grants
		else:
			fitted.append(model.tree.get_upgrade(held).grants)
	var now_ids: Array[String] = fitted.duplicate()
	if replaced != "":
		now_ids.append(replaced)
	var with_ids: Array[String] = fitted.duplicate()
	with_ids.append(upgrade.grants)
	var keys: Array[String] = _ship_keys(model, [upgrade.grants, replaced])
	var now: Dictionary = _ship_with(model, now_ids, keys)
	var stock: Dictionary = _ship_with(model, [], keys)
	return [now, stock, own, _ship_with(model, with_ids, keys), _ship_with(model, [upgrade.grants], keys)]


static func _weapon_sides(model: HubModel, upgrade: UpgradeDef) -> Array[Dictionary]:
	var kind: String = WEAPON_SLOTS[upgrade.kind]
	var after: Dictionary = _weapon_numbers(model, upgrade.grants)
	if after.is_empty():
		return []
	var slot: int = maxi(model.fitting.ids_of(kind).find(upgrade.id), 0)
	var now_loadout: Dictionary = Fitting.loadout(model.fitting, model.tree, model.ship_data)
	var stock_loadout: Dictionary = model.ship_data.get(ShipTuning.LOADOUT_KEY, {})
	var now: Dictionary = _weapon_numbers(model, _slot_weapon(now_loadout, kind, slot))
	var stock: Dictionary = _weapon_numbers(model, _slot_weapon(stock_loadout, kind, slot))
	var beside_now: Dictionary = HubPartInfo.beside(after, now)
	var beside_stock: Dictionary = HubPartInfo.beside(after, stock)
	return [HubPartInfo.beside(now, after), HubPartInfo.beside(stock, after), HubPartInfo.beside(beside_now, beside_stock),
		beside_now, beside_stock]


static func _module_sides(model: HubModel, upgrade: UpgradeDef) -> Array[Dictionary]:
	var after: Dictionary = _numbers(model.parts.modules.get(upgrade.grants, {}))
	if after.is_empty():
		return []
	var now_loadout: Dictionary = Fitting.loadout(model.fitting, model.tree, model.ship_data)
	var stock_loadout: Dictionary = model.ship_data.get(ShipTuning.LOADOUT_KEY, {})
	var now: Dictionary = _module_numbers(model, now_loadout.get(Fitting.UTILITY, []), after.keys())
	var stock: Dictionary = _module_numbers(model, stock_loadout.get(Fitting.UTILITY, []), after.keys())
	return [now, stock, after, after, after]


## One entry per key of `own` (the upgrade's numbers, in its order), then the
## other keys of `after`; `before` from `side`, `after` from `after`.
static func _entries(side: Dictionary, own: Dictionary, after: Dictionary) -> Array[Dictionary]:
	var keys: Array = own.keys()
	for key: Variant in after:
		if not keys.has(key):
			keys.append(key)
	var out: Array[Dictionary] = []
	for key: Variant in keys:
		if not after.has(key):
			continue
		out.append({"key": str(key), "before": float(side.get(key, 0.0)), "after": float(after[key]),
			"had": side.has(key)})
	return out


## The ship file's numbers `keys` with the part files `ids` applied.
static func _ship_with(model: HubModel, ids: Array[String], keys: Array[String]) -> Dictionary:
	var parts: Array[ShipPartDef] = []
	for id: String in ids:
		var part: ShipPartDef = ShipPartDef.new()
		part.id = id
		var stats: Dictionary = model.parts.parts.get(id, {})
		for stat: Variant in stats:
			if typeof(stats[stat]) == TYPE_FLOAT or typeof(stats[stat]) == TYPE_INT:
				part.stats[str(stat)] = float(stats[stat])
		parts.append(part)
	var ship: Dictionary = ShipPartDef.apply(model.ship_data, parts)
	var out: Dictionary = {}
	for key: String in keys:
		out[key] = float(ship[key])
	return out


## The ship file numbers the part files `ids` change, in `ShipTuning.KEYS` order.
static func _ship_keys(model: HubModel, ids: Array) -> Array[String]:
	var out: Array[String] = []
	for key: String in ShipTuning.KEYS:
		var number: Variant = model.ship_data.get(key)
		if typeof(number) != TYPE_FLOAT and typeof(number) != TYPE_INT:
			continue
		for id: Variant in ids:
			if (model.parts.parts.get(str(id), {}) as Dictionary).has(key):
				out.append(key)
				break
	return out


static func _slot_weapon(loadout: Dictionary, kind: String, slot: int) -> String:
	var ids: Array = loadout.get(kind, [])
	return str(ids[slot]) if slot < ids.size() else ""


static func _weapon_numbers(model: HubModel, weapon: String) -> Dictionary:
	var out: Dictionary = {}
	for entry: Dictionary in model.parts.weapon_effects(weapon):
		out[entry["key"]] = float(entry["value"])
	return out


## The first number per key in `wanted` from the modules `ids`, in slot order.
static func _module_numbers(model: HubModel, ids: Array, wanted: Array) -> Dictionary:
	var out: Dictionary = {}
	for id: Variant in ids:
		var numbers: Dictionary = _numbers(model.parts.modules.get(str(id), {}))
		for key: Variant in numbers:
			if wanted.has(key) and not out.has(key):
				out[key] = numbers[key]
	return out


static func _numbers(data: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for key: Variant in data:
		if typeof(data[key]) == TYPE_FLOAT or typeof(data[key]) == TYPE_INT:
			out[str(key)] = float(data[key])
	return out
