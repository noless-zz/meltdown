extends "res://tests/hub_few_words_checks.gd"

## Fewer words at the home base (#1300, CRW-2, CRF-3, CRF-4, CMF-8, DEV-7,
## decision record 0012): short rows that fit `max_row_chars`, at most
## `max_rows_visible` on a screen scrolling with the selection, and a row's
## longer explanation only while it is selected. Apart from `test_hub_text.gd`
## so neither file grows past the size limit. The row-length case is in
## `test_hub_few_words_rows.gd` and the shared helpers in `hub_few_words_checks.gd`
## (issue #2123).


## Lots of everything: every component, crew of every role, some upgrades built.
static func _rich_profile() -> Profile:
	var profile: Profile = Profile.new()
	profile.bank({"scrap_alloy": 20, "cell_salts": 20, "circuit_shards": 20, "core_glass": 20})
	var roles: CrewRoles = _roles()
	for i: int in roles.ids.size():
		profile.crew.append({"id": "crew-%d" % i, "role": roles.ids[i]})
	return profile


func test_the_file_sets_the_screen_limits() -> String:
	var shipped: HubConfig = HubConfig.load_shipped()
	if shipped.error != "" or shipped.max_rows_visible != 5 or shipped.max_row_chars != 28:
		return "shipped limits are %d rows, %d chars (%s)" % [shipped.max_rows_visible, shipped.max_row_chars, shipped.error]
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(HubConfig.CONFIG_PATH))
	data.erase(HubConfig.KEY_MAX_ROWS)
	data.erase(HubConfig.KEY_MAX_CHARS)
	var bare: HubConfig = HubConfig.parse_json(JSON.stringify(data))
	if bare.error != "" or bare.max_rows_visible != HubConfig.DEFAULT_MAX_ROWS or bare.max_row_chars != HubConfig.DEFAULT_MAX_CHARS:
		return "a file without limits gives %d rows, %d chars (%s)" % [bare.max_rows_visible, bare.max_row_chars, bare.error]
	for bad: Variant in [0, 2.5, "5", -1]:
		data[HubConfig.KEY_MAX_ROWS] = bad
		if not HubConfig.parse_json(JSON.stringify(data)).error.contains(HubConfig.KEY_MAX_ROWS):
			return "max_rows_visible %s was accepted" % str(bad)
	return ""

func test_only_the_selected_row_shows_its_explanation() -> String:
	var hub: HubText = _hub(Profile.new())
	while hub.page_id() != HubConfig.CRAFT:
		hub.turn_page(1)
	var locked: Array[Dictionary] = hub.model.locked()
	if locked.size() < 2 or hub.selected() != {"action": HubText.ACTION_CRAFT, "id": locked[0]["id"]}:
		return "an empty profile's Workbench does not start on a locked row: %s" % hub.selected()
	var first: String = hub.model.config.words.row("locked_note", {"reason": HubCraftRows.reason(hub.model, locked[0]["id"])})
	if hub.note() != first:
		return "the first locked row's note is \"%s\", expected \"%s\"" % [hub.note(), first]
	hub.move(1)
	var second: String = hub.model.config.words.row("locked_note", {"reason": HubCraftRows.reason(hub.model, locked[1]["id"])})
	if hub.note() == first or hub.note() != second:
		return "after a step down the note is \"%s\"" % hub.note()
	for line: String in hub.lines():
		if line.contains(first) or line.contains(second):
			return "a reason is a row of its own: \"%s\"" % line
	var cost: String = HubCraftRows.texts(HubCraftRows.cost_lines(hub.model, locked[0]["id"]))[0]
	var second_cost: String = HubCraftRows.texts(HubCraftRows.cost_lines(hub.model, locked[1]["id"]))[0]
	if (hub.lines().has(cost) and cost != second_cost) or not hub.lines().has(second_cost):
		return "the cost rows shown are not only the selected upgrade's: %s" % [hub.lines()]
	return ""


## Down through every page and station and back up: the selected row is always
## inside the shown window, the window never holds more than the limit, and
## stepping inside the window does not move it.
func test_scrolling_keeps_the_selection_on_screen() -> String:
	var hub: HubText = _hub(_rich_profile())
	var places: Array[String] = []
	for i: int in hub.model.pages().size():
		places.append("page")
	places.append_array(HubStationPages.STATIONS.keys())
	for i: int in places.size():
		if places[i] == "page":
			hub.leave_station()
			hub.page = i
			hub.move(-1000)
		else:
			hub.choose_station(places[i])
		var shown: int = hub.rows_shown()  # The bay's ship leaves fewer rows (#1366).
		var count: int = hub.lines().size() - 1
		for step: int in count * 2:
			var before: int = hub.first_shown()
			var was: int = hub.selected_line() - 1
			hub.move(1 if step < count else -1)
			var now: int = hub.selected_line() - 1
			var first: int = hub.first_shown()
			var rows_now: int = hub.lines().size() - 1  # Detail rows come and go with the selection.
			if now >= 0 and (now < first or now >= first + shown):
				return "%s %d: row %d selected, rows %d..%d shown" % [places[i], i, now, first, first + shown - 1]
			if first < 0 or (rows_now > shown and first > rows_now - shown) or (rows_now <= shown and first != 0):
				return "%s %d: window starts at %d of %d rows" % [places[i], i, first, rows_now]
			# The selection includes the detail rows under it (#1357).
			var end: int = hub.selection_end()
			if now >= before and end < before + shown and was >= before and was < before + shown and first != before:
				return "%s %d: the window moved from %d to %d inside it" % [places[i], i, before, first]
	if HubWindow.scrolled(0, 29, _flags(30, []), 8) != 22 or HubWindow.scrolled(22, 0, _flags(30, []), 8) != 0:
		return "the window does not follow the selection to the ends"
	if HubWindow.scrolled(10, 9, _flags(30, [8]), 5) != 8:
		return "the header above the selected row does not come into view"
	return ""


static func _flags(count: int, headers: Array[int]) -> Array[bool]:
	var flags: Array[bool] = []
	for i: int in count:
		flags.append(not headers.has(i))
	return flags


func test_rows_that_are_numbers_show_numbers() -> String:
	var profile: Profile = Profile.new()
	profile.bank({"cell_salts": 7})
	profile.stats.runs_started = 12
	var hub: HubText = _hub(profile)
	var words: HubWords = hub.model.config.words
	while hub.page_id() != HubConfig.STATS:
		hub.turn_page(1)
	var runs: String = hub.lines()[1 + ProfileStats.KEYS.find("runs_started")]
	if runs != words.row("stats_runs_started", {"count": 12}) or not runs.ends_with("12") or runs.length() > 10:
		return "the runs row reads \"%s\"" % runs
	while hub.page_id() != HubConfig.STORE:
		hub.turn_page(1)
	var name: String = hub.model.components.get_kind("cell_salts").display_name
	if not hub.lines()[1].begins_with(name) or not hub.lines()[1].ends_with("7"):
		return "the locker row reads \"%s\", not the count beside \"%s\"" % [hub.lines()[1], name]
	return ""


## Shorter words, same actions: the Workbench still crafts every upgrade the
## model lists, the Fitting Bay still mounts, strips and launches, and the
## other pages do nothing when pressed.
func test_each_page_still_leads_to_the_same_actions() -> String:
	var profile: Profile = _rich_profile()
	var hub: HubText = _hub(profile)
	var crafted: Array[String] = hub.model.craftable()
	hub.model.craft(crafted[0])
	for i: int in hub.model.pages().size():
		hub.page = i
		hub.move(-1000)
		var actions: Array[Dictionary] = []
		for step: int in hub.lines().size():
			if hub.selected() != {} and not actions.has(hub.selected()):
				actions.append(hub.selected())
			hub.move(1)
		var expected: Array[Dictionary] = []
		match hub.page_id():
			HubConfig.CRAFT:
				var ids: Array[String] = hub.model.craftable()
				for entry: Dictionary in hub.model.locked():
					ids.append(entry["id"])
				for id: String in ids:
					expected.append({"action": HubText.ACTION_CRAFT, "id": id})
			HubConfig.FIT:
				for slot: Dictionary in hub.model.fit_slots():
					if HubText.FITS.get(slot["kind"], "") == hub.model.tree.get_upgrade(crafted[0]).kind:
						expected.append({"action": HubText.ACTION_FIT, "slot": slot["slot"], "id": crafted[0]})
				expected.append({"action": HubText.ACTION_LAUNCH})
		if actions != expected:
			return "page %s acts %s, expected %s" % [hub.page_id(), actions, expected]
	return ""
