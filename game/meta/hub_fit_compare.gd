class_name HubFitCompare
extends RefCounted

## What the dialog over a pin of the cradle ship says (#3089, CRF-4, CRF-5,
## CMB-1, CRW-2; the owner: "a dialog over the pin with the replacement module
## and comperisance between them"). While a pin is picked it says that slot,
## what it holds and what that does; once one is chosen, what is fitted now
## beside the replacement pointed at, number by number, each said to be better
## or worse. The rows no pin stands for (the strip row, the ship's numbers) say
## their own words.
##
## A shield, hull or engine part is compared by the ship's own numbers it would
## change (`HubModel.preview`); a gun or module by its own, a number only one of
## two guns has being 0 for the other (#3304). Read only (ARC-3,
## MP-2): every word is the hub file's or a data file's (ARC-4, NAM-3). How it
## looks and where it stands is `xr/hub_fit_dialog.gd`'s.

## Numbers that are better when smaller; any other is better when larger.
const LOWER_IS_BETTER: Array[String] = ["shield_energy_cost", "afterburner_drain", "wall_damage_per_speed"]


## The dialog for `rows` (`HubFitBay.rows`) with `selected` the selected one's
## index and `chosen` the slot chosen ("" while one is picked): {"slot": the pin
## it stands over ("" for none: over the ship), "title", "now" and "next" (the
## names of what is fitted and of its replacement, "" for none), "rows":
## [{"label", "now", "next", "better": 1, 0 or -1}], "note": lines of words,
## "press": whether A does anything here}.
static func drawing(model: HubModel, chosen: String, rows: Array[Dictionary], selected: int) -> Dictionary:
	var row: Dictionary = rows[selected] if selected >= 0 and selected < rows.size() else {}
	var action: Dictionary = row.get("action", {})
	if chosen == "" and row.has("slot"):
		return _pin(model, str(row["slot"]), not action.is_empty())
	if chosen != "" and str(action.get("action", "")) in [HubText.ACTION_FIT, HubText.ACTION_MOVE]:
		return _swap(model, HubFitBay.slot_of(model, chosen), action)
	var notes: Array[String] = []
	if str(row.get("note", "")) != "":
		notes.append(str(row["note"]))
	for each: Dictionary in rows:  # What makes up the ship's number selected.
		if row.has("owns") and each.get("detail_of", "") == row["owns"]:
			notes.append(str(each["text"]))
	return _dialog(chosen, str(row.get("text", "")), "\n".join(notes), not action.is_empty())


## Pin `slot`: what it holds and what that does; `offered` when something built fits it.
static func _pin(model: HubModel, slot: String, offered: bool) -> Dictionary:
	var words: Dictionary = HubFitCaption.of(model, slot)
	var notes: Array[String] = words["numbers"]
	if not offered:
		notes.append(model.config.words.row("dialog_none_fits"))
	var out: Dictionary = _dialog(slot, words["slot_name"], "\n".join(notes), offered)
	out["now"] = HubFitRows.fitted(model, HubFitBay.slot_of(model, slot))
	return out


## What `slot` (a `fit_slots` row) holds beside what `action` would put there.
static func _swap(model: HubModel, slot: Dictionary, action: Dictionary) -> Dictionary:
	var words: HubWords = model.config.words
	var after: Dictionary = slot.duplicate()
	after["upgrade"] = str(action["id"])
	var note: String = ""
	if str(action["action"]) == HubText.ACTION_MOVE:
		note = words.row("move_note", {"from": words.named_slot(model.fitting.slot_of(str(action["id"])))})
	var out: Dictionary = _dialog(slot["slot"], words.slot_name(slot["kind"], slot["index"]), note, true)
	out["now"] = HubFitRows.fitted(model, slot)
	out["next"] = HubFitRows.fitted(model, after)
	var now: Dictionary = {}
	var next: Dictionary = {}
	if Fitting.PART_KEYS.has(slot["kind"]):
		for change: Dictionary in model.preview(action):
			now[change["stat"]] = change["before"]
			next[change["stat"]] = change["after"]
	else:
		now = numbers(model, slot)
		next = numbers(model, after)
		if HubCardCompare.WEAPON_SLOTS.values().has(slot["kind"]):
			var held: Dictionary = now
			now = HubPartInfo.beside(held, next)
			next = HubPartInfo.beside(next, held)
	out["rows"] = compared(words, now, next)
	return out


## One row per number of `now` and `next` (key to value) the hub file names, in
## `next`'s order, then what only `now` has.
static func compared(words: HubWords, now: Dictionary, next: Dictionary) -> Array[Dictionary]:
	var keys: Array = next.keys()
	keys.append_array(now.keys().filter(func(key: Variant) -> bool: return not next.has(key)))
	var out: Array[Dictionary] = []
	for key: String in keys:
		var label: String = words.effect_label(key)
		if label == "":
			continue
		var none: String = words.row("dialog_none")
		var before: String = HubCardCompare.number(now[key]) if now.has(key) else none
		var after: String = HubCardCompare.number(next[key]) if next.has(key) else none
		var better: int = 1 if next.has(key) else -1  # Gained or lost whole.
		if now.has(key) and next.has(key):
			var change: float = float(next[key]) - float(now[key])
			better = 0 if is_zero_approx(change) else int(signf(change)) * (-1 if LOWER_IS_BETTER.has(key) else 1)
			if better != 0:
				after = words.row("dialog_after", {"after": after, "change": HubCardCompare.signed(change)})
		out.append({"label": label, "now": before, "next": after, "better": better})
	return out


## The numbers of what `slot` (a `fit_slots` row) holds, by key: the fitted
## upgrade's, else the ship's own weapon's.
static func numbers(model: HubModel, slot: Dictionary) -> Dictionary:
	var effects: Array[Dictionary] = []
	if str(slot["upgrade"]) != "":
		if model.tree.has_upgrade(slot["upgrade"]):
			effects = model.parts.effects(model.tree.get_upgrade(slot["upgrade"]))
	elif str(slot["part"]) != "":
		effects = model.parts.weapon_effects(slot["part"])
	var out: Dictionary = {}
	for entry: Dictionary in effects:
		out[str(entry["key"])] = float(entry["value"])
	return out


static func _dialog(slot: String, title: String, note: String, press: bool) -> Dictionary:
	return {"slot": slot, "title": title, "now": "", "next": "", "rows": [] as Array[Dictionary], "note": note, "press": press}
