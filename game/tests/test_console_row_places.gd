extends RefCounted

## Where each status panel row went (#1462, ARC-4): every row has a place, the
## console places are declared by every cockpit file, a bad file is rejected
## naming the row, and the floating panel draws no row in flight.


func test_the_shipped_file_gives_every_row_a_place() -> String:
	var rows: Variant = ConsoleRowPlaces.load_file()
	if rows is String:
		return rows
	for row: String in StatusPanelRowList.names():
		if not (rows as Dictionary).has(row):
			return "row %s has no place" % row
	return ""


func test_every_ship_read_out_the_panel_drew_in_flight_goes_to_the_console() -> String:
	var rows: Dictionary = ConsoleRowPlaces.load_file()
	for row: String in StatusPanelRowList.FIGHT:
		if row == "outcome":
			continue  # How the level ended is the end screens' (#751, #616).
		if not (rows[row] as Dictionary).has(ConsoleRowPlaces.CONSOLE):
			return "row %s does not go to the console" % row
	if (rows["weapon"]["console"] as Array) != ["primary", "secondary"] \
			or (rows["tally"]["console"] as Array) != ["carried", "miners"] or rows["hold"]["console"] != ["held"]:
		return "the slot, hold and tally rows go to %s, %s, %s" % [rows["weapon"], rows["hold"], rows["tally"]]
	for row: String in ["level", "preset", "build", "speed"]:
		if rows[row].get(ConsoleRowPlaces.DEV_MENU, "") != "info":
			return "row %s is not in the dev menu's Info section" % row
	if rows["meltdown"].get(ConsoleRowPlaces.CUE, "") != "meltdown_cue" or rows["outcome"].get(ConsoleRowPlaces.CUE, "") != "end_screens":
		return "the countdown and the outcome lost their cues"
	return ""


func test_every_cockpit_declares_each_console_place() -> String:
	var rows: Dictionary = ConsoleRowPlaces.load_file()
	for number: int in range(1, ComfortPresetFiles.PATHS.size() + 1):
		var problem: String = ConsoleRowPlaces.console_problem(rows,
			CockpitSpec.for_preset(ComfortPresetFiles.load_number(number)))
		if problem != "":
			return "preset %d: %s" % [number, problem]
	var bare: CockpitSpec = CockpitSpec.new()
	if not ConsoleRowPlaces.console_problem(rows, bare).contains("does not declare"):
		return "a cockpit with no console passed"
	return ""


func test_a_bad_file_is_rejected_naming_the_row() -> String:
	var all: Dictionary = {}
	for row: String in StatusPanelRowList.names():
		all[row] = {"dev_menu": "info"}
	var cases: Array = [
		["[]", "the file must be"],
		[{"rows": _without(all, "hold")}, "row \"hold\" has no place"],
		[{"rows": _with(all, "radar", {"dev_menu": "info"})}, "row \"radar\" is not"],
		[{"rows": _with(all, "hold", {})}, "row \"hold\": must name"],
		[{"rows": _with(all, "hold", {"hud": "x"})}, "row \"hold\": unknown place"],
		[{"rows": _with(all, "hold", {"console": []})}, "row \"hold\": \"console\" must"],
		[{"rows": _with(all, "hold", {"console": ["radar"]})}, "row \"hold\": the console shows no"],
		[{"rows": _with(all, "hold", {"cue": "banner"})}, "row \"hold\": cue"],
		[{"rows": _with(all, "hold", {"dev_menu": "comfort"})}, "row \"hold\": dev menu section"],
	]
	for case: Array in cases:
		var text: String = case[0] if case[0] is String else JSON.stringify(case[0])
		var parsed: Variant = ConsoleRowPlaces.parse(text)
		if not parsed is String or not str(parsed).begins_with(case[1]):
			return "%s gave %s, expected %s" % [text.left(60), parsed, case[1]]
	if ConsoleRowPlaces.parse(JSON.stringify({"rows": all})) is String:
		return "a complete file was rejected"
	return ""


func test_the_floating_panel_draws_no_row_in_flight() -> String:
	if not (StatusPanelLook.shared()["rows"] as Array).is_empty():
		return "the panel's look still draws %s" % [StatusPanelLook.shared()["rows"]]
	var panel: StatusPanel = StatusPanel.new()
	panel.show_gauges(ShipGauges.of(0.1, 0.5, 0.5, 20.0))  # Low hull and a countdown: rows that show themselves.
	panel.show_weapons(["Pulse Cannon", "Needle Gun", "Arc Lance"] as Array[String])
	panel.show_outcome(ExitRule.Outcome.ESCAPED)
	panel.show_values(2, "Guided", 12.0, StatusPanel.BOOST_ON, "build 1")
	var check: GDScript = load("res://acceptance/checks/console_readouts_check.gd")
	var drawn: Array[String] = check.panel_nodes_drawn(panel)
	var texts: Dictionary = panel.texts()
	panel.free()
	if not drawn.is_empty():
		return "the panel still draws %s" % ", ".join(PackedStringArray(drawn))
	if not str(texts.get(StatusPanel.SPEED_NAME, "")).begins_with("Speed"):
		return "the undrawn panel no longer keeps the values the dev menu reads"
	return ""


static func _with(rows: Dictionary, row: String, value: Variant) -> Dictionary:
	var copy: Dictionary = rows.duplicate(true)
	copy[row] = value
	return copy


static func _without(rows: Dictionary, row: String) -> Dictionary:
	var copy: Dictionary = rows.duplicate(true)
	copy.erase(row)
	return copy
