extends RefCounted

## The console's pickup cues (#1597, CRF-1, CRF-2, SLV-1, SLV-3, ARC-4): the
## owner saw "Miner aboard" flash on the Hold line and took it for a lost
## component. A miner now shows on the Miners line, a component on the Carried
## line with its kind and new count, and a part leaving the hold says why on
## the Held line; each cue clears after `cue_seconds`.

const NEEDLE: String = "needle_gun"
const PULSE: String = "pulse_cannon"


static func _ship(hold: Array[String], primary_ids: Array[String]) -> ShipState:
	var ship: ShipState = ShipState.new()
	ship.hold = hold.duplicate()
	for slot: int in primary_ids.size():
		ship.primary_ids[slot] = primary_ids[slot]
		ship.primary_slots[slot] = null if primary_ids[slot] == "" else WeaponDef.new()
	return ship


## One frame as `CombatWiring.update` runs it, from the hold messages and the
## panel's tally to the values the console shows.
static func _frame(panel: StatusPanel, messages: HoldMessages, cues: ConsoleCues, ship: ShipState,
		collected: Dictionary, rescued: int, delta: float) -> ConsoleReadoutValues:
	panel.show_hold_message(messages.update(ship.hold, ship.primary_ids, 1))
	panel.tally_row.show_counts(collected, rescued, {}, true)
	cues.take(messages, panel.tally_row.tally, delta)
	return ConsoleReadoutValues.take(ship, panel, null, cues)


static func _shown(values: ConsoleReadoutValues, shows: String) -> String:
	var readout: CockpitReadout = CockpitReadout.new()
	readout.shows = shows
	return values.text_for(readout)


static func _cued(values: ConsoleReadoutValues, shows: String) -> bool:
	var readout: CockpitReadout = CockpitReadout.new()
	readout.shows = shows
	return values.is_cued(readout)


func test_a_miner_pickup_leaves_the_hold_line_and_cues_the_miners_line() -> String:
	var panel: StatusPanel = StatusPanel.new()
	var messages: HoldMessages = HoldMessages.new()
	var cues: ConsoleCues = ConsoleCues.new()
	var ship: ShipState = _ship([NEEDLE] as Array[String], [PULSE, ""] as Array[String])
	_frame(panel, messages, cues, ship, {}, 0, 0.1)
	var hold_row: String = String(panel.texts()[StatusPanel.HOLD_NAME])
	var during: ConsoleReadoutValues = _frame(panel, messages, cues, ship, {}, 1, 0.1)
	var hold_row_after: String = String(panel.texts()[StatusPanel.HOLD_NAME])
	var later: ConsoleReadoutValues = _frame(panel, messages, cues, ship, {}, 1, cues.look.cue_seconds)
	panel.free()
	if _shown(during, CockpitReadout.HELD) != "Needle Gun" or _cued(during, CockpitReadout.HELD):
		return "a rescue put \"%s\" on the Held line" % _shown(during, CockpitReadout.HELD)
	if hold_row_after != hold_row:
		return "a rescue changed the panel's hold row from \"%s\" to \"%s\"" % [hold_row, hold_row_after]
	if _shown(during, CockpitReadout.MINERS) != "Miner aboard: 1" or not _cued(during, CockpitReadout.MINERS):
		return "the Miners line reads \"%s\" at the rescue" % _shown(during, CockpitReadout.MINERS)
	if _shown(later, CockpitReadout.MINERS) != "1" or _cued(later, CockpitReadout.MINERS):
		return "after the cue the Miners line reads \"%s\"" % _shown(later, CockpitReadout.MINERS)
	return ""


func test_a_component_pickup_cues_carried_and_not_the_hold() -> String:
	var panel: StatusPanel = StatusPanel.new()
	var messages: HoldMessages = HoldMessages.new()
	var cues: ConsoleCues = ConsoleCues.new()
	var ship: ShipState = _ship([] as Array[String], [PULSE, ""] as Array[String])
	_frame(panel, messages, cues, ship, {"cell_salts": 1}, 0, 0.1)
	var during: ConsoleReadoutValues = _frame(panel, messages, cues, ship, {"cell_salts": 3}, 0, 0.1)
	var later: ConsoleReadoutValues = _frame(panel, messages, cues, ship, {"cell_salts": 3}, 0, cues.look.cue_seconds)
	panel.free()
	if _shown(during, CockpitReadout.HELD) != ConsoleReadoutValues.EMPTY or _cued(during, CockpitReadout.HELD):
		return "a component put \"%s\" on the Held line" % _shown(during, CockpitReadout.HELD)
	if _shown(during, CockpitReadout.CARRIED) != "+2 Cell Salts: 3" or not _cued(during, CockpitReadout.CARRIED):
		return "the Carried line reads \"%s\" at the pickup" % _shown(during, CockpitReadout.CARRIED)
	if _shown(later, CockpitReadout.CARRIED) != "3 Cell Salts" or _cued(later, CockpitReadout.CARRIED):
		return "after the cue the Carried line reads \"%s\"" % _shown(later, CockpitReadout.CARRIED)
	return ""


func test_each_way_a_part_leaves_the_hold_says_why_then_clears() -> String:
	# [hold before, slots before, hold after, slots after, Held line during the cue]
	var cases: Array = [
		[[NEEDLE], ["", ""], [], [NEEDLE, ""], "Slotted Needle Gun"],
		[[NEEDLE], [PULSE, "arc_lance"], [], [NEEDLE, "arc_lance"], "Needle Gun replaced Pulse Cannon"],
		[[NEEDLE], [PULSE, "arc_lance"], [], [PULSE, "arc_lance"], "Dumped Needle Gun"],
	]
	for case: Array in cases:
		var panel: StatusPanel = StatusPanel.new()
		var messages: HoldMessages = HoldMessages.new()
		var cues: ConsoleCues = ConsoleCues.new()
		_frame(panel, messages, cues, _ship(_strings(case[0]), _strings(case[1])), {}, 0, 0.1)
		var after: ShipState = _ship(_strings(case[2]), _strings(case[3]))
		var during: ConsoleReadoutValues = _frame(panel, messages, cues, after, {}, 0, 0.1)
		var still: ConsoleReadoutValues = _frame(panel, messages, cues, after, {}, 0, cues.look.cue_seconds - 0.2)
		var later: ConsoleReadoutValues = _frame(panel, messages, cues, after, {}, 0, 0.3)
		panel.free()
		if _shown(during, CockpitReadout.HELD) != case[4] or not _cued(during, CockpitReadout.HELD):
			return "the Held line reads \"%s\", not \"%s\"" % [_shown(during, CockpitReadout.HELD), case[4]]
		if _shown(still, CockpitReadout.HELD) != case[4]:
			return "\"%s\" was gone before its time" % case[4]
		if _shown(later, CockpitReadout.HELD) != ConsoleReadoutValues.EMPTY or _cued(later, CockpitReadout.HELD):
			return "after \"%s\" the Held line reads \"%s\"" % [case[4], _shown(later, CockpitReadout.HELD)]
	return ""


func test_a_cued_line_draws_in_the_cue_colour() -> String:
	var cues: ConsoleCues = ConsoleCues.new()
	var tally: StatusPanelTally = StatusPanelTally.new(StatusPanelLook.FALLBACK, {})
	tally.update({}, 0, {}, true)
	tally.update({}, 1, {}, true)
	cues.take(null, tally, 0.1)
	var frame: CockpitFrame = CockpitFrame.new(CockpitSpec.for_preset(ComfortPresetFiles.load_number(1)))
	var console: ConsoleReadouts = ConsoleReadouts.of_frame(frame)
	ConsoleReadouts.feed(frame, ConsoleReadoutValues.take(null, null, null, cues))
	var readout: CockpitReadout = console.readout_showing(CockpitReadout.MINERS)
	var index: int = console.readouts.find(readout)
	var cued: Color = console.face_view(index).count_labels()[0].modulate
	var cued_caption: Color = console.caption_label(index).modulate
	ConsoleReadouts.feed(frame, ConsoleReadoutValues.take(null, null, null, null))
	var plain: Color = console.face_view(index).count_labels()[0].modulate
	var plain_caption: Color = console.caption_label(index).modulate
	frame.free()
	if cued != cues.look.cue_color or plain == cues.look.cue_color:
		return "the Miners count is %s during the cue and %s after" % [cued, plain]
	if cued_caption != cues.look.cue_color or plain_caption == cues.look.cue_color:
		return "the Miners caption is %s during the cue and %s after" % [cued_caption, plain_caption]
	return ""


func test_hold_reasons_and_a_new_level_says_nothing() -> String:
	var messages: HoldMessages = HoldMessages.new()
	messages.update([NEEDLE] as Array[String], [PULSE, "arc_lance"] as Array[String], 1)
	# The next level's ship keeps its weapons and starts with an empty hold: no dump.
	var said: String = messages.update([] as Array[String], [PULSE, "arc_lance"] as Array[String], 2)
	if said != "" or messages.reason != HoldMessages.NONE:
		return "a new level said \"%s\" (%s)" % [said, messages.reason]
	messages.update([NEEDLE] as Array[String], [PULSE, "arc_lance"] as Array[String], 2)
	said = messages.update([] as Array[String], [PULSE, "arc_lance"] as Array[String], 2)
	if said != HoldMessages.DUMPED % NEEDLE or messages.reason != HoldMessages.REASON_DUMPED:
		return "a dump said \"%s\" (%s)" % [said, messages.reason]
	# With a slot still empty a dump cannot happen (0011); an emptied hold there is a restart.
	messages.update([NEEDLE] as Array[String], [PULSE, ""] as Array[String], 2)
	said = messages.update([] as Array[String], [PULSE, ""] as Array[String], 2)
	if said != "":
		return "a hold emptied beside an empty slot said \"%s\"" % said
	return ""


func test_the_shipped_look_loads_and_a_bad_one_is_rejected() -> String:
	var shipped: ConsoleCueLook = ConsoleCueLook.load_file()
	if shipped.error != "":
		return shipped.error
	var defaults: ConsoleCueLook = ConsoleCueLook.new()
	if shipped.texts != defaults.texts or shipped.cue_seconds != defaults.cue_seconds \
			or shipped.max_logged != defaults.max_logged:
		return "the shipped look %s differs from the defaults %s" % [shipped.texts, defaults.texts]
	var text: String = FileAccess.get_file_as_string(ConsoleCueLook.DEFAULT_FILE)
	var bad: Dictionary[String, String] = {
		text.replace("\"Miner aboard: {count}\"", "\"Miner aboard\""): "miners_text",
		text.replace("2.5", "0.1"): "cue_seconds",
		text.replace("2.5", "true"): "cue_seconds",
		text.replace("[0.35, 1.0, 0.45]", "[0.35, 1.0]"): "cue_color",
		text.replace("\"dumped_text\"", "\"dropped_text\""): "dropped_text",
		text.replace("\"max_logged\": 256", "\"max_logged\": 4"): "max_logged",
		text.replace("\"max_logged\": 256", "\"max_logged\": 100000"): "max_logged",
		text.replace("\"max_logged\": 256", "\"max_logged\": 256.5"): "max_logged",
		text.replace("\"max_logged\": 256", "\"max_logged\": true"): "max_logged",
	}
	for wrong: String in bad:
		var look: ConsoleCueLook = ConsoleCueLook.parse_json(wrong)
		if not look.error.contains(bad[wrong]):
			return "a file wrong in %s gave \"%s\"" % [bad[wrong], look.error]
	if ConsoleCueLook.load_file("res://no/such/file.json").error == "":
		return "a missing file was taken"
	return ""


## A long session keeps only the newest `max_logged` cues (#1994, PRF-6).
func test_ten_thousand_cues_leave_the_newest_max_logged() -> String:
	var cues: ConsoleCues = ConsoleCues.new()
	var logged: int = cues.look.max_logged
	if logged != 256:
		return "the shipped log keeps %d cues, not 256" % logged
	var tally: StatusPanelTally = StatusPanelTally.new(StatusPanelLook.FALLBACK, {})
	tally.update({}, 0, {}, true)  # The tally's first frame only remembers.
	for rescued: int in range(1, 10001):
		tally.update({}, rescued, {}, true)
		cues.take(null, tally, 1.0 / 60.0)
	if cues.started_count != 10000 or cues.started.size() != logged:
		return "10,000 cues left %d entries and counted %d" % [cues.started.size(), cues.started_count]
	if cues.started[-1] != _miner(cues, 10000) or cues.started[0] != _miner(cues, 10000 - logged + 1):
		return "the log runs from \"%s\" to \"%s\"" % [cues.started[0], cues.started[-1]]
	return ""


## A mark taken before the log trims still reads exactly the cues after it,
## and one whose cues have dropped off says how many.
func test_a_mark_reads_its_own_cues_across_trimming() -> String:
	var look: ConsoleCueLook = ConsoleCueLook.new()
	look.max_logged = 16
	var cues: ConsoleCues = ConsoleCues.new(look)
	var tally: StatusPanelTally = StatusPanelTally.new(StatusPanelLook.FALLBACK, {})
	tally.update({}, 0, {}, true)  # The tally's first frame only remembers.
	for rescued: int in range(1, 11):
		tally.update({}, rescued, {}, true)
		cues.take(null, tally, 1.0 / 60.0)
	var mark: int = cues.started_count
	for rescued: int in range(11, 23):
		tally.update({}, rescued, {}, true)
		cues.take(null, tally, 1.0 / 60.0)
	var own: Array[String] = cues.since(mark)
	var want: Array[String] = []
	for rescued: int in range(11, 23):
		want.append(_miner(cues, rescued))
	if cues.started.size() != 16 or own != want or cues.missed_since(mark) != 0:
		return "after trimming the mark read %s, missed %d" % [own, cues.missed_since(mark)]
	if cues.missed_since(0) != 6 or cues.since(0).size() != 16 or not cues.since(cues.started_count).is_empty():
		return "a mark at 0 read %d and missed %d" % [cues.since(0).size(), cues.missed_since(0)]
	return ""


static func _miner(cues: ConsoleCues, count: int) -> String:
	return "%s: %s" % [CockpitReadout.MINERS, cues.look.texts["miners_text"].replace("{count}", str(count))]


static func _strings(list: Array) -> Array[String]:
	var typed: Array[String] = []
	typed.assign(list)
	return typed
