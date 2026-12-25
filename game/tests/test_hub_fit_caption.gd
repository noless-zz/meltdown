extends RefCounted

## The caption of a Fitting Bay slot (#1555, CRW-2, ARC-3, ARC-4): the slot's
## name, what it holds and what that does, from the data files, with nothing
## written anywhere; and its card on the station template (#1649): what the
## part does, what slot it takes, what is fitted now.

const Bay: GDScript = preload("res://tests/test_hub_fit_bay.gd")


func test_a_fitted_weapon_gives_its_name_and_the_workbenchs_numbers() -> String:
	var hub: HubText = Bay._built_hub()
	var weapon: String = Bay._weapon(hub)
	var refused: String = Bay._fit(hub, "primary[1]", {"action": HubText.ACTION_FIT, "slot": "primary[1]", "id": weapon})
	if refused != "":
		return refused
	var words: Dictionary = HubFitCaption.of(hub.model, "primary[1]")
	var upgrade: UpgradeDef = hub.model.tree.get_upgrade(weapon)
	var expected: Array[String] = []
	for entry: Dictionary in hub.model.parts.effects(upgrade):
		expected.append(hub.model.config.words.effect(entry["key"], HubFitCaption.number(entry["value"], entry["multiplier"])))
	if words.get("name", "") != upgrade.display_name or words["slot_name"] != "Primary 2":
		return "the caption names %s" % [words]
	if expected.is_empty() or words["numbers"] != expected:
		return "the caption's numbers are %s, the part's %s" % [words["numbers"], expected]
	for line: Dictionary in HubCraftRows.effect_lines(hub.model, weapon):
		var found: bool = false
		for shown: String in words["numbers"]:
			found = found or str(line["text"]).ends_with(shown)
		if not found:
			return "the Workbench says \"%s\", the caption %s" % [line["text"], words["numbers"]]
	return ""


func test_the_ships_own_weapon_has_its_numbers_and_a_stock_part_none() -> String:
	var hub: HubText = Bay._built_hub()
	var own: Dictionary = HubFitCaption.of(hub.model, "primary[0]")
	var slot: Dictionary = HubFitBay.slot_of(hub.model, "primary[0]")
	if slot["part"] == "" or own["name"] != hub.model.parts.weapon_name(slot["part"]) or (own["numbers"] as Array).is_empty():
		return "the ship's own weapon in primary[0] (%s) is captioned %s" % [slot, own]
	var stock: Dictionary = HubFitCaption.of(hub.model, "engine")
	if stock["name"] != "" or not (stock["numbers"] as Array).is_empty() or stock["slot_name"] != "Engine":
		return "a stock engine is captioned %s" % [stock]
	if not HubFitCaption.of(hub.model, "nowhere").is_empty():
		return "a slot the ship lacks got a caption"
	return ""


func test_numbers_are_written_as_the_workbench_writes_them() -> String:
	for case: Array in [[1.4, true, "+40%"], [0.85, true, "-15%"], [30.0, false, "30"], [1.5, false, "1.5"]]:
		if HubFitCaption.number(case[0], case[1]) != case[2]:
			return "%s (multiplier %s) is written %s" % [case[0], case[1], HubFitCaption.number(case[0], case[1])]
	return ""


func test_the_drawing_carries_the_selected_slots_card_then_the_items() -> String:
	var hub: HubText = Bay._built_hub()
	if not Bay._select(hub, {"action": HubFitBay.ACTION_SLOT, "slot": "primary[1]"}):
		return "no row chooses primary[1]"
	var before: String = hub.model.fitting.to_json()
	var drawing: Dictionary = hub.drawing()
	if drawing.get("card", {}) != HubFitCaption.card(hub.model, "primary[1]") or not drawing["quiet_rows"]:
		return "the drawing's card is %s, its rows quiet: %s" % [drawing.get("card"), drawing["quiet_rows"]]
	hub.press()
	if hub.drawing().get("card", {}) != HubFitCaption.item_card(hub.model, "primary[1]", hub.selected(), "") \
			or not hub.drawing()["quiet_rows"]:
		return "with the pin chosen the card is %s" % [hub.drawing()["card"]]
	if hub.model.fitting.to_json() != before:
		return "reading the caption changed the fitting"
	return ""


func test_a_weapons_effects_are_the_same_asked_by_upgrade_or_by_id() -> String:
	var hub: HubText = Bay._built_hub()
	var upgrade: UpgradeDef = hub.model.tree.get_upgrade(Bay._weapon(hub))
	if hub.model.parts.effects(upgrade) != hub.model.parts.weapon_effects(upgrade.grants) or hub.model.parts.effects(upgrade).is_empty():
		return "effects %s, weapon_effects %s" % [hub.model.parts.effects(upgrade), hub.model.parts.weapon_effects(upgrade.grants)]
	if not hub.model.parts.weapon_effects("no_such_weapon").is_empty():
		return "an unknown weapon has effects"
	return ""


## #1649: the card has the Workbench card's keys, so the one template draws
## both, and its needs and have rows say the slot and what is fitted now.
func test_a_fitted_slots_card_says_what_it_does_its_slot_and_what_is_fitted() -> String:
	var hub: HubText = Bay._built_hub()
	var weapon: String = Bay._weapon(hub)
	var refused: String = Bay._fit(hub, "primary[1]", {"action": HubText.ACTION_FIT, "slot": "primary[1]", "id": weapon})
	if refused != "":
		return refused
	var card: Dictionary = HubFitCaption.card(hub.model, "primary[1]")
	var tree: Dictionary = HubTreeCaption.of(hub.model, weapon)
	for key: String in tree:
		if not card.has(key):
			return "the fitting card lacks the Workbench card's \"%s\": %s" % [key, card]
	var words: HubWords = hub.model.config.words
	var name: String = hub.model.tree.get_upgrade(weapon).display_name
	if card["name"] != name or card["numbers"] != HubFitCaption.of(hub.model, "primary[1]")["numbers"]:
		return "the card's first row is %s %s" % [card["name"], card["numbers"]]
	if card["needs_text"] != words.row("card_slot", {"slot": "Primary 2"}):
		return "the card's slot row reads \"%s\"" % card["needs_text"]
	if card["have_text"] != words.row("card_fitted", {"fitted": words.row("slot_upgrade", {"name": name})}):
		return "the card's fitted row reads \"%s\"" % card["have_text"]
	if not (card["costs"] as Array).is_empty() or card["status"] != "" or card["can_craft"]:
		return "a slot's card has a cost or a status: %s" % [card]
	return ""


func test_an_empty_slots_card_names_the_slot_and_says_nothing_is_fitted_in_no_word() -> String:
	var hub: HubText = Bay._built_hub()
	var row: Dictionary = HubFitBay.slot_of(hub.model, "primary[1]")
	if row["upgrade"] != "" or row["part"] != "":
		return "primary[1] is not empty in the built hub, so the test proves nothing: %s" % [row]
	var card: Dictionary = HubFitCaption.card(hub.model, "primary[1]")
	if card["name"] != "Primary 2" or card["have_text"] != "" or not str(card["needs_text"]).contains("Primary 2"):
		return "an empty slot's card is %s" % [card]
	var stock: Dictionary = HubFitCaption.card(hub.model, "engine")
	var words: HubWords = hub.model.config.words
	if stock["have_text"] != words.row("card_fitted", {"fitted": words.row("slot_stock")}):
		return "a stock engine's card says \"%s\"" % stock["have_text"]
	if not HubFitCaption.card(hub.model, "nowhere").is_empty():
		return "a slot the ship lacks got a card"
	return ""
