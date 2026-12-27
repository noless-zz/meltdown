extends RefCounted

## What the dialog over a pin says (#3089, CRF-4, CRF-5, CMB-1, CRW-2, ARC-3,
## ARC-4): the pin picked with what it holds, and, with it chosen, what is
## fitted beside its replacement, number by number, better or worse; a move
## says where the item is now; the strip row and the ship's numbers say
## themselves; nothing is changed by asking. Where it stands is
## `test_hub_fit_dialog.gd`'s.

const Bay: GDScript = preload("res://tests/test_hub_fit_bay.gd")
const Summary: GDScript = preload("res://tests/test_hub_ship_summary.gd")


## The dialog with slot `slot` chosen and the row doing `want` selected.
static func _on(hub: HubText, slot: String, want: Dictionary) -> Dictionary:
	hub.choose_station(HubFitBay.STATION)
	Bay._select(hub, {"action": HubFitBay.ACTION_SLOT, "slot": slot})
	hub.press()
	return hub.drawing() if Bay._select(hub, want) else {}


func test_a_pin_picked_says_its_slot_what_it_holds_and_what_that_does() -> String:
	var hub: HubText = Bay._built_hub()
	Bay._select(hub, {"action": HubFitBay.ACTION_SLOT, "slot": "primary[0]"})
	var said: Dictionary = hub.drawing()
	var caption: Dictionary = HubFitCaption.of(hub.model, "primary[0]")
	if said["slot"] != "primary[0]" or said["title"] != "Primary 1" or said["now"] != caption["name"] or said["next"] != "" \
			or said["note"] != "\n".join(caption["numbers"]) or not said["press"] or not (said["rows"] as Array).is_empty():
		return "primary[0] picked says %s" % said
	Bay._select(hub, {"action": HubFitBay.ACTION_SLOT, "slot": "primary[1]"})
	if hub.drawing()["now"] != hub.model.config.words.row("slot_empty"):
		return "an empty pin says %s" % hub.drawing()
	return ""


func test_a_pin_nothing_built_fits_says_so() -> String:
	var hub: HubText = HubText.new(Summary.Workbench._model(Profile.new()))
	hub.choose_station(HubFitBay.STATION)
	hub.point_mount("secondary[0]")
	var said: Dictionary = hub.drawing()
	if said["slot"] != "secondary[0]" or said["press"] or said["note"] != hub.model.config.words.row("dialog_none_fits"):
		return "with nothing built secondary[0] says %s" % said
	return ""


func test_a_gun_is_compared_with_the_one_in_the_slot_by_its_own_numbers() -> String:
	var hub: HubText = Bay._built_hub()
	var weapon: String = Bay._weapon(hub)
	var said: Dictionary = _on(hub, "primary[0]", {"action": HubText.ACTION_FIT, "slot": "primary[0]", "id": weapon})
	if said.is_empty():
		return "primary[0] does not offer %s" % weapon
	var held: Array[Dictionary] = hub.model.parts.weapon_effects(HubFitBay.slot_of(hub.model, "primary[0]")["part"])
	var new: Array[Dictionary] = hub.model.parts.effects(hub.model.tree.get_upgrade(weapon))
	var rows: Array = said["rows"]
	if said["next"] != hub.model.tree.get_upgrade(weapon).display_name or rows.size() != new.size() or rows.size() != 2:
		return "%s is compared as %s" % [weapon, said]
	for i: int in rows.size():
		var before: float = held[i]["value"]
		var after: float = new[i]["value"]
		var want: int = 0 if is_equal_approx(before, after) else (1 if after > before else -1)
		if rows[i]["now"] != HubCardCompare.number(before) or not str(rows[i]["next"]).begins_with(HubCardCompare.number(after)) \
				or rows[i]["better"] != want or str(rows[i]["label"]) == "":
			return "%s to %s of %s is the row %s" % [before, after, new[i]["key"], rows[i]]
	return ""


func test_a_part_is_compared_by_the_ships_numbers_and_going_back_to_stock_too() -> String:
	var hub: HubText = HubText.new(Summary._engine_model())
	var mount: Dictionary = {"action": HubText.ACTION_FIT, "slot": "engine", "id": "tuned_thrusters"}
	var said: Dictionary = _on(hub, "engine", mount)
	var words: HubWords = hub.model.config.words
	if said.get("now", "") != words.row("slot_stock") or said["next"] != "Tuned Thrusters":
		return "the engine is compared as %s" % said
	if not (said["rows"] as Array).has({"label": "Speed", "now": "20", "next": "22 (+2)", "better": 1}):
		return "the thrusters' rows are %s" % [said["rows"]]
	if hub.model.fitting.parts["engine"] != "":
		return "asking fitted the part"
	hub.press()
	said = _on(hub, "engine", {"action": HubText.ACTION_FIT, "slot": "engine", "id": ""})
	if said.get("next", "") != words.row("slot_stock") or not (said["rows"] as Array).has(
			{"label": "Speed", "now": "22", "next": "20 (-2)", "better": -1}):
		return "back to stock is compared as %s" % said
	return ""


func test_smaller_is_better_for_costs_and_a_number_gained_or_lost_is_marked() -> String:
	var words: HubWords = HubConfig.load_shipped().words
	for key: String in HubFitCompare.LOWER_IS_BETTER:
		if words.effect_label(key) == "" or not ShipTuning.KEYS.has(key):
			return "%s is no number of the ship the hub file names" % key
	var rows: Array[Dictionary] = HubFitCompare.compared(words, {"afterburner_drain": 10.0, "range_m": 60.0, "damage": 5.0},
		{"afterburner_drain": 8.0, "damage": 5.0, "scan_radius_m": 40.0})
	var none: String = words.row("dialog_none")
	var want: Array[Dictionary] = [{"label": "Boost drain", "now": "10", "next": "8 (-2)", "better": 1},
		{"label": "Damage", "now": "5", "next": "5", "better": 0}, {"label": "Scan range m", "now": none, "next": "40", "better": 1},
		{"label": "Range m", "now": "60", "next": none, "better": -1}]
	return "" if rows == want else "the rows are %s" % [rows]


func test_a_move_says_where_the_item_is_now() -> String:
	var hub: HubText = Bay._built_hub()
	hub.model.fit("utility[0]", "look_aim")
	var said: Dictionary = _on(hub, "utility[1]", {"action": HubText.ACTION_MOVE, "slot": "utility[1]", "id": "look_aim"})
	var words: HubWords = hub.model.config.words
	if said.get("note", "") != words.row("move_note", {"from": words.slot_name("utility", 0)}):
		return "a move says %s" % said
	return ""


func test_the_strip_row_and_a_ships_number_say_themselves_over_the_ship() -> String:
	var hub: HubText = HubText.new(Summary._engine_model())
	hub.model.fit("engine", "tuned_thrusters")
	hub.choose_station(HubFitBay.STATION)
	var words: HubWords = hub.model.config.words
	if not Summary._select(hub, {"action": HubText.ACTION_STRIP}) or hub.drawing()["title"] != words.row("strip_row") \
			or hub.drawing()["note"] != words.row("strip_note") or hub.drawing()["slot"] != "" or not hub.drawing()["press"]:
		return "the strip row says %s" % hub.drawing()
	var speed: String = words.effect("max_speed", "22 / 20")
	for i: int in 30:
		if hub.drawing()["title"] == speed:
			break
		hub.move(1)
	if hub.drawing()["title"] != speed or not str(hub.drawing()["note"]).contains("Tuned Thrusters") or hub.drawing()["press"]:
		return "the speed's row says %s" % hub.drawing()
	return ""


## The dialog has room for `HubFitDialogLay.MOST_ROWS` numbers: no item in any
## slot, over any other, needs more.
func test_no_two_items_differ_by_more_numbers_than_the_dialog_has_rows() -> String:
	var hub: HubText = Bay._built_hub()
	for slot: Dictionary in hub.model.fit_slots():
		for held: String in hub.model.crafted():
			if hub.model.tree.get_upgrade(held).kind != HubText.FITS[slot["kind"]] or hub.model.fit(slot["slot"], held) != "":
				continue
			hub.move(0)
			hub.choose_station(HubFitBay.STATION)
			hub.point_mount(slot["slot"])
			hub.press()
			for option: Dictionary in hub.fit_options()["options"]:
				hub.point_option(option["key"])
				if (hub.drawing()["rows"] as Array).size() > HubFitDialogLay.MOST_ROWS:
					return "%s over %s in %s has %d rows" % [option["item"], held, slot["slot"], (hub.drawing()["rows"] as Array).size()]
			hub.back()
			hub.model.fit(slot["slot"], "")
	return ""
