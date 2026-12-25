class_name HubFitOptions
extends RefCounted

## What fits the Fitting Bay's chosen slot, as choices that float round its pin
## on the ship (#3039, CRF-4, CRF-5, CMB-1, CRW-2; the owner: "Fitting is via
## ship it self on the pins able to choose"). Each choice is one of the bay's own
## rows (`HubFitBay.rows`), so pointing at it selects that row and the press fits
## it through the same `HubModel` calls as the stick and the flat panel (MP-2).
## Where they float is the drawing's (`xr/hub_fit_float.gd`): this file only says
## what they are, so the hub never reads the view.

## The key of the choice that empties the slot, as no item has an empty id.
const EMPTY: String = "empty"


## The choices for the slot chosen in `text`: {"slot": the slot, or "" while none
## is chosen, "kind", "options": [{"key", "item" ("" for the one that empties the
## slot), "name", "selected"}]} in the rows' order.
static func drawing(text: HubText) -> Dictionary:
	var options: Array[Dictionary] = []
	if text.station != HubFitBay.STATION or text.fit_slot == "":
		return {"slot": "", "kind": "", "options": options}
	var action: Dictionary = text.selected()
	for row: Dictionary in text.rows():
		var key: String = key_of(row["action"])
		if key == "":
			continue
		var item: String = str(row["action"]["id"])
		options.append({"key": key, "item": item, "name": _name(text.model, item, row["text"]),
			"selected": row["action"] == action})
	return {"slot": text.fit_slot, "kind": FittingSlots.kind_of(text.fit_slot), "options": options}


## The key of the choice row action `action` makes, or "" for a row that fits nothing.
static func key_of(action: Dictionary) -> String:
	if not str(action.get("action", "")) in [HubText.ACTION_FIT, HubText.ACTION_MOVE]:
		return ""
	return str(action["id"]) if str(action["id"]) != "" else EMPTY


## Pointing at choice `key` selects its row; returns `key`, or "" when no slot is
## chosen or none of its choices has that key.
static func point(text: HubText, key: String) -> String:
	if text.station != HubFitBay.STATION or text.fit_slot == "" or key == "":
		return ""
	var all: Array[Dictionary] = text.rows()
	var selectable: Array[int] = HubTextRows.selectable(all)
	for i: int in selectable.size():
		if key_of(all[selectable[i]]["action"]) == key:
			text.row = i
			text.scroll()
			return key
	return ""


## The item's name; the row's own words for the choice that empties the slot.
static func _name(model: HubModel, item: String, words: String) -> String:
	return model.tree.get_upgrade(item).display_name if model.tree.has_upgrade(item) else words
