class_name HubFitCaption
extends RefCounted

## The words that go beside one slot of the Fitting Bay's ship (#1555, CRW-2,
## GFX-2): the slot's name, the name of what it holds, and what that does as
## the same numbers the Workbench gives ("Damage 30", "Speed +10%"). The ship
## drawing is the picture; this is its caption, so it is short on purpose and
## only the selected slot gets one.
##
## Read only (ARC-3, MP-2): every word is the hub file's or a data file's
## (ARC-4, NAM-3), and nothing here is saved or changes the fitting.


## The caption of the slot named `slot`: {"slot", "slot_name", "name" ("" for
## an empty slot or a part slot at stock), "numbers": the effects the hub file
## names, in the data file's order}; {} for a slot the ship does not have.
static func of(model: HubModel, slot: String) -> Dictionary:
	var row: Dictionary = HubFitBay.slot_of(model, slot)
	if row.is_empty():
		return {}
	var words: HubWords = model.config.words
	var name: String = ""
	var effects: Array[Dictionary] = []
	if row["upgrade"] != "" and model.tree.has_upgrade(row["upgrade"]):
		var upgrade: UpgradeDef = model.tree.get_upgrade(row["upgrade"])
		name = upgrade.display_name
		effects = model.parts.effects(upgrade)
	elif row["part"] != "":
		name = model.parts.weapon_name(row["part"])
		effects = model.parts.weapon_effects(row["part"])
	return {"slot": slot, "slot_name": words.slot_name(row["kind"], row["index"]), "name": name,
		"numbers": numbers_of(words, effects)}


## `effects` (a part file's, in its order) as the numbers the hub file names.
static func numbers_of(words: HubWords, effects: Array[Dictionary]) -> Array[String]:
	var numbers: Array[String] = []
	for entry: Dictionary in effects:
		var shown: String = words.effect(entry["key"], number(entry["value"], entry["multiplier"]))
		if shown != "":
			numbers.append(shown)
	return numbers


## The selected slot's card on the home base's station template (#1649, CRW-2,
## CRF-4), in the form the Workbench's card takes (`HubTreeCaption.of`): its
## rows say what the part does ("name", "numbers"; the slot's name when it holds
## nothing), what slot it takes ("needs_text") and what is fitted now
## ("have_text"; none for an empty slot, which the picture shows as an empty
## socket, #1555). A slot costs nothing and has no status. {} for a slot the
## ship does not have.
static func card(model: HubModel, slot: String) -> Dictionary:
	var words: Dictionary = of(model, slot)
	if words.is_empty():
		return {}
	var row: Dictionary = HubFitBay.slot_of(model, slot)
	var empty: bool = row["upgrade"] == "" and row["part"] == "" and not Fitting.PART_KEYS.has(row["kind"])
	var said: HubWords = model.config.words
	return {"id": slot, "slot": slot, "slot_name": words["slot_name"],
		"name": words["name"] if words["name"] != "" else words["slot_name"], "numbers": words["numbers"],
		"costs": [], "needs_text": said.row("card_slot", {"slot": words["slot_name"]}),
		"have_text": "" if empty else said.row("card_fitted", {"fitted": HubFitRows.fitted(model, row)}),
		"state": "", "status": "", "can_craft": false, "compare": [] as Array[String]}


## The highlighted item's card while the pilot chooses what goes in slot
## `slot` (#1669): what row `action` (a fit, move or empty row's) puts there
## does (its name and numbers; the row's own `text` for the row that empties
## the slot), the slot it takes, what is fitted there now and, for a move, where
## the item is now, in the slot card's form (`card`). {} for a slot the ship does not have or a row that
## puts nothing anywhere.
static func item_card(model: HubModel, slot: String, action: Dictionary, text: String) -> Dictionary:
	var out: Dictionary = card(model, slot)
	if out.is_empty() or not str(action.get("action", "")) in [HubText.ACTION_FIT, HubText.ACTION_MOVE]:
		return {}
	var id: String = str(action.get("id", ""))
	out["id"] = id
	out["name"] = text
	out["numbers"] = [] as Array[String]
	if id != "" and model.tree.has_upgrade(id):
		var upgrade: UpgradeDef = model.tree.get_upgrade(id)
		out["name"] = upgrade.display_name
		out["numbers"] = numbers_of(model.config.words, model.parts.effects(upgrade))
	if str(action["action"]) == HubText.ACTION_MOVE:  # No list says where it is now (#3039).
		out["status"] = model.config.words.row("move_note", {"from": model.config.words.named_slot(model.fitting.slot_of(id))})
	return out


## A multiplier as a signed whole percent ("+40%", "-15%"); any other number
## whole when it is, else to one decimal: as the Workbench writes them.
static func number(value: float, multiplier: bool) -> String:
	if multiplier:
		var percent: int = roundi((value - 1.0) * 100.0)
		return ("+%d%%" if percent >= 0 else "%d%%") % percent
	if is_equal_approx(value, roundf(value)):
		return str(roundi(value))
	return "%.1f" % value
