extends RefCounted

## The caption of a Fitting Bay slot (#1555, CRW-2, ARC-3, ARC-4): the slot's
## name, what it holds and what that does, from the data files, with nothing
## written anywhere.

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


func test_the_drawing_carries_the_selected_slots_caption_and_none_while_choosing() -> String:
	var hub: HubText = Bay._built_hub()
	if not Bay._select(hub, {"action": HubFitBay.ACTION_SLOT, "slot": "primary[1]"}):
		return "no row chooses primary[1]"
	var before: String = hub.model.fitting.to_json()
	var drawing: Dictionary = hub.drawing()
	if drawing.get("caption", {}) != HubFitCaption.of(hub.model, "primary[1]"):
		return "the drawing's caption is %s" % [drawing.get("caption")]
	hub.press()
	if not (hub.drawing().get("caption", {}) as Dictionary).is_empty():
		return "the item list carries a caption: %s" % [hub.drawing()["caption"]]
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
