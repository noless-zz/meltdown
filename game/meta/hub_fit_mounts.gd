class_name HubFitMounts
extends RefCounted

## The Fitting Bay on the ship itself (#1776, CRF-4, CRF-5, CMB-1, CRW-2; the
## owner: "Fitting can be actual work on the ship"). Every slot the bay lists,
## weapon, utility and part (shield, hull, engine; #2532), is a mount on the
## ship model in the room: at the bay the mounts are
## marked, the slot selected on the station (by the stick, the aim on its
## picture or the aim on a mount) is ringed on the ship, and every slot that
## holds something shows a piece there, at the bay or not.
##
## Pointing at a mount selects its slot's row, as pointing at the slot on the
## station's picture does, so the A press, the list of what fits and the fit
## itself all go through the same `HubFitBay` rows and `HubModel.fit` (MP-2).
## Where the mounts are on the ship is the ship look's data (`view/`, ARC-4);
## this file only names slots, so the hub never reads the view.

## The slot kinds that have a mount on the ship: every kind the bay lists,
## the part slots included, so the middle parts show on the ship too (#2532).
const KINDS: Array[String] = [Fitting.PRIMARY, Fitting.SECONDARY, Fitting.UTILITY, "shield", "hull", "engine"]


## What the ship in the room shows for `text`: {"marked": true at the bay,
## "pointable": true while a slot may be picked there (no slot chosen yet),
## "mounts": [{"slot", "kind", "index", "filled", "item", "selected"}] for
## every slot of the ship}. "filled" is true for a slot holding an upgrade or
## the ship's stock weapon, and "item" names it ("" for none), so the ship can
## draw that item's own piece; "selected" is for the slot chosen, or else the
## one the selected row names, at the bay only.
static func drawing(text: HubText) -> Dictionary:
	var at_bay: bool = text.station == HubFitBay.STATION
	var picked: String = ""
	if at_bay:
		picked = text.fit_slot if text.fit_slot != "" else str(text.selected_row().get("slot", ""))
	var mounts: Array[Dictionary] = []
	for slot: Dictionary in text.model.fit_slots():
		if not KINDS.has(slot["kind"]):
			continue
		var item: String = slot["upgrade"] if slot["upgrade"] != "" else slot["part"]
		mounts.append({"slot": slot["slot"], "kind": slot["kind"], "index": slot["index"],
			"filled": item != "", "item": item, "selected": at_bay and slot["slot"] == picked})
	return {"marked": at_bay, "pointable": at_bay and text.fit_slot == "", "mounts": mounts}


## Pointing at the mount of `slot` selects that slot's row at the bay, as
## pointing at it on the picture does; returns `slot`, or "" when it selects
## nothing (not at the bay, a slot already chosen, no such slot, or nothing
## fits the slot).
static func point(text: HubText, slot: String) -> String:
	if text.station != HubFitBay.STATION or text.fit_slot != "":
		return ""
	if FittingSlots.parse(slot).is_empty() and not Fitting.PART_KEYS.has(slot):
		return ""
	if HubFitBay.selectable_index(text.rows(), slot) < 0:
		return ""
	text.select_slot("", slot)
	return slot
