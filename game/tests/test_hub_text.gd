extends "res://tests/hub_text_checks.gd"

## The hub as text lines with a selected row (CRW-2, CRF-3, CRF-4, ARC-4, MP-2,
## NAM-3, #1058): page lines from data, a clamped selection, wrapping pages, and
## presses that pass the model's reasons through unchanged.
## The Fitting Bay cases are in `test_hub_text_fit.gd` and the shared helpers in
## `hub_text_checks.gd` (issue #2123).


func test_the_shipped_words_load() -> String:
	var config: HubConfig = HubConfig.load_shipped()
	if config.error != "":
		return config.error
	for key: String in HubWords.PLACEHOLDERS:
		var pattern: String = config.words.rows[key]
		var allowed: Array = HubWords.PLACEHOLDERS[key]
		var regex: RegEx = RegEx.create_from_string("\\{([a-z_]+)\\}")
		for found: RegExMatch in regex.search_all(pattern):
			if not allowed.has(found.get_string(1)):
				return "text.%s uses {%s}, which is never filled" % [key, found.get_string(1)]
	return ""


func test_an_empty_profile_shows_the_empty_crew_and_store_texts() -> String:
	var hub: HubText = _hub()
	var config: HubConfig = hub.model.config
	_to_page(hub, HubConfig.CREW)
	if hub.lines().slice(0, 2) != ([config.title(HubConfig.CREW), config.empty_crew] as Array[String]):  # Then the ship summary (#1357).
		return "crew page is %s" % [hub.lines()]
	# The empty row is selected only to show its hint (#1300); it does nothing.
	if hub.selected() != {} or hub.press() != "" or hub.note() != config.words.row("empty_crew_note"):
		return "the empty crew row does %s with note \"%s\"" % [hub.selected(), hub.note()]
	_to_page(hub, HubConfig.STORE)
	if hub.lines() != ([config.title(HubConfig.STORE), config.empty_store] as Array[String]):
		return "store page is %s" % [hub.lines()]
	if hub.note() != config.words.row("empty_store_note"):
		return "the empty locker's note is \"%s\"" % hub.note()
	return ""


func test_crew_and_store_lines_come_from_the_patterns() -> String:
	var profile: Profile = Profile.new()
	profile.crew.append({"id": "crew-1", "role": "shield_tech"})
	profile.bank({"cell_salts": 2})
	var hub: HubText = _hub(profile)
	var words: HubWords = hub.model.config.words
	_to_page(hub, HubConfig.CREW)
	var crew: String = words.row("crew_row", {"role": "Shield Technician", "count": 1, "amount": 5, "stat": words.stat_name("shield_max")})
	if hub.lines().slice(0, 2) != ([hub.model.page_title(HubConfig.CREW), crew] as Array[String]) or hub.selected() != {}:
		return "crew page is %s" % [hub.lines()]
	_to_page(hub, HubConfig.STORE)
	var store: String = words.row("store_row", {"name": "Cell Salts", "tier": 1, "count": 2})
	if hub.lines()[1] != store:
		return "store line is %s, expected %s" % [hub.lines()[1], store]
	return ""


func test_moving_past_the_last_row_stays_on_it() -> String:
	var hub: HubText = _hub()
	_to_page(hub, HubConfig.FIT)
	hub.move(1000)
	var last: int = hub.selected_line()
	if last != hub.lines().size() - 1 or hub.selected() != {"action": HubText.ACTION_LAUNCH}:
		return "the last row is line %d of %d: %s" % [last, hub.lines().size(), hub.selected()]
	hub.move(1)
	if hub.selected_line() != last:
		return "moving past the last row left it"
	hub.move(-1000)
	if hub.selected_line() != 1:
		return "moving before the first row selected line %d" % hub.selected_line()
	return ""


func test_turning_the_page_from_fit_wraps_to_crew_and_resets_the_row() -> String:
	var hub: HubText = _hub()
	_to_page(hub, HubConfig.FIT)
	hub.move(1000)
	hub.turn_page(1)
	if hub.page_id() != HubConfig.CREW:
		return "after fit came %s" % hub.page_id()
	hub.turn_page(-1)
	if hub.page_id() != HubConfig.FIT or hub.selected_line() != 1:
		return "back from crew: page %s line %d" % [hub.page_id(), hub.selected_line()]
	return ""


## The refusal is the model's, in the locked row's words rather than its ids (#1317).
func test_pressing_a_locked_upgrade_returns_the_models_reason() -> String:
	var hub: HubText = _hub()
	_to_page(hub, HubConfig.CRAFT)
	var picked: Dictionary = hub.selected()
	if picked.get("action") != HubText.ACTION_CRAFT:
		return "first craft row does %s" % picked
	var expected: String = HubCraftRows.reason(hub.model, picked["id"])
	if hub.model.tree.missing(picked["id"], [], {}) == "":
		return "the model would build %s" % picked["id"]
	var reason: String = hub.press()
	if reason == "" or reason != expected:
		return "pressing gave \"%s\", the model says \"%s\"" % [reason, expected]
	if hub.lines()[hub.selected_line()].contains(expected) or hub.note() != expected:
		return "the reason is not the locked row's note: row \"%s\", note \"%s\"" % [hub.lines()[hub.selected_line()],
			hub.note()]
	return ""


func test_crafting_moves_the_row_and_lowers_the_store() -> String:
	var profile: Profile = Profile.new()
	profile.bank({"scrap_alloy": 5, "cell_salts": 4})
	var hub: HubText = _hub(profile)
	_to_page(hub, HubConfig.STORE)
	var store_before: Array[String] = hub.lines()
	_to_page(hub, HubConfig.CRAFT)
	var craft_before: Array[String] = hub.lines()
	if not _select(hub, "id", "needle_gun"):
		return "no needle_gun row on %s" % [hub.lines()]
	var reason: String = hub.press()
	if reason != "":
		return "craft refused: %s" % reason
	if not profile.crafted.has("needle_gun"):
		return "the press did not craft"
	var built: String = hub.model.config.words.row("built_row", {"name": hub.model.tree.get_upgrade("needle_gun").display_name})
	if hub.lines() == craft_before or not hub.lines().has(built):
		return "craft page after crafting is %s" % [hub.lines()]
	_to_page(hub, HubConfig.STORE)
	var words: HubWords = hub.model.config.words
	var scrap: String = words.row("store_row", {"name": "Scrap Alloy", "tier": 1, "count": profile.banked["scrap_alloy"]})
	if hub.lines() == store_before or not hub.lines().has(scrap) or profile.banked["scrap_alloy"] >= 5:
		return "store after crafting is %s" % [hub.lines()]
	return ""


func test_every_word_comes_from_the_data_file() -> String:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(HubConfig.CONFIG_PATH))
	data["text"]["launch_row"] = "LAUNCH-WORD"
	data["text"]["slot_names"]["primary"] = "GUN-{number}"
	var config: HubConfig = HubConfig.parse_json(JSON.stringify(data))
	if config.error != "":
		return config.error
	var hub: HubText = _hub(Profile.new(), config)
	_to_page(hub, HubConfig.FIT)
	var lines: Array[String] = hub.lines()
	if lines[lines.size() - 1] != "LAUNCH-WORD" or not lines[1].begins_with("GUN-1"):
		return "fit page ignores the file: %s" % [lines]
	return ""


func test_the_hub_text_touches_no_simulation() -> String:
	var source: String = FileAccess.get_file_as_string("res://meta/hub_text.gd")
	for forbidden: String in ["Sim", "ShipState", "LocalSession", "save(", "Store."]:
		if source.find(forbidden) >= 0:
			return "hub_text.gd uses %s" % forbidden
	return ""
