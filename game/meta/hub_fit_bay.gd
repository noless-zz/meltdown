class_name HubFitBay
extends RefCounted

## The Fitting Bay's rows (#1366, #3039, CRF-4, CRF-5, CMB-1, CRW-2): fitting is
## two choices, never one long list, and both are made on the ship itself. First
## the pilot picks a slot, by pointing at its pin on the ship or with the stick;
## then one of the items that fit it, which float round the pin
## (`HubFitOptions`). The dialog over the pin says the one pointed at beside what
## is fitted now (`HubFitCompare`, #3089). The owner: "Fitting is via ship it self on the pins
## able to choose".
##
## These are rows for `HubText`, so the stick, the A press and the aim work as on
## every other station, and pressing goes through the same `HubModel.fit`, `move`
## and `strip` as the flat panel's Fitting Bay page (ARC-3, MP-2). Only the
## station shows the bay; the flat panel keeps `HubFitRows`. What is shown is
## described here as data, with icons named by group and id
## (`xr/hub_icons.gd` keys), so `xr/` only draws it.

## The station that shows the bay (`HubStationPages.STATIONS`).
const STATION: String = "fit"
## Takes a slot into the choice of what goes in it.
const ACTION_SLOT: String = "slot"
## `HubIcons` group of each upgrade kind; a ship part is drawn by its family.
const ICON_GROUPS: Dictionary[String, String] = {"weapon": "weapon", "secondary": "weapon", "module": "utility",
	"shield": "part_family", "hull": "part_family", "engine": "part_family"}


## The station's rows: while no slot is `chosen`, one row per slot (pressing
## it chooses the slot; a slot nothing can go in only shows), the strip row and
## the ship summary; once one is, its name and what it can take.
static func rows(model: HubModel, chosen: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var built: Array[String] = model.crafted()
	if chosen == "":
		for slot: Dictionary in model.fit_slots():
			var line: String = HubFitRows.slot_line(model, slot)
			var offered: bool = not HubFitRows.choices(model, slot, built).is_empty()
			var entry: Dictionary = HubRows.acting(line, {"action": ACTION_SLOT, "slot": slot["slot"]}) if offered else HubRows.info(line)
			entry["slot"] = slot["slot"]
			out.append(entry)
		out.append_array(HubFitRows.strip_rows(model))
		out.append_array(HubSummaryRows.rows(model))
		return out
	var slot: Dictionary = slot_of(model, chosen)
	if slot.is_empty():
		return out
	out.append(HubRows.shown(model.config.words.slot_name(slot["kind"], slot["index"])))
	out.append_array(HubFitRows.choices(model, slot, built))
	return out


## The `fit_slots` row of `slot`, or {}.
static func slot_of(model: HubModel, slot: String) -> Dictionary:
	for each: Dictionary in model.fit_slots():
		if each["slot"] == slot:
			return each
	return {}


## The icon of upgrade `id`: its weapon or module by what it grants, a ship
## part by its family; {} for an id the tree does not know.
static func upgrade_icon(model: HubModel, id: String) -> Dictionary:
	if not model.tree.has_upgrade(id):
		return {}
	var upgrade: UpgradeDef = model.tree.get_upgrade(id)
	var group: String = ICON_GROUPS.get(upgrade.kind, "")
	if group == "":
		return {}
	return {"group": group, "id": upgrade.kind if group == "part_family" else upgrade.grants}


## Index among the selectable `rows` of the one for `slot`, or -1.
static func selectable_index(rows: Array[Dictionary], slot: String) -> int:
	var index: int = 0
	for entry: Dictionary in rows:
		if not entry["selectable"]:
			continue
		if str(entry.get("slot", "")) == slot:
			return index
		index += 1
	return -1
